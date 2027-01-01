import Combine
import Foundation
import Network

enum MasterProductionHubStatus: Equatable {
    case stopped
    case starting
    case waitingForNetwork
    case waitingForCamera
    case connected
    case retrying
    case failed
    case stopping

    var title: String {
        switch self {
        case .stopped: return "Hub stopped"
        case .starting: return "Starting Hub"
        case .waitingForNetwork: return "Waiting for local network"
        case .waitingForCamera: return "Waiting for camera nodes"
        case .connected: return "Camera node connected"
        case .retrying: return "Restoring Hub connection"
        case .failed: return "Hub unavailable"
        case .stopping: return "Stopping Hub"
        }
    }
}

final class MasterProductionHub: ObservableObject {
    static let defaultPort: UInt16 = 9000

    @Published private(set) var status: MasterProductionHubStatus = .stopped
    @Published private(set) var pairingCode: String?
    @Published private(set) var connectedNodeCount = 0
    @Published private(set) var errorMessage: String?
    let cameraManager = RemoteCameraSourceManager()
    let localCamera = LocalCameraCapture()
    let masterCameraEffects = MasterCameraEffectsManager()
    let compositionPipeline = ProgramCompositionPipeline()
    let productionAudio = MasterProductionAudio()
    let mediaCaptureManager = MasterMediaCaptureManager()
    let programPublishing = ProgramPublishingManager()
    let graphicsManager = GraphicsTemplateManager()
    let cameraAutopilot = CameraAutopilotManager()
    let bibleRepository = KjvBibleRepository()
    let desktopOutput = DesktopSRTOutput()
    let accountManager = StudioAccountManager()
    let productionAI = ProductionAIManager()
    let spokenBible = SpokenBibleManager()
    let photographyManager = PhotographyManager()
    let backgroundMusic = BackgroundMusicManager()
    let localWhisper = LocalWhisperManager()
    let cameraPresetManager = CameraPresetManager()
    let mediaCatalogManager = MediaCatalogManager()
    let productionSettings = ProductionSettingsManager()

    private let pairingCodeManager = PairingCodeManager()
    private let listener = MasterSRTListener()
    private let pathQueue = DispatchQueue(label: "com.masterswitcher.master-network-path")
    private var pathMonitor: NWPathMonitor?
    private var advertiser: BonjourServiceAdvertiser?
    private var pairingSession: PairingSession?
    private var sessionGeneration: UInt64 = 0
    private var isActive = false
    private var networkAvailable = false
    private var interfaceSignature: String?
    private var listenerStarting = false
    private var listenerPort: UInt16?
    private var retryAttempt = 0
    private var retryWorkItem: DispatchWorkItem?

    var isProductionActive: Bool { isActive }

    init() {
        programPublishing.maxDestinationCountProvider = { [weak accountManager] in
            accountManager?.entitlements.maxStreamingDestinations ?? 0
        }
        photographyManager.hasPremiumProvider = { [weak accountManager] in
            accountManager?.entitlements.hasPremium ?? false
        }
        mediaCaptureManager.dailyRecordingLimitProvider = { [weak accountManager] in
            guard let accountManager else { return 600 }
            return accountManager.entitlements.dailyRecordingSeconds
        }
        productionAudio.onAudioAnalysis = { [weak self] level, bands, waveform in
            self?.compositionPipeline.setAudioAnalysis(
                level: level,
                frequencyBands: bands,
                waveform: waveform
            )
        }
    }

    deinit {
        pathMonitor?.cancel()
        advertiser?.stop()
        listener.stop()
        localCamera.stop()
        compositionPipeline.stop()
        productionAudio.stop()
        mediaCaptureManager.stopAll()
        programPublishing.stop()
        cameraAutopilot.stop()
        desktopOutput.stop()
        productionAI.stop()
        spokenBible.stop()
        photographyManager.stop()
        backgroundMusic.stop()
        desktopOutput.stop()
        productionAI.stop()
        spokenBible.stop()
        photographyManager.stop()
        backgroundMusic.stop()
    }

