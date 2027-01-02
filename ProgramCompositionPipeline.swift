import AVFoundation
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import QuartzCore
import SwiftUI

enum ProductionSourceKind: Equatable, Hashable {
    case local
    case remote(UUID)

    var title: String {
        switch self {
        case .local: return "Local camera"
        case .remote: return "Remote camera"
        }
    }

}

enum ProgramLayoutPreset: String, CaseIterable, Identifiable, Hashable {
    case full
    case sideBySide
    case pictureInPicture
    case splitTopBottom
    case custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .full: return "Full"
        case .sideBySide: return "Side by side"
        case .pictureInPicture: return "Picture in picture"
        case .splitTopBottom: return "Top/bottom"
        case .custom: return "Custom"
        }
    }
}

struct CompositionLayout: Equatable {
    static let outputWidth = 1920
    static let outputHeight = 1080

    static func fitRect(
        sourceWidth: Int,
        sourceHeight: Int,
        mirrored: Bool = false,
        outputWidth: Int = CompositionLayout.outputWidth,
        outputHeight: Int = CompositionLayout.outputHeight
    ) -> CGRect {
        guard sourceWidth > 0, sourceHeight > 0 else {
            return CGRect(x: 0, y: 0, width: outputWidth, height: outputHeight)
        }

        let sourceAspect = CGFloat(sourceWidth) / CGFloat(sourceHeight)
        let outputAspect = CGFloat(outputWidth) / CGFloat(outputHeight)
        if sourceAspect > outputAspect {
            let width = CGFloat(outputWidth)
            let height = width / sourceAspect
            let y = (CGFloat(outputHeight) - height) / 2
            return CGRect(x: 0, y: y, width: width, height: height)
        } else {
            let height = CGFloat(outputHeight)
            let width = height * sourceAspect
            let x = (CGFloat(outputWidth) - width) / 2
            return CGRect(x: x, y: 0, width: width, height: height)
        }
    }
}

final class ProgramOutputPreviewView: UIView {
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

struct ProgramOutputPreviewRepresentable: UIViewRepresentable {
    let previewView: ProgramOutputPreviewView
    var videoGravity: AVLayerVideoGravity = .resizeAspect

    func makeUIView(context: Context) -> ProgramOutputPreviewView {
        if previewView.displayLayer.videoGravity != videoGravity {
            previewView.displayLayer.videoGravity = videoGravity
        }
        return previewView
    }

    func updateUIView(_ uiView: ProgramOutputPreviewView, context: Context) {
        if uiView.displayLayer.videoGravity != videoGravity {
            uiView.displayLayer.videoGravity = videoGravity
        }
    }
}

final class ProgramCompositionPipeline: ObservableObject {
    @Published var selectedProgramSource: ProductionSourceKind? = .local
    @Published private(set) var status = "Program output stopped"
    @Published private(set) var errorMessage: String?
    let outputPreviewView = ProgramOutputPreviewView()
    var onSharedVideoSample: ((CMSampleBuffer) -> Void)?
    var onSelectionChanged: ((ProductionSourceKind?) -> Void)?

