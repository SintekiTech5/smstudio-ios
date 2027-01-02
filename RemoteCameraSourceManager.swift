import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox
import SwiftUI

enum RemoteCameraConnectionStatus: Equatable {
    case connecting
    case connected
    case decoding
    case signalLost
    case decoderError
    case disconnected

    var title: String {
        switch self {
        case .connecting: return "Connecting"
        case .connected: return "Connected"
        case .decoding: return "Decoding"
        case .signalLost: return "Signal lost"
        case .decoderError: return "Decoder error"
        case .disconnected: return "Disconnected"
        }
    }
}

final class RemoteCameraSource: ObservableObject, Identifiable {
    let id: UUID
    @Published var name: String
    @Published var deviceID: String?
    @Published var status: RemoteCameraConnectionStatus
    @Published var width: Int?
    @Published var height: Int?
    @Published var rotationDegrees: Int
    @Published var isPortrait: Bool?
    @Published var deviceOrientationDegrees: Int?
    @Published var lastFrameTime: Date?
    @Published private(set) var lastFrameAgeSeconds: Double?
    @Published private(set) var receivedFrameCount: UInt64 = 0
    @Published var errorMessage: String?
    var connectedAt: Date?
    var onProgramFrame: ((CVImageBuffer, CMTime, Int, Bool?) -> Void)?

    lazy var previewView = RemoteCameraPreviewView()

    var diagnosticsSummary: String {
        let age = lastFrameAgeSeconds.map { String(format: "%.1f s since frame", $0) }
            ?? "Waiting for first video frame"
        return "\(receivedFrameCount) decoded frames · \(age)"
    }

    func recordFrame(at date: Date = Date()) {
        lastFrameTime = date
        receivedFrameCount &+= 1
        lastFrameAgeSeconds = 0
        status = .decoding
        errorMessage = nil
    }

    func refreshSignalStatus(at date: Date) {
        let reference = lastFrameTime ?? connectedAt
        guard let reference else { return }
        let age = max(0, date.timeIntervalSince(reference))
        lastFrameAgeSeconds = age
        if age >= 3, status != .decoderError {
            status = .signalLost
        } else if age < 3, status == .signalLost {
            status = .decoding
        }
    }

    init(id: UUID) {
        self.id = id
        self.name = "Camera \(id.uuidString.prefix(8))"
        self.status = .connecting
        self.rotationDegrees = 0
    }
}

final class RemoteCameraPreviewView: UIView {
    let displayLayer = AVSampleBufferDisplayLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .black
        displayLayer.videoGravity = .resizeAspect
        layer.addSublayer(displayLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        displayLayer.frame = bounds
    }

    func reset() {
        displayLayer.flushAndRemoveImage()
    }

    func enqueue(_ sampleBuffer: CMSampleBuffer) {
        guard displayLayer.isReadyForMoreMediaData else { return }
        displayLayer.enqueue(sampleBuffer)
    }
}

struct RemoteCameraPreviewRepresentable: UIViewRepresentable {
    let previewView: RemoteCameraPreviewView

    func makeUIView(context: Context) -> RemoteCameraPreviewView {
        previewView
    }

    func updateUIView(_ uiView: RemoteCameraPreviewView, context: Context) {}
}

private final class RemoteCameraSession {
    let id: UUID
    let source: RemoteCameraSource
    let reassembler = SRTMediaReassembler()
    let rawAssembler = RawH264AccessUnitAssembler()
    let decoder: RemoteCameraH264Decoder

    init(id: UUID) {
        self.id = id
        source = RemoteCameraSource(id: id)
        decoder = RemoteCameraH264Decoder(source: source)
    }
}

final class RemoteCameraSourceManager: ObservableObject {
    @Published private(set) var sources: [RemoteCameraSource] = []
    @Published var selectedSourceID: UUID?
    @Published private(set) var errorMessage: String?

    private let stateQueue = DispatchQueue(label: "com.masterswitcher.remote-camera-sources")
    private var sessions: [UUID: RemoteCameraSession] = [:]
    private var signalMonitor: DispatchSourceTimer?
    var onRemoteAudioPacket: ((UUID, Data, UInt64) -> Void)?
    var onRemoteAudioRemoved: ((UUID) -> Void)?

    init() {
        let monitor = DispatchSource.makeTimerSource(queue: .main)
        monitor.schedule(deadline: .now() + .seconds(1), repeating: .seconds(1))
        monitor.setEventHandler { [weak self] in
            guard let self else { return }
            let now = Date()
            self.sources.forEach { $0.refreshSignalStatus(at: now) }
        }
        signalMonitor = monitor
        monitor.resume()
    }

