import AVFoundation
import Combine
import Foundation
import Network
import Security

#if canImport(HaishinKit)
import HaishinKit
#endif
#if canImport(RTMPHaishinKit)
import RTMPHaishinKit
#endif

enum PublishingStatus: Equatable {
    case idle
    case starting
    case connecting
    case publishing
    case reconnecting
    case stopping
    case failed
}

struct PublishingDestination: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var serverURL: String

    init(id: UUID = UUID(), name: String, serverURL: String) {
        self.id = id
        self.name = name
        self.serverURL = serverURL
    }
}

final class PublishingDestinationStore {
    private let destinationsKey = "com.masterswitcher.publishing.destinations"
    private let defaults = UserDefaults.standard

    func load() -> [PublishingDestination] {
        guard let data = defaults.data(forKey: destinationsKey),
              let destinations = try? JSONDecoder().decode([PublishingDestination].self, from: data)
        else { return [] }
        return destinations
    }

    func save(_ destinations: [PublishingDestination]) {
        if let data = try? JSONEncoder().encode(destinations) {
            defaults.set(data, forKey: destinationsKey)
        }
    }

    func streamKey(for destinationID: UUID) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: destinationID.uuidString,
            kSecAttrService as String: "com.masterswitcher.rtmp"
        ]
        var readQuery = query
        readQuery[kSecReturnData as String] = true
        readQuery[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(readQuery as CFDictionary, &result)
        if status == errSecItemNotFound
            || status == errSecMissingEntitlement
            || status == errSecInteractionNotAllowed
            || status == errSecNotAvailable
            || status == errSecNoDefaultKeychain {
            return nil
        }
        guard status == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty else {
            throw NSError(
                domain: "PublishingDestinationStore",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Unable to read the secure stream key."]
            )
        }
        let migrationStatus = SecItemUpdate(
            query as CFDictionary,
            [
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            ] as CFDictionary
        )
        guard migrationStatus == errSecSuccess else {
            throw NSError(
                domain: "PublishingDestinationStore",
                code: Int(migrationStatus),
                userInfo: [NSLocalizedDescriptionKey:
                    "Unable to update secure storage protection for the stream key."]
            )
        }
        return key
    }

    func setStreamKey(_ streamKey: String, for destinationID: UUID) throws {
        let data = Data(streamKey.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: destinationID.uuidString,
            kSecAttrService as String: "com.masterswitcher.rtmp"
        ]
        let value: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var attributes = query
            value.forEach { attributes[$0.key] = $0.value }
            let status = SecItemAdd(attributes as CFDictionary, nil)
            guard status == errSecSuccess else {
                throw NSError(
                    domain: "PublishingDestinationStore",
                    code: Int(status),
                    userInfo: [NSLocalizedDescriptionKey: "Unable to store the stream key securely."]
                )
            }
        } else if updateStatus != errSecSuccess {
            throw NSError(
                domain: "PublishingDestinationStore",
                code: Int(updateStatus),
                userInfo: [NSLocalizedDescriptionKey: "Unable to update the secure stream key."]
            )
        }
    }

    func deleteStreamKey(for destinationID: UUID) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: destinationID.uuidString,
            kSecAttrService as String: "com.masterswitcher.rtmp"
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw NSError(
                domain: "PublishingDestinationStore",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Unable to remove the secure stream key."]
            )
        }
    }
}

struct PublishingReconnectPolicy: Equatable {
    static let maximumAttempts = 3
    let attempt: Int

    func delaySeconds() -> UInt64? {
        guard attempt >= 1, attempt <= Self.maximumAttempts else { return nil }
        return UInt64(1 << (attempt - 1))
    }
}

enum PublishingBitrateProfile: String, CaseIterable, Identifiable {
    case low
    case standard
    case high

    var id: String { rawValue }
    var title: String {
        switch self {
        case .low: return "Low · 2.5 Mbps"
        case .standard: return "Standard · 5 Mbps"
        case .high: return "High · 8 Mbps"
        }
    }

    var bitRate: Int {
        switch self {
        case .low: return 2_500_000
        case .standard: return 5_000_000
        case .high: return 8_000_000
        }
    }
}