    func start() {
        guard !isActive, status != .stopping else { return }
        let session: PairingSession
        do {
            session = try pairingCodeManager.beginSession()
            pairingSession = session
            pairingCode = session.code
        } catch {
            errorMessage = error.localizedDescription
            status = .failed
            return
        }

        isActive = true
        errorMessage = nil
        connectedNodeCount = 0
        networkAvailable = false
        interfaceSignature = nil
        retryAttempt = 0
        sessionGeneration &+= 1
        let generation = sessionGeneration
        cameraManager.stop()
        compositionPipeline.start()
        compositionPipeline.graphicsManager = graphicsManager
        desktopOutput.start(pairingCode: session.code)
        cameraAutopilot.onSelectCamera = { [weak self] source in
            self?.compositionPipeline.select(source)
        }
        compositionPipeline.onSelectionChanged = { [weak self] source in
            self?.cameraAutopilot.noteSelected(source)
        }
        compositionPipeline.onSharedVideoSample = { [weak self] sample in
            self?.mediaCaptureManager.offerVideo(sample)
            self?.programPublishing.offerVideo(sample)
            self?.desktopOutput.offerVideo(sample)
        }
        productionAudio.sharedProgramOutput.subscribe { [weak self] packet in
            self?.programPublishing.offerAudioPacket(packet)
        }
        productionAudio.sharedProgramOutput.onSharedAudioSample = { [weak self] sample in
            self?.mediaCaptureManager.offerAudio(sample)
        }
        cameraManager.onRemoteAudioPacket = { [weak self] id, pcm, time in
            self?.productionAudio.offerRemoteAudio(id: id, pcm: pcm, presentationTimeUs: time)
        }
        cameraManager.onRemoteAudioRemoved = { [weak self] id in
            self?.productionAudio.removeRemoteAudio(id: id)
        }
        productionAudio.start()
        localCamera.onFrame = { [weak self] sampleBuffer in
            guard let self else { return }
            self.compositionPipeline.updateLocalFrame(
                self.masterCameraEffects.process(sampleBuffer)
            )
        }
        localCamera.start()
        status = .starting

        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.handlePathUpdate(path, generation: generation)
            }
        }
        pathMonitor = monitor
        monitor.start(queue: pathQueue)
    }

    func stop() {
        guard isActive || status == .failed || status == .retrying
            || status == .waitingForNetwork || status == .starting
            || status == .waitingForCamera || status == .connected else {
            return
        }
        isActive = false
        sessionGeneration &+= 1
        pathMonitor?.cancel()
        pathMonitor = nil
        retryWorkItem?.cancel()
        retryWorkItem = nil
        advertiser?.stop()
        advertiser = nil
        pairingCodeManager.endSession()
        pairingSession = nil
        pairingCode = nil
        errorMessage = nil
        connectedNodeCount = 0
        networkAvailable = false
        interfaceSignature = nil
        listenerStarting = false
        listenerPort = nil
        cameraManager.stop()
        localCamera.onFrame = nil
        compositionPipeline.stop()
        productionAudio.stop()
        mediaCaptureManager.stopAll()
        programPublishing.stop()
        cameraAutopilot.stop()
        status = .stopping
        listener.stop { [weak self] in
            guard let self, !self.isActive else { return }
            self.status = .stopped
        }
    }

    func retry() {
        guard isActive, networkAvailable else { return }
        retryWorkItem?.cancel()
        retryWorkItem = nil
        retryAttempt = 0
        errorMessage = nil
        if listener.runningPort != nil {
            publishBonjour()
        } else {
            startListener()
        }
    }

    private func handlePathUpdate(_ path: NWPath, generation: UInt64) {
        guard isActive, sessionGeneration == generation else { return }
        let available = path.status == .satisfied
        let signature = path.availableInterfaces.map(\.name).sorted().joined(separator: ",")
        let changed = interfaceSignature != nil && interfaceSignature != signature
        let becameAvailable = available && !networkAvailable
        networkAvailable = available
        interfaceSignature = signature

        guard available else {
            retryWorkItem?.cancel()
            retryWorkItem = nil
            advertiser?.stop()
            status = .waitingForNetwork
            return
        }

        if listener.runningPort == nil {
            startListener()
        } else if changed {
            advertiser?.stop()
            publishBonjour()
        } else if becameAvailable
                    || (advertiser?.isPublishing != true
                        && advertiser?.isPublished != true
                        && retryWorkItem == nil) {
            publishBonjour()
        }
    }

    private func startListener() {
        guard isActive, networkAvailable, !listenerStarting,
              listener.runningPort == nil,
              let session = pairingSession else { return }
        let configurationMessage: Data
        do {
            configurationMessage = try MasterVideoConfiguration.androidDefault.encodedMessage()
        } catch {
            errorMessage = "The Master video configuration could not be created: \(error.localizedDescription)"
            status = .failed
            return
        }

        listenerStarting = true
        status = .starting
        let generation = sessionGeneration
        listener.start(
            port: Self.defaultPort,
            passphrase: session.passphrase,
            configurationMessage: configurationMessage,
            callbacks: MasterSRTListener.Callbacks(
                onReady: { [weak self] port in
                    guard let self, self.isCurrent(generation) else { return }
                    self.listenerStarting = false
                    self.listenerPort = port
                    self.publishBonjour()
                },
                onConnectionCountChanged: { [weak self] count in
                    guard let self, self.isCurrent(generation) else { return }
                    self.connectedNodeCount = count
                    self.refreshStatus()
                },
                onConnectionError: { [weak self] error in
                    guard let self, self.isCurrent(generation) else { return }
                    self.errorMessage = error.localizedDescription
                },
                onListenerError: { [weak self] error in
                    guard let self, self.isCurrent(generation) else { return }
                    self.listenerFailed(error, generation: generation)
                },
                onConnectionOpened: { [weak self] id in
                    guard let self, self.isCurrent(generation) else { return }
                    self.cameraManager.connectionOpened(id)
                    self.cameraManager.setProgramFrameHandler(for: id) { [weak self] imageBuffer, time, rotation, isPortrait in
                        self?.compositionPipeline.updateRemoteFrame(
                            remoteID: id,
                            imageBuffer: imageBuffer,
                            presentationTime: time,
                            rotationDegrees: rotation,
                            isPortrait: isPortrait
                        )
                    }
                },
                onConnectionClosed: { [weak self] id in
                    guard let self, self.isCurrent(generation) else { return }
                    self.cameraManager.connectionClosed(id)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        self.compositionPipeline.fallbackAfterRemoteDisconnection(
                            self.cameraManager.sources
                        )
                    }
                },
                onMediaPacket: { [weak self] id, packet in
                    guard let self, self.isCurrent(generation) else { return }
                    self.cameraManager.mediaPacket(id, data: packet)
                }
            )
        )
    }

    private func publishBonjour() {
        guard isActive, networkAvailable, let listenerPort,
              retryWorkItem == nil,
              advertiser?.isPublishing != true else { return }
        let generation = sessionGeneration
        let service = advertiser ?? BonjourServiceAdvertiser()
        advertiser = service
        service.onPublished = { [weak self] in
            guard let self, self.isCurrent(generation) else { return }
            self.retryAttempt = 0
            self.errorMessage = nil
            self.refreshStatus()
        }
        service.onError = { [weak self] error in
            guard let self, self.isCurrent(generation) else { return }
            self.errorMessage = error.localizedDescription
            self.status = .failed
            self.scheduleRetry(generation: generation)
        }
        service.publish(port: listenerPort)
        status = .starting
    }

    private func listenerFailed(_ error: Error, generation: UInt64) {
        errorMessage = error.localizedDescription
        status = .retrying
        listenerStarting = false
        listenerPort = nil
        advertiser?.stop()
        listener.stop { [weak self] in
            guard let self, self.isCurrent(generation) else { return }
            self.scheduleRetry(generation: generation)
        }
    }

    private func scheduleRetry(generation: UInt64) {
        guard isActive, networkAvailable, retryWorkItem == nil else { return }
        let delay = min(30, 1 << min(retryAttempt, 5))
        retryAttempt += 1
        status = .retrying
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.isCurrent(generation), self.networkAvailable else { return }
            self.retryWorkItem = nil
            if self.listener.runningPort != nil {
                self.publishBonjour()
            } else {
                self.startListener()
            }
        }
        retryWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(delay), execute: workItem)
    }

    private func refreshStatus() {
        guard isActive else { return }
        if !networkAvailable {
            status = .waitingForNetwork
        } else if retryWorkItem != nil {
            status = .retrying
        } else if advertiser?.isPublished == true {
            status = connectedNodeCount > 0 ? .connected : .waitingForCamera
        } else if errorMessage != nil {
            status = .failed
        } else {
            status = .starting
        }
    }

    private func isCurrent(_ generation: UInt64) -> Bool {
        isActive && sessionGeneration == generation
    }
}