    deinit {
        signalMonitor?.cancel()
    }

    func connectionOpened(_ id: UUID) {
        if Thread.isMainThread {
            let session = RemoteCameraSession(id: id)
            stateQueue.sync {
                self.sessions[id] = session
            }
            session.source.connectedAt = Date()
            sources.append(session.source)
            errorMessage = nil
            if selectedSourceID == nil {
                selectedSourceID = session.source.id
            }
            return
        }

        stateQueue.async { [weak self] in
            guard let self else { return }
            let session = RemoteCameraSession(id: id)
            self.sessions[id] = session
            DispatchQueue.main.async {
                session.source.connectedAt = Date()
                self.sources.append(session.source)
                self.errorMessage = nil
                if self.selectedSourceID == nil {
                    self.selectedSourceID = session.source.id
                }
            }
        }
    }

    func connectionClosed(_ id: UUID) {
        if Thread.isMainThread {
            var closedSession: RemoteCameraSession?
            stateQueue.sync {
                closedSession = self.sessions.removeValue(forKey: id)
            }
            guard let session = closedSession else { return }
            session.decoder.stop()
            sources.removeAll { $0.id == id }
            session.source.status = .disconnected
            session.source.previewView.reset()
            onRemoteAudioRemoved?(id)
            if selectedSourceID == id {
                selectedSourceID = sources.first?.id
            }
            return
        }

        stateQueue.async { [weak self] in
            guard let self, let session = self.sessions.removeValue(forKey: id) else { return }
            session.decoder.stop()
            DispatchQueue.main.async {
                self.sources.removeAll { $0.id == id }
                session.source.status = .disconnected
                session.source.previewView.reset()
                self.onRemoteAudioRemoved?(id)
                if self.selectedSourceID == id {
                    self.selectedSourceID = self.sources.first?.id
                }
            }
        }
    }

    func mediaPacket(_ id: UUID, data: Data) {
        stateQueue.async { [weak self] in
            guard let self, let session = self.sessions[id] else { return }
            do {
                guard let message = try session.reassembler.accept(data) else { return }
                if let deviceID = SRTMediaProtocol.parseRemoteDeviceID(message) {
                    DispatchQueue.main.async {
                        session.source.deviceID = deviceID
                        session.source.name = "Camera \(deviceID)"
                        session.source.status = .connected
                    }
                    return
                }
                if let audio = try SRTMediaProtocol.parseRemoteAudio(message) {
                    self.onRemoteAudioPacket?(id, audio.pcm, audio.presentationTimeUs)
                    return
                }
                if let video = try SRTMediaProtocol.parseVideo(message) {
                    DispatchQueue.main.async {
                        session.source.width = video.width
                        session.source.height = video.height
                        session.source.rotationDegrees = video.rotationDegrees ?? 0
                        session.source.isPortrait = video.isPortrait
                        session.source.deviceOrientationDegrees = video.deviceOrientationDegrees
                    }
                    session.decoder.decode(video.accessUnit, presentationTimeUs: video.presentationTimeUs)
                    return
                }
                if message.count >= 4 &&
                    message.readLittleEndianUInt32(at: 0) != SRTMediaReassembler.ordinaryMagic {
                    let accessUnits = try session.rawAssembler.accept(message)
                    for accessUnit in accessUnits {
                        session.decoder.decode(accessUnit)
                        DispatchQueue.main.async {
                            session.source.lastFrameTime = Date()
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    session.source.status = .decoderError
                    session.source.errorMessage = error.localizedDescription
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func select(_ source: RemoteCameraSource) {
        guard sources.contains(where: { $0.id == source.id }) else { return }
        selectedSourceID = source.id
    }

    func setProgramFrameHandler(
        for id: UUID,
        handler: @escaping (CVImageBuffer, CMTime, Int, Bool?) -> Void
    ) {
        stateQueue.async { [weak self] in
            guard let self, let session = self.sessions[id] else { return }
            session.source.onProgramFrame = handler
        }
    }

    func stop() {
        stateQueue.async { [weak self] in
            guard let self else { return }
            let sessions = Array(self.sessions.values)
            self.sessions.removeAll()
            sessions.forEach { $0.decoder.stop() }
            DispatchQueue.main.async {
                self.sources.forEach { $0.previewView.reset() }
                self.sources.removeAll()
                self.selectedSourceID = nil
                self.errorMessage = nil
            }
        }
    }
}

private extension Data {
    func readLittleEndianUInt32(at offset: Int) -> UInt32 {
        UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }
}