struct PublishingAdaptiveBitrateController {
    static func target(
        profile: PublishingBitrateProfile,
        thermalState: ProcessInfo.ThermalState,
        lowFrameRate: Bool,
        networkIsConstrained: Bool = false,
        networkIsExpensive: Bool = false
    ) -> Int {
        let thermalLimit: Int
        switch thermalState {
        case .nominal:
            thermalLimit = 8_000_000
        case .fair:
            thermalLimit = 6_000_000
        case .serious:
            thermalLimit = 4_000_000
        case .critical:
            thermalLimit = 3_000_000
        @unknown default:
            thermalLimit = 5_000_000
        }
        return min(
            profile.bitRate,
            thermalLimit,
            lowFrameRate ? 3_000_000 : Int.max,
            networkIsConstrained ? 2_500_000 : Int.max,
            networkIsExpensive ? 4_000_000 : Int.max
        )
    }
}

final class ProgramPublishingManager: ObservableObject {
    @Published private(set) var status: PublishingStatus = .idle
    @Published private(set) var statusText = "Not publishing"
    @Published private(set) var elapsedSeconds: TimeInterval = 0
    @Published private(set) var sentBytes: UInt64 = 0
    @Published private(set) var currentFPS: UInt16 = 0
    @Published private(set) var currentVideoBitrate = 5_000_000
    @Published private(set) var thermalStatusText = "Thermal status unavailable"
    @Published private(set) var networkInterfaceText = "Network unavailable"
    @Published var bitrateProfile: PublishingBitrateProfile = .standard {
        didSet {
            UserDefaults.standard.set(
                bitrateProfile.rawValue,
                forKey: Self.bitrateProfileDefaultsKey
            )
            applyEffectiveVideoBitrate()
        }
    }
    @Published private(set) var errorMessage: String?
    private(set) var outputWidth = 1920
    private(set) var outputHeight = 1080
    private(set) var outputFrameRate = 30
    @Published private(set) var destinations: [PublishingDestination] = []
    @Published var selectedDestinationID: UUID?

    let destinationStore = PublishingDestinationStore()
    var maxDestinationCountProvider: () -> Int = { 0 }

    func setVideoConfiguration(width: Int, height: Int, frameRate: Int) {
        guard (width == 1280 && height == 720) || (width == 1920 && height == 1080) else {
            errorMessage = "Streaming output supports 720p or 1080p."
            return
        }
        guard (24...30).contains(frameRate) else {
            errorMessage = "Streaming frame rate must be between 24 and 30 fps."
            return
        }
        outputWidth = width
        outputHeight = height
        outputFrameRate = frameRate
    }

    private var timer: Timer?
    private var networkMonitor: NWPathMonitor?
    private var retryAttempt = 0
    private var retryTask: Task<Void, Never>?
    private var stopped = false
    private var startedAt: Date?
    private var lowFrameRateWindows = 0
    private var healthyFrameRateSeconds = 0
    private var lowFrameRateAdaptive = false
    private var networkIsConstrained = false
    private var networkIsExpensive = false
    private var thermalObserver: NSObjectProtocol?
    private var configuredVideoBitrate: Int?

    #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
    private var connection: RTMPConnection?
    private var stream: RTMPStream?
    #endif