    private let renderQueue = DispatchQueue(
        label: "com.masterswitcher.program-composition",
        qos: .userInitiated
    )
    private let cameraOptionsLock = NSLock()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false, .cacheIntermediates: false])
    private var pixelBufferPool: CVPixelBufferPool?
    private var formatDescription: CMVideoFormatDescription?
    private var lastPresentationTime = CMTime.invalid
    private var started = false
    private var selectedLocalPosition: AVCaptureDevice.Position = .back
    private var localMirrorEnabled = true
    private var graphicsEnabled = true
    private struct ProgramSourceFrame {
        let pixelBuffer: CVPixelBuffer
        let mirrored: Bool
        let rotationDegrees: Int
        let receivedAt: Date
    }
    private var latestSourceFrames: [ProductionSourceKind: ProgramSourceFrame] = [:]
    private var remoteSourceOrder: [UUID] = []
    private var lastOutputFrameTime: TimeInterval = 0
    private let maximumRemoteLayoutSources = 4
    var graphicsManager: GraphicsTemplateManager?
    private let graphicsRenderer = OperatorGraphicsRenderer()
    private var outputWidth = CompositionLayout.outputWidth
    private var outputHeight = CompositionLayout.outputHeight
    private var outputFrameRate = 30
    @Published var layoutPreset: ProgramLayoutPreset = .full
    @Published var programTransitionEnabled = false
    @Published var programTransitionType = 0
    @Published var programTransitionDurationMs = 600
    @Published private(set) var customLayoutFrames: [CGRect] =
        ProgramCompositionPipeline.defaultCustomLayoutFrames
    @Published var customLayoutInputIndex = 0
    @Published private(set) var instantReplayActive = false
    @Published private(set) var replayStatus: String?
    private struct ReplayFrame {
        let sampleBuffer: CMSampleBuffer
        let recordedAt: TimeInterval
    }
    private var replayFrames: [ReplayFrame] = []
    private var replayTimer: DispatchSourceTimer?
    private var replayCameraLabel = "CAM 1"
    private var remoteCameraLabels: [UUID: String] = [:]
    private var lastProgramImage: CIImage?
    private var transitionFromImage: CIImage?
    private var transitionStartedAt: TimeInterval?
    private var renderTransitionEnabled = false
    private var renderTransitionType = 0
    private var renderTransitionDurationMs = 600

    init() {
        programTransitionEnabled = UserDefaults.standard.object(
            forKey: Self.transitionEnabledDefaultsKey
        ) as? Bool ?? true
        let savedType = UserDefaults.standard.integer(forKey: Self.transitionTypeDefaultsKey)
        programTransitionType = (0...11).contains(savedType) ? savedType : 0
        let savedDuration = UserDefaults.standard.integer(
            forKey: Self.transitionDurationDefaultsKey
        )
        programTransitionDurationMs = (100...3000).contains(savedDuration)
            ? savedDuration
            : 600
        renderTransitionEnabled = programTransitionEnabled
        renderTransitionType = programTransitionType
        renderTransitionDurationMs = programTransitionDurationMs
        if let data = UserDefaults.standard.data(forKey: Self.customLayoutDefaultsKey),
           let frames = try? JSONDecoder().decode([NormalizedProgramFrame].self, from: data),
           frames.count == Self.defaultCustomLayoutFrames.count {
            customLayoutFrames = frames.map(\.rect)
        }
        customLayoutInputIndex = min(
            max(UserDefaults.standard.integer(forKey: Self.customLayoutInputDefaultsKey), 0),
            Self.defaultCustomLayoutFrames.count - 1
        )
    }

    func start() {
        guard !started else { return }
        started = true
        renderQueue.async {
            self.createOutputFormatAndPool()
            DispatchQueue.main.async {
                self.status = "Program output ready"
            }
        }
    }

    func stop() {
        started = false
        selectedProgramSource = .local
        renderQueue.async {
            self.replayTimer?.cancel()
            self.replayTimer = nil
            self.replayFrames.removeAll(keepingCapacity: false)
            self.latestSourceFrames.removeAll()
            self.lastProgramImage = nil
            self.transitionFromImage = nil
            self.transitionStartedAt = nil
            self.pixelBufferPool = nil
            self.formatDescription = nil
        }
        instantReplayActive = false
        DispatchQueue.main.async {
            self.outputPreviewView.reset()
            self.status = "Program output stopped"
        }
    }

    func select(_ source: ProductionSourceKind?) {
        let previousSource = selectedProgramSource
        selectedProgramSource = source
        switch source {
        case .local:
            setReplayCameraLabel("CAM 1")
        case .remote(let id):
            setReplayCameraLabel(remoteCameraLabels[id] ?? "REMOTE")
        case nil:
            break
        }
        onSelectionChanged?(source)
        guard previousSource != source else { return }
        renderQueue.async { [weak self] in
            guard let self else { return }
            if self.renderTransitionEnabled,
               self.renderTransitionType != 11,
               let outgoing = self.lastProgramImage {
                self.transitionFromImage = outgoing
                self.transitionStartedAt = CACurrentMediaTime()
            } else {
                self.transitionFromImage = nil
                self.transitionStartedAt = nil
            }
        }
        DispatchQueue.main.async {
            self.status = source == nil
                ? "No program source selected"
                : "Program source: \(source?.title ?? "")"
        }
    }

    func setRemoteSourceOrder(_ remoteIDs: [UUID]) {
        let remoteIDs = Array(remoteIDs.prefix(maximumRemoteLayoutSources))
        remoteCameraLabels.removeAll(keepingCapacity: true)
        for (index, id) in remoteIDs.enumerated() where remoteCameraLabels[id] == nil {
            remoteCameraLabels[id] = "CAM \(index + 2)"
        }
        if case let .remote(id)? = selectedProgramSource {
            setReplayCameraLabel(remoteCameraLabels[id] ?? "REMOTE")
        }
        let validIDs = Set(remoteIDs)
        renderQueue.async { [weak self] in
            guard let self else { return }
            self.remoteSourceOrder = remoteIDs
            self.latestSourceFrames = self.latestSourceFrames.filter { key, _ in
                guard case let .remote(id) = key else { return true }
                return validIDs.contains(id)
            }
        }
    }

    private func setReplayCameraLabel(_ label: String) {
        replayCameraLabel = label
        graphicsRenderer.setReplayCameraLabel(label)
    }

    func setProgramTransition(enabled: Bool, type: Int, durationMs: Int) {
        guard (0...11).contains(type), (100...3000).contains(durationMs) else {
            errorMessage = "Transition type or duration is outside the supported range."
            return
        }
        programTransitionEnabled = enabled
        programTransitionType = type
        programTransitionDurationMs = durationMs
        renderQueue.async {
            self.renderTransitionEnabled = enabled
            self.renderTransitionType = type
            self.renderTransitionDurationMs = durationMs
        }
        UserDefaults.standard.set(enabled, forKey: Self.transitionEnabledDefaultsKey)
        UserDefaults.standard.set(type, forKey: Self.transitionTypeDefaultsKey)
        UserDefaults.standard.set(durationMs, forKey: Self.transitionDurationDefaultsKey)
        errorMessage = nil
    }

    static let transitionNames = [
        "Cross dissolve", "Fade through black", "Fade through white",
        "Wipe left", "Wipe right", "Push", "Slide", "Zoom",
        "Iris", "Split", "Stinger", "Cut"
    ]

    private func applyProgramTransition(
        from source: CIImage?,
        to target: CIImage,
        at now: TimeInterval
    ) -> CIImage {
        guard let source,
              let transitionStartedAt,
              renderTransitionEnabled,
              renderTransitionType != 11 else {
            return target
        }
        let extent = CGRect(x: 0, y: 0, width: outputWidth, height: outputHeight)
        let progress = min(
            max((now - transitionStartedAt) / (Double(renderTransitionDurationMs) / 1_000), 0),
            1
        )
        if progress >= 1 {
            transitionFromImage = nil
            self.transitionStartedAt = nil
            return target
        }

        func blend(_ foreground: CIImage, over background: CIImage,
                   mask: CIImage) -> CIImage? {
            guard let filter = CIFilter(name: "CIBlendWithMask") else { return nil }
            filter.setValue(foreground, forKey: kCIInputImageKey)
            filter.setValue(background, forKey: kCIInputBackgroundImageKey)
            filter.setValue(mask, forKey: kCIInputMaskImageKey)
            return filter.outputImage?.cropped(to: extent)
        }

        func constantMask(_ value: CGFloat) -> CIImage {
            CIImage(color: CIColor(red: value, green: value, blue: value))
                .cropped(to: extent)
        }

        func linearMask(from start: CGPoint, to end: CGPoint,
                        colorsReversed: Bool = false) -> CIImage? {
            guard let filter = CIFilter(name: "CILinearGradient") else { return nil }
            filter.setValue(CIVector(cgPoint: start), forKey: "inputPoint0")
            filter.setValue(CIVector(cgPoint: end), forKey: "inputPoint1")
            filter.setValue(colorsReversed ? CIColor.black : CIColor.white,
                            forKey: "inputColor0")
            filter.setValue(colorsReversed ? CIColor.white : CIColor.black,
                            forKey: "inputColor1")
            return filter.outputImage?.cropped(to: extent)
        }

        let output: CIImage?
        switch renderTransitionType {
        case 0:
            output = blend(target, over: source, mask: constantMask(CGFloat(progress)))
        case 1, 2:
            let blank = CIImage(
                color: renderTransitionType == 1 ? CIColor.black : CIColor.white
            ).cropped(to: extent)
            if progress < 0.5 {
                output = blend(blank, over: source, mask: constantMask(CGFloat(progress * 2)))
            } else {
                output = blend(
                    target,
                    over: blank,
                    mask: constantMask(CGFloat((progress - 0.5) * 2))
                )
            }
        case 3, 4:
            let x = CGFloat(progress) * extent.width
            let isRightWipe = renderTransitionType == 3
            let boundary = isRightWipe ? extent.width - x : x
            output = linearMask(
                from: CGPoint(x: boundary - 8, y: 0),
                to: CGPoint(x: boundary + 8, y: 0),
                colorsReversed: isRightWipe
            ).flatMap { blend(target, over: source, mask: $0) }
        case 5, 6:
            let horizontal = renderTransitionType == 5
            let distance = CGFloat(progress) * (horizontal ? extent.width : extent.height)
            let oldOffset = horizontal
                ? CGAffineTransform(translationX: -distance, y: 0)
                : CGAffineTransform(translationX: 0, y: -distance)
            let newOffset = horizontal
                ? CGAffineTransform(translationX: extent.width - distance, y: 0)
                : CGAffineTransform(translationX: 0, y: extent.height - distance)
            let outgoing = source.transformed(by: oldOffset).cropped(to: extent)
            let incoming = target.transformed(by: newOffset).cropped(to: extent)
            output = incoming.composited(over: outgoing).cropped(to: extent)
        case 7:
            let center = CGPoint(x: extent.midX, y: extent.midY)
            let oldScale = CGFloat(1 + progress * 0.35)
            let newScale = CGFloat(1.35 - progress * 0.35)
            let oldTransform = CGAffineTransform(translationX: center.x, y: center.y)
                .scaledBy(x: oldScale, y: oldScale)
                .translatedBy(x: -center.x, y: -center.y)
            let newTransform = CGAffineTransform(translationX: center.x, y: center.y)
                .scaledBy(x: newScale, y: newScale)
                .translatedBy(x: -center.x, y: -center.y)
            let outgoing = source.transformed(by: oldTransform).cropped(to: extent)
            let incoming = target.transformed(by: newTransform).cropped(to: extent)
            output = blend(incoming, over: outgoing, mask: constantMask(CGFloat(progress)))
        case 8:
            guard let gradient = CIFilter(name: "CIRadialGradient") else {
                output = nil
                break
            }
            let radius = CGFloat(progress) * hypot(extent.width, extent.height) / 2
            gradient.setValue(CIVector(cgPoint: CGPoint(x: extent.midX, y: extent.midY)),
                              forKey: "inputCenter")
            gradient.setValue(max(0, radius - 8), forKey: "inputRadius0")
            gradient.setValue(radius + 8, forKey: "inputRadius1")
            gradient.setValue(CIColor.white, forKey: "inputColor0")
            gradient.setValue(CIColor.black, forKey: "inputColor1")
            output = gradient.outputImage.flatMap {
                blend(target, over: source, mask: $0.cropped(to: extent))
            }
        case 9:
            let halfWidth = CGFloat(progress) * extent.width / 2
            let left = extent.midX - halfWidth
            let right = extent.midX + halfWidth
            guard let leftMask = linearMask(
                from: CGPoint(x: left - 8, y: 0),
                to: CGPoint(x: left + 8, y: 0),
                colorsReversed: true
            ), let rightMask = linearMask(
                from: CGPoint(x: right + 8, y: 0),
                to: CGPoint(x: right - 8, y: 0),
                colorsReversed: true
            ), let multiply = CIFilter(name: "CIMultiplyBlendMode") else {
                output = nil
                break
            }
            multiply.setValue(leftMask, forKey: kCIInputImageKey)
            multiply.setValue(rightMask, forKey: kCIInputBackgroundImageKey)
            output = multiply.outputImage.flatMap {
                blend(target, over: source, mask: $0.cropped(to: extent))
            }
        case 10:
            let boundary = CGFloat(1.4 - progress * 1.8) * extent.width
            let diagonal = extent.height * 0.45
            output = linearMask(
                from: CGPoint(x: boundary - diagonal - 8, y: extent.height),
                to: CGPoint(x: boundary + diagonal + 8, y: 0)
            ).flatMap { blend(target, over: source, mask: $0) }
        default:
            output = target
        }
        guard let output else {
            DispatchQueue.main.async {
                self.errorMessage = "Unable to render the selected program transition."
            }
            transitionFromImage = nil
            self.transitionStartedAt = nil
            return target
        }
        return output
    }

    func setLocalCameraAvailable(_ available: Bool) {
        guard !available else { return }
        renderQueue.async { [weak self] in
            self?.latestSourceFrames.removeValue(forKey: .local)
        }
    }

    func setAudioAnalysis(level: Float, frequencyBands: [Float], waveform: [Float]) {
        graphicsRenderer.setAudioAnalysis(
            level: level,
            frequencyBands: frequencyBands,
            waveform: waveform
        )
    }

    func setOutputConfiguration(width: Int, height: Int, frameRate: Int) {
        guard (width == 1280 && height == 720) || (width == 1920 && height == 1080),
              (24...30).contains(frameRate) else {
            errorMessage = "Choose 720p or 1080p and a frame rate from 24 to 30 fps."
            return
        }
        renderQueue.async {
            self.outputWidth = width
            self.outputHeight = height
            self.outputFrameRate = frameRate
            self.lastOutputFrameTime = 0
            self.createOutputFormatAndPool()
        }
    }

    func updateLocalFrame(_ sampleBuffer: CMSampleBuffer) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        cameraOptionsLock.lock()
        let mirrored = localMirrorEnabled && selectedLocalPosition == .front
        cameraOptionsLock.unlock()
        render(pixelBuffer: pixelBuffer,
               presentationTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer),
               sourceWidth: CVPixelBufferGetWidth(pixelBuffer),
               sourceHeight: CVPixelBufferGetHeight(pixelBuffer),
               mirrored: mirrored,
               source: .local)
    }

    func updateRemoteFrame(
        remoteID: UUID,
        imageBuffer: CVImageBuffer,
        presentationTime: CMTime,
        rotationDegrees: Int = 0,
        isPortrait: Bool? = nil
    ) {
        guard let pixelBuffer = imageBuffer as? CVPixelBuffer else { return }
        var sourceWidth = CVPixelBufferGetWidth(pixelBuffer)
        var sourceHeight = CVPixelBufferGetHeight(pixelBuffer)
        if rotationDegrees == 90 || rotationDegrees == 270 {
            swap(&sourceWidth, &sourceHeight)
        }
        render(pixelBuffer: pixelBuffer,
               presentationTime: presentationTime,
               sourceWidth: sourceWidth,
               sourceHeight: sourceHeight,
               mirrored: false,
               rotationDegrees: rotationDegrees,
               source: .remote(remoteID))
    }

    func setLocalPosition(_ position: AVCaptureDevice.Position) {
        cameraOptionsLock.lock()
        selectedLocalPosition = position
        cameraOptionsLock.unlock()
    }

    func setLocalMirrorEnabled(_ enabled: Bool) {
        cameraOptionsLock.lock()
        localMirrorEnabled = enabled
        cameraOptionsLock.unlock()
    }

    func setGraphicsEnabled(_ enabled: Bool) {
        renderQueue.async { [weak self] in
            self?.graphicsEnabled = enabled
        }
    }

    func setLayout(_ preset: ProgramLayoutPreset) {
        layoutPreset = preset
    }

    func setCustomLayoutFrames(_ frames: [CGRect]) {
        guard frames.count == Self.defaultCustomLayoutFrames.count else { return }
        customLayoutFrames = frames.map { frame in
            let width = min(max(frame.width, 0.12), 1)
            let height = min(max(frame.height, 0.12), 1)
            let x = min(max(frame.minX, 0), 1 - width)
            let y = min(max(frame.minY, 0), 1 - height)
            return CGRect(x: x, y: y, width: width, height: height)
        }
        do {
            let data = try JSONEncoder().encode(
                customLayoutFrames.map { NormalizedProgramFrame($0) }
            )
            UserDefaults.standard.set(data, forKey: Self.customLayoutDefaultsKey)
        } catch {
            errorMessage = "Unable to save custom layout: \(error.localizedDescription)"
        }
    }

    func setCustomLayoutInputIndex(_ index: Int) {
        customLayoutInputIndex = min(max(index, 0), customLayoutFrames.count - 1)
        UserDefaults.standard.set(customLayoutInputIndex, forKey: Self.customLayoutInputDefaultsKey)
    }

    func startInstantReplay(seconds: Double = 10) {
        let duration = min(max(seconds.isFinite ? seconds : 10, 1), 10)
        renderQueue.async { [weak self] in
            guard let self else { return }
            self.replayTimer?.cancel()
            self.replayTimer = nil
            let cutoff = CACurrentMediaTime() - duration
            let frames = self.replayFrames.filter { $0.recordedAt >= cutoff }
            guard !frames.isEmpty else {
                DispatchQueue.main.async {
                    self.replayStatus = "Replay is unavailable until program frames arrive."
                    self.instantReplayActive = false
                }
                return
            }
            var index = 0
            let replayStart = CACurrentMediaTime()
            let presentationBase = CMClockGetTime(CMClockGetHostTimeClock())
            let timer = DispatchSource.makeTimerSource(queue: self.renderQueue)
            timer.schedule(deadline: .now(), repeating: .milliseconds(16))
            timer.setEventHandler { [weak self] in
                guard let self else { return }
                guard index < frames.count else {
                    self.replayTimer?.cancel()
                    self.replayTimer = nil
                    DispatchQueue.main.async {
                        self.instantReplayActive = false
                        self.replayStatus = "Replay complete · \(self.replayCameraLabel)"
                    }
                    return
                }
                let elapsed = frames[index].recordedAt - (frames.first?.recordedAt ?? 0)
                guard CACurrentMediaTime() - replayStart >= elapsed else { return }
                let presentationTime = CMTimeAdd(
                    presentationBase,
                    CMTime(seconds: elapsed, preferredTimescale: 1_000_000)
                )
                guard let replaySample = self.makeReplaySample(
                    frames[index].sampleBuffer,
                    presentationTime: presentationTime
                ) else {
                    index += 1
                    return
                }
                self.onSharedVideoSample?(replaySample)
                DispatchQueue.main.async {
                    self.outputPreviewView.enqueue(replaySample)
                }
                index += 1
            }
            self.replayTimer = timer
            DispatchQueue.main.async {
                self.instantReplayActive = true
                let seconds = max(
                    0,
                    (frames.last?.recordedAt ?? 0) - (frames.first?.recordedAt ?? 0)
                )
                self.replayStatus = String(
                    format: "Replaying %@ · %.1f s",
                    self.replayCameraLabel,
                    seconds
                )
            }
            timer.resume()
        }
    }

    func stopInstantReplay() {
        renderQueue.async { [weak self] in
            guard let self else { return }
            self.replayTimer?.cancel()
            self.replayTimer = nil
            DispatchQueue.main.async {
                self.instantReplayActive = false
                self.replayStatus = "Replay stopped"
            }
        }
    }

    private func makeReplaySample(
        _ source: CMSampleBuffer,
        presentationTime: CMTime
    ) -> CMSampleBuffer? {
        guard let imageBuffer = CMSampleBufferGetImageBuffer(source),
              let formatDescription = CMSampleBufferGetFormatDescription(source) else {
            return nil
        }
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 30),
            presentationTimeStamp: presentationTime,
            decodeTimeStamp: .invalid
        )
        var sample: CMSampleBuffer?
        let status = CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: imageBuffer,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sample
        )
        return status == noErr ? sample : nil
    }

    func fallbackAfterRemoteDisconnection(_ remainingSources: [RemoteCameraSource]) {
        guard case let .remote(id)? = selectedProgramSource,
              remainingSources.contains(where: { $0.id == id }) == false else { return }
        select(remainingSources.first.map { .remote($0.id) })
    }

    private static let customLayoutDefaultsKey = "smstudio.program.custom-layout.frames"
    private static let customLayoutInputDefaultsKey = "smstudio.program.custom-layout.selected-input"
    private static let transitionEnabledDefaultsKey = "smstudio.program.transition.enabled"
    private static let transitionTypeDefaultsKey = "smstudio.program.transition.type"
    private static let transitionDurationDefaultsKey = "smstudio.program.transition.duration-ms"
    private static let defaultCustomLayoutFrames: [CGRect] = [
        CGRect(x: 0, y: 0, width: 1, height: 1),
        CGRect(x: 0.68, y: 0.68, width: 0.28, height: 0.28),
        CGRect(x: 0.02, y: 0.02, width: 0.28, height: 0.28),
        CGRect(x: 0.68, y: 0.02, width: 0.28, height: 0.28),
        CGRect(x: 0.36, y: 0.02, width: 0.28, height: 0.28)
    ]

    private struct NormalizedProgramFrame: Codable {
        var x: Double
        var y: Double
        var width: Double
        var height: Double

        init(_ rect: CGRect) {
            x = Double(rect.minX)
            y = Double(rect.minY)
            width = Double(rect.width)
            height = Double(rect.height)
        }

        var rect: CGRect {
            CGRect(
                x: CGFloat(x),
                y: CGFloat(y),
                width: CGFloat(width),
                height: CGFloat(height)
            )
        }
    }

    private func createOutputFormatAndPool() {
        var formatDescription: CMVideoFormatDescription?
        let status = CMVideoFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            codecType: CMVideoCodecType(kCVPixelFormatType_32BGRA),
            width: Int32(outputWidth),
            height: Int32(outputHeight),
            extensions: nil,
            formatDescriptionOut: &formatDescription
        )
        guard status == noErr else {
            errorMessage = "Unable to create program format description."
            return
        }
        self.formatDescription = formatDescription

        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: outputWidth,
            kCVPixelBufferHeightKey as String: outputHeight,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(kCFAllocatorDefault,
                                nil,
                                attributes as CFDictionary,
                                &pool)
        pixelBufferPool = pool
    }

    private func composeMultipleCameraLayout(at date: Date) -> CIImage {
        let outputRect = CGRect(
            x: 0,
            y: 0,
            width: outputWidth,
            height: outputHeight
        )
        var composed = CIImage(color: .black).cropped(to: outputRect)
        var sourceOrder: [ProductionSourceKind] = [.local]
            + remoteSourceOrder.map { .remote($0) }
        if layoutPreset != .custom,
           let selectedProgramSource,
           let index = sourceOrder.firstIndex(of: selectedProgramSource) {
            sourceOrder.remove(at: index)
            sourceOrder.insert(selectedProgramSource, at: 0)
        }
        let frames: [CGRect]
        switch layoutPreset {
        case .full:
            return composed
        case .sideBySide:
            frames = [
                CGRect(x: 0, y: 0, width: 0.5, height: 1),
                CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
            ]
        case .pictureInPicture:
            frames = [
                CGRect(x: 0, y: 0, width: 1, height: 1),
                CGRect(x: 0.66, y: 0.04, width: 0.30, height: 0.30)
            ]
        case .splitTopBottom:
            frames = [
                CGRect(x: 0, y: 0, width: 1, height: 0.5),
                CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
            ]
        case .custom:
            frames = customLayoutFrames
        }
        for (index, source) in sourceOrder.prefix(frames.count).enumerated() {
            guard let frame = latestSourceFrames[source],
                  date.timeIntervalSince(frame.receivedAt) <= 3 else { continue }
            let normalized = frames[index]
            let rect = CGRect(
                x: normalized.minX * CGFloat(outputWidth),
                y: (1 - normalized.maxY) * CGFloat(outputHeight),
                width: normalized.width * CGFloat(outputWidth),
                height: normalized.height * CGFloat(outputHeight)
            )
            var image = CIImage(cvPixelBuffer: frame.pixelBuffer)
            if frame.mirrored {
                image = image.transformed(by: CGAffineTransform(scaleX: -1, y: 1)
                    .translatedBy(x: -image.extent.width, y: 0))
            }
            if frame.rotationDegrees != 0 {
                let center = image.extent
                image = image.transformed(
                    by: CGAffineTransform(translationX: center.midX, y: center.midY)
                        .rotated(by: CGFloat(frame.rotationDegrees) * .pi / 180)
                        .translatedBy(x: -center.midX, y: -center.midY)
                )
            }
            let scale = max(rect.width / image.extent.width,
                            rect.height / image.extent.height)
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            image = image.transformed(
                by: CGAffineTransform(
                    translationX: rect.midX - image.extent.midX,
                    y: rect.midY - image.extent.midY
                )
            )
            composed = image.cropped(to: rect).composited(over: composed)
        }
        return composed
    }

    private func render(
        pixelBuffer: CVPixelBuffer,
        presentationTime: CMTime,
        sourceWidth: Int,
        sourceHeight: Int,
        mirrored: Bool,
        rotationDegrees: Int = 0,
        source: ProductionSourceKind
    ) {
        guard started else { return }
        renderQueue.async { [weak self] in
            guard let self,
                  let pool = self.pixelBufferPool else { return }
            if case let .remote(id) = source,
               self.remoteSourceOrder.count == self.maximumRemoteLayoutSources,
               !self.remoteSourceOrder.contains(id) {
                return
            }
            self.latestSourceFrames[source] = ProgramSourceFrame(
                pixelBuffer: pixelBuffer,
                mirrored: mirrored,
                rotationDegrees: rotationDegrees,
                receivedAt: Date()
            )
            if self.layoutPreset == .full && self.selectedProgramSource != source {
                return
            }
            let frameTime = CACurrentMediaTime()
            guard frameTime - self.lastOutputFrameTime >= 1.0 / Double(self.outputFrameRate) else {
                return
            }
            self.lastOutputFrameTime = frameTime
            var outputBuffer: CVPixelBuffer?
            let poolStatus = CVPixelBufferPoolCreatePixelBuffer(
                kCFAllocatorDefault,
                pool,
                &outputBuffer
            )
            guard poolStatus == kCVReturnSuccess,
                  let outputBuffer else { return }

            CVPixelBufferLockBaseAddress(outputBuffer, [])
            defer { CVPixelBufferUnlockBaseAddress(outputBuffer, []) }
            let composed: CIImage
            if self.layoutPreset != .full {
                let now = Date()
                composed = self.composeMultipleCameraLayout(at: now)
            } else {
                guard self.selectedProgramSource == source else { return }
                var rect = CompositionLayout.fitRect(
                    sourceWidth: sourceWidth,
                    sourceHeight: sourceHeight,
                    mirrored: mirrored,
                    outputWidth: self.outputWidth,
                    outputHeight: self.outputHeight
                )
                switch self.layoutPreset {
                case .full:
                    break
                case .sideBySide:
                    rect = CGRect(
                        x: 0,
                        y: rect.midY - rect.height / 2,
                        width: min(rect.width, CGFloat(self.outputWidth) / 2),
                        height: rect.height
                    )
                case .pictureInPicture:
                    let scale: CGFloat = 0.32
                    rect = CGRect(
                        x: CGFloat(self.outputWidth) * (1 - scale) - 24,
                        y: CGFloat(self.outputHeight) * (1 - scale) - 24,
                        width: CGFloat(self.outputWidth) * scale,
                        height: CGFloat(self.outputHeight) * scale
                    )
                case .splitTopBottom:
                    rect = CGRect(
                        x: rect.midX - rect.width / 2,
                        y: 0,
                        width: rect.width,
                        height: CGFloat(self.outputHeight) / 2
                    )
                case .custom:
                    break
                }
                var image = CIImage(cvPixelBuffer: pixelBuffer)
                if mirrored {
                    image = image.transformed(by: CGAffineTransform(scaleX: -1, y: 1)
                        .translatedBy(x: -image.extent.width, y: 0))
                }
                if rotationDegrees != 0 {
                    let angle = CGFloat(rotationDegrees) * .pi / 180
                    let center = image.extent
                    image = image.transformed(
                        by: CGAffineTransform(translationX: center.midX, y: center.midY)
                            .rotated(by: angle)
                            .translatedBy(x: -center.midX, y: -center.midY)
                    )
                }
                let scale = min(rect.width / image.extent.width,
                                rect.height / image.extent.height)
                image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                let background = CIImage(color: .black).cropped(
                    to: CGRect(x: 0, y: 0,
                               width: self.outputWidth,
                               height: self.outputHeight)
                )
                let centered = image.transformed(
                    by: CGAffineTransform(
                        translationX: rect.midX - image.extent.midX,
                        y: rect.midY - image.extent.midY
                    )
                )
                composed = centered.composited(over: background)
            }
            let composedWithGraphics: CIImage
            if self.graphicsEnabled, let graphicsManager = self.graphicsManager {
                composedWithGraphics = self.graphicsRenderer.render(
                    graphicsManager.activeTemplates,
                    preview: nil,
                    baseImage: composed,
                    at: CGSize(width: self.outputWidth,
                               height: self.outputHeight)
                )
            } else {
                composedWithGraphics = composed
            }
            let programImage = self.applyProgramTransition(
                from: self.transitionFromImage,
                to: composedWithGraphics,
                at: frameTime
            )
            let outputRect = CGRect(
                x: 0,
                y: 0,
                width: self.outputWidth,
                height: self.outputHeight
            )
            ciContext.render(programImage, to: outputBuffer,
                             bounds: outputRect,
                             colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            self.lastProgramImage = programImage

            guard let formatDescription = self.formatDescription else { return }
            var sampleBuffer: CMSampleBuffer?
            var outputPresentationTime = presentationTime
            if !outputPresentationTime.isValid {
                let seconds = Date().timeIntervalSince1970
                outputPresentationTime = CMTime(
                    value: Int64(seconds * 1_000_000),
                    timescale: 1_000_000
                )
            }
            var timing = CMSampleTimingInfo(
                duration: CMTime(value: 1, timescale: CMTimeScale(self.outputFrameRate)),
                presentationTimeStamp: outputPresentationTime,
                decodeTimeStamp: .invalid
            )
            let status = CMSampleBufferCreateForImageBuffer(
                allocator: kCFAllocatorDefault,
                imageBuffer: outputBuffer,
                dataReady: true,
                makeDataReadyCallback: nil,
                refcon: nil,
                formatDescription: formatDescription,
                sampleTiming: &timing,
                sampleBufferOut: &sampleBuffer
            )
            guard status == noErr, let sampleBuffer else { return }
            self.replayFrames.append(
                ReplayFrame(
                    sampleBuffer: sampleBuffer,
                    recordedAt: CACurrentMediaTime()
                )
            )
            if self.replayFrames.count > 300 {
                self.replayFrames.removeFirst(self.replayFrames.count - 300)
            }
            if self.replayTimer != nil { return }
            self.onSharedVideoSample?(sampleBuffer)
            DispatchQueue.main.async {
                self.outputPreviewView.enqueue(sampleBuffer)
            }
        }
    }
}