    init() {
        destinations = destinationStore.load()
        selectedDestinationID = destinations.first?.id
        if let storedProfile = UserDefaults.standard.string(
            forKey: Self.bitrateProfileDefaultsKey
        ), let profile = PublishingBitrateProfile(rawValue: storedProfile) {
            bitrateProfile = profile
        }
        updateThermalStatus()
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateThermalStatus()
            self?.applyEffectiveVideoBitrate()
        }
        networkMonitor = NWPathMonitor()
        networkMonitor?.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            var interfaceName: String
            if path.usesInterfaceType(.wifi) {
                interfaceName = "Wi-Fi"
            } else if path.usesInterfaceType(.cellular) {
                interfaceName = "Cellular"
            } else if path.usesInterfaceType(.wiredEthernet) {
                interfaceName = "Wired"
            } else if path.status == .satisfied {
                interfaceName = "Other network"
            } else {
                interfaceName = "Network unavailable"
            }
            if path.isConstrained {
                interfaceName += " · Low Data Mode"
            } else if path.isExpensive {
                interfaceName += " · Metered"
            }
            DispatchQueue.main.async {
                self.networkIsConstrained = path.isConstrained
                self.networkIsExpensive = path.isExpensive
                self.networkInterfaceText = interfaceName
                self.applyEffectiveVideoBitrate()
                if path.status != .satisfied, self.status == .publishing {
                    self.statusText = "Waiting for network"
                    self.status = .reconnecting
                } else if path.status == .satisfied,
                          self.status == .reconnecting,
                          !self.stopped {
                    self.start()
                }
            }
        }
        networkMonitor?.start(queue: DispatchQueue(label: "com.masterswitcher.publishing-network",
                                                   qos: .utility))
    }

    deinit {
        networkMonitor?.cancel()
        if let thermalObserver { NotificationCenter.default.removeObserver(thermalObserver) }
        retryTask?.cancel()
        timer?.invalidate()
    }

    func saveDestination(name: String, serverURL: String, streamKey: String) throws {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw NSError(domain: "ProgramPublishing", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Enter a destination name."])
        }
        guard Self.isValidRTMPURL(trimmedURL) else {
            throw NSError(domain: "ProgramPublishing", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "The server URL must use rtmp:// or rtmps://."])
        }
        guard !streamKey.isEmpty else {
            throw NSError(domain: "ProgramPublishing", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "Enter a stream key."])
        }

        let id = selectedDestinationID.flatMap { selected in
            destinations.first(where: { $0.id == selected })?.id
        } ?? UUID()
        let maximum = max(0, maxDestinationCountProvider())
        let isExistingDestination = destinations.contains { $0.id == id }
        guard maximum > 0 else {
            throw NSError(
                domain: "ProgramPublishing",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey:
                    "Your current account does not include streaming destinations."]
            )
        }
        guard isExistingDestination || destinations.count < maximum else {
            throw NSError(
                domain: "ProgramPublishing",
                code: 5,
                userInfo: [NSLocalizedDescriptionKey:
                    "Your current account allows up to \(maximum) streaming destinations."]
            )
        }
        let destination = PublishingDestination(id: id, name: trimmedName, serverURL: trimmedURL)
        if let index = destinations.firstIndex(where: { $0.id == id }) {
            destinations[index] = destination
        } else {
            destinations.append(destination)
        }
        selectedDestinationID = id
        destinationStore.save(destinations)
        try destinationStore.setStreamKey(streamKey, for: id)
        errorMessage = nil
    }

    func deleteDestination(_ destination: PublishingDestination) throws {
        try destinationStore.deleteStreamKey(for: destination.id)
        destinations.removeAll { $0.id == destination.id }
        destinationStore.save(destinations)
        if selectedDestinationID == destination.id {
            selectedDestinationID = destinations.first?.id
        }
    }

    func start() {
        guard status != .publishing, status != .starting else { return }
        let maximum = max(0, maxDestinationCountProvider())
        guard maximum > 0 else {
            errorMessage = "Your current account does not include streaming access."
            status = .failed
            statusText = "Streaming not available"
            return
        }
        guard destinations.count <= maximum else {
            errorMessage = "Remove saved destinations to fit your current account limit."
            status = .failed
            statusText = "Destination limit exceeded"
            return
        }
        guard let destinationID = selectedDestinationID,
              destinations.contains(where: { $0.id == destinationID }) else {
            errorMessage = "Select a streaming destination allowed by your current account."
            status = .failed
            statusText = "Destination limit reached"
            return
        }
        guard let destination = destinations.first(where: { $0.id == destinationID }) else {
            errorMessage = "Select a valid streaming destination."
            status = .failed
            return
        }
        let streamKey: String
        do {
            guard let storedKey = try destinationStore.streamKey(for: destinationID) else {
                throw NSError(
                    domain: "ProgramPublishing",
                    code: 6,
                    userInfo: [NSLocalizedDescriptionKey:
                        "Enter a stream key for the selected destination."]
                )
            }
            streamKey = storedKey
        } catch {
            errorMessage = error.localizedDescription
            status = .failed
            return
        }
        stopped = false
        retryAttempt = 0
        errorMessage = nil
        status = .starting
        statusText = "Starting publishing"
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            await self?.connect(destination: destination, streamKey: streamKey)
        }
    }

    func stop() {
        stopped = true
        retryTask?.cancel()
        retryTask = nil
        retryAttempt = 0
        timer?.invalidate()
        timer = nil
        elapsedSeconds = 0
        sentBytes = 0
        status = .stopping
        statusText = "Stopping publishing"

        #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
        Task { [weak self] in
            if let stream = self?.stream {
                _ = try? await stream.close()
            }
            if let connection = self?.connection {
                try? await connection.close()
            }
            await MainActor.run {
                guard let self else { return }
                self.connection = nil
                self.stream = nil
                self.status = .idle
                self.statusText = "Not publishing"
            }
        }
        #else
        connectionUnavailable()
        #endif
    }

    func retry() {
        guard status == .failed || status == .reconnecting else { return }
        retryAttempt = 0
        start()
    }

    func enforceCurrentEntitlement() {
        guard status == .publishing, !hasEntitledDestination else { return }
        errorMessage = "Streaming stopped because the current account does not allow this destination."
        stop()
    }

    func reportConfigurationError(_ error: Error) {
        errorMessage = error.localizedDescription
    }

    func offerVideo(_ sampleBuffer: CMSampleBuffer) {
        #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
        guard let stream else { return }
        Task {
            await stream.append(sampleBuffer)
        }
        #endif
    }

    func offerAudio(_ buffer: AVAudioPCMBuffer, when: AVAudioTime) {
        #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
        guard let stream else { return }
        Task {
            await stream.append(buffer, when: when)
        }
        #endif
    }

    func offerAudioPacket(_ packet: SharedProgramAudioPacket) {
        #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
        guard packet.stereoPCMFloat32.count == 960,
              let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 48_000,
                channels: 2,
                interleaved: false
              ),
              let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: 480
              ) else { return }
        buffer.frameLength = 480
        guard let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return }
        for frame in 0..<480 {
            left[frame] = packet.stereoPCMFloat32[frame * 2]
            right[frame] = packet.stereoPCMFloat32[frame * 2 + 1]
        }
        let sampleTime = Int64(
            UInt64(packet.presentationTimeUs) * 48_000 / 1_000_000
        )
        let time = AVAudioTime(sampleTime: sampleTime, atRate: 48_000)
        offerAudio(buffer, when: time)
        #endif
    }

    static func isValidRTMPURL(_ value: String) -> Bool {
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "rtmp" || scheme == "rtmps",
              url.host != nil else { return false }
        return true
    }

    #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
    private func connect(destination: PublishingDestination, streamKey: String) async {
        do {
            await MainActor.run {
                status = .connecting
                statusText = "Connecting"
            }
            let initialBitrate = await MainActor.run { targetVideoBitrate }
            let connection = RTMPConnection(timeout: 10, requestTimeout: 10_000)
            let stream = RTMPStream(connection: connection)
            try await stream.setVideoSettings(
                VideoCodecSettings(
                    videoSize: CGSize(width: outputWidth, height: outputHeight),
                    bitRate: initialBitrate,
                    maxKeyFrameIntervalDuration: 2,
                    isHardwareAcceleratedEnabled: true
                )
            )
            try await stream.setAudioSettings(
                AudioCodecSettings(
                    bitRate: 128_000,
                    downmix: true,
                    sampleRate: 48_000,
                    format: .aac
                )
            )
            await MainActor.run {
                self.connection = connection
                self.stream = stream
                self.configuredVideoBitrate = initialBitrate
                self.currentVideoBitrate = initialBitrate
                startedAt = Date()
                startTimer()
            }

            _ = try await connection.connect(destination.serverURL)
            _ = try await stream.publish(streamKey)

            guard !stopped else { return }
            await MainActor.run {
                status = .publishing
                statusText = "Publishing"
                errorMessage = nil
                retryAttempt = 0
            }
            observeConnection(connection)
            observeStream(stream)
        } catch {
            await handlePublishFailure(error)
        }
    }

    private func observeConnection(_ connection: RTMPConnection) {
        Task { [weak self] in
            for await status in await connection.status {
                guard let self else { return }
                await MainActor.run {
                    let level = status.level
                    if level == "error" {
                        self.errorMessage = status.description.isEmpty
                            ? "The RTMP server rejected or interrupted the stream."
                            : status.description
                        self.status = .failed
                        self.statusText = "Publishing failed"
                    }
                }
            }
        }
    }

    private func observeStream(_ stream: RTMPStream) {
        Task { [weak self] in
            for await status in await stream.status {
                guard let self else { return }
                await MainActor.run {
                    if status.level == "error" {
                        self.errorMessage = status.description.isEmpty
                            ? "The RTMP stream reported an error."
                            : status.description
                        self.status = .failed
                        self.statusText = "Publishing failed"
                    }
                }
            }
        }
    }

    private func handlePublishFailure(_ error: Error) async {
        guard !stopped else { return }
        retryAttempt += 1
        if let policyDelay = PublishingReconnectPolicy(attempt: retryAttempt).delaySeconds(),
           retryAttempt <= PublishingReconnectPolicy.maximumAttempts {
            await MainActor.run {
                status = .reconnecting
                statusText = "Reconnecting (\(retryAttempt)/\(PublishingReconnectPolicy.maximumAttempts))"
                errorMessage = error.localizedDescription
            }
            try? await Task.sleep(nanoseconds: policyDelay * 1_000_000_000)
            guard !stopped,
                  let destinationID = selectedDestinationID,
                  let destination = destinations.first(where: { $0.id == destinationID }) else {
                return
            }
            do {
                guard let streamKey = try destinationStore.streamKey(for: destinationID) else {
                    throw NSError(domain: "ProgramPublishing", code: 6,
                                  userInfo: [NSLocalizedDescriptionKey:
                                    "The saved stream key is missing."])
                }
                await connect(destination: destination, streamKey: streamKey)
            } catch {
                await MainActor.run {
                    self.status = .failed
                    self.statusText = "Publishing failed"
                    self.errorMessage = error.localizedDescription
                }
            }
        } else {
            await MainActor.run {
                status = .failed
                statusText = "Publishing failed"
                errorMessage = error.localizedDescription
            }
        }
    }
    #else
    private func connectionUnavailable() {
        status = .failed
        statusText = "Publishing unavailable"
        errorMessage = "The HaishinKit RTMP dependency is not linked."
    }
    #endif

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            if let startedAt = self.startedAt,
               self.status == .publishing {
                guard self.hasEntitledDestination else {
                    self.errorMessage = "Streaming stopped because the current account does not allow this destination."
                    self.stop()
                    return
                }
                self.elapsedSeconds = Date().timeIntervalSince(startedAt)
            }
            #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
            if let stream = self.stream {
                Task { [weak self] in
                    guard let self else { return }
                    let fps = await stream.currentFPS
                    let bytes = await stream.info.byteCount
                    await MainActor.run {
                        self.currentFPS = fps
                        self.sentBytes = UInt64(bytes)
                        self.updateFrameRateAdaptation()
                    }
                }
            }
            #endif
        }
    }

    private var hasEntitledDestination: Bool {
        let maximum = max(0, maxDestinationCountProvider())
        guard maximum > 0,
              destinations.count <= maximum,
              let destinationID = selectedDestinationID,
              destinations.contains(where: { $0.id == destinationID }) else {
            return false
        }
        return true
    }

    private static let bitrateProfileDefaultsKey = "com.masterswitcher.publishing.bitrate-profile"

    private var targetVideoBitrate: Int {
        PublishingAdaptiveBitrateController.target(
            profile: bitrateProfile,
            thermalState: ProcessInfo.processInfo.thermalState,
            lowFrameRate: lowFrameRateAdaptive,
            networkIsConstrained: networkIsConstrained,
            networkIsExpensive: networkIsExpensive
        )
    }

    private func updateThermalStatus() {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            thermalStatusText = "Thermal status: nominal"
        case .fair:
            thermalStatusText = "Thermal status: fair"
        case .serious:
            thermalStatusText = "Thermal status: serious"
        case .critical:
            thermalStatusText = "Thermal status: critical"
        @unknown default:
            thermalStatusText = "Thermal status: unknown"
        }
    }

    private func updateFrameRateAdaptation() {
        guard currentFPS > 0 else { return }
        if Double(currentFPS) < Double(outputFrameRate) * 0.8 {
            lowFrameRateWindows += 1
            healthyFrameRateSeconds = 0
            if lowFrameRateWindows >= 3, !lowFrameRateAdaptive {
                lowFrameRateAdaptive = true
                applyEffectiveVideoBitrate()
            }
        } else {
            lowFrameRateWindows = 0
            healthyFrameRateSeconds += 1
            if healthyFrameRateSeconds >= 20, lowFrameRateAdaptive {
                lowFrameRateAdaptive = false
                applyEffectiveVideoBitrate()
            }
        }
    }

    private func applyEffectiveVideoBitrate() {
        let target = targetVideoBitrate
        guard configuredVideoBitrate != target else { return }
        #if canImport(HaishinKit) && canImport(RTMPHaishinKit)
        guard let stream else {
            currentVideoBitrate = target
            return
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                try await stream.setVideoSettings(
                    VideoCodecSettings(
                        videoSize: CGSize(width: self.outputWidth, height: self.outputHeight),
                        bitRate: target,
                        maxKeyFrameIntervalDuration: 2,
                        isHardwareAcceleratedEnabled: true
                    )
                )
                await MainActor.run {
                    self.configuredVideoBitrate = target
                    self.currentVideoBitrate = target
                    self.errorMessage = nil
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Unable to apply the adaptive streaming bitrate: \(error.localizedDescription)"
                }
            }
        }
        #else
        configuredVideoBitrate = target
        currentVideoBitrate = target
        #endif
    }
}
