import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import SwiftUI
import UIKit

enum LocalCameraStatus: Equatable {
    case stopped
    case requestingPermission
    case starting
    case running
    case interrupted
    case failed

    var title: String {
        switch self {
        case .stopped: return "Stopped"
        case .requestingPermission: return "Requesting camera permission"
        case .starting: return "Starting camera"
        case .running: return "Local camera active"
        case .interrupted: return "Camera interrupted"
        case .failed: return "Camera unavailable"
        }
    }
}

final class LocalCameraPreviewView: UIView {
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
        if displayLayer.isReadyForMoreMediaData {
            displayLayer.enqueue(sampleBuffer)
        }
    }
}

struct LocalCameraPreviewRepresentable: UIViewRepresentable {
    let previewView: LocalCameraPreviewView

    func makeUIView(context: Context) -> LocalCameraPreviewView {
        previewView
    }

    func updateUIView(_ uiView: LocalCameraPreviewView, context: Context) {}
}

final class LocalCameraCapture: NSObject, ObservableObject {
    @Published private(set) var status: LocalCameraStatus = .stopped
    @Published private(set) var position: AVCaptureDevice.Position = .back
    @Published private(set) var errorMessage: String?
    @Published private(set) var width = 0
    @Published private(set) var height = 0
    @Published private(set) var availablePositions: [AVCaptureDevice.Position] = []
    @Published private(set) var availableCameras: [LocalCameraOption] = []
    @Published private(set) var activeCameraID: String?
    @Published private(set) var isoRange: ClosedRange<Float> = 100...100
    @Published private(set) var supportedShutterDenominators: [Int] = []
    @Published private(set) var supportsManualFocus = false
    @Published private(set) var supportsManualWhiteBalance = false
    @Published private(set) var manualFocusEnabled = false
    @Published private(set) var focusPosition: Float = 0.5
    @Published private(set) var exposureCompensationRange: ClosedRange<Float> = 0...0
    @Published var zoomFactor: CGFloat = 1
    @Published private(set) var minZoomFactor: CGFloat = 1
    @Published private(set) var maxZoomFactor: CGFloat = 1
    @Published private(set) var focusAndExposureLocked = false
    @Published private(set) var whiteBalanceLocked = false
    @Published var exposureCompensation: Float = 0
    @Published private(set) var manualExposureEnabled = false
    @Published var iso: Float = 100
    @Published var shutterDenominator: Float = 60
    @Published var whiteBalanceKelvin: Int = 5600

    let previewView = LocalCameraPreviewView()
    let standbyPreviewView = LocalCameraPreviewView()
    var onFrame: ((CMSampleBuffer) -> Void)?

    var shutterDenominatorRange: ClosedRange<Float> {
        guard let first = supportedShutterDenominators.first,
              let last = supportedShutterDenominators.last else { return 30...30 }
        return Float(first)...Float(last)
    }

    private let captureQueue = DispatchQueue(
        label: "com.masterswitcher.local-camera",
        qos: .userInitiated
    )
    private var session: AVCaptureSession?
    private var input: AVCaptureDeviceInput?
    private var output: AVCaptureVideoDataOutput?
    private var activeDevice: AVCaptureDevice?
    private var stopping = false
    private var suspended = false
    private var interruptionObserver: NSObjectProtocol?

    override init() {
        super.init()
        standbyPreviewView.displayLayer.videoGravity = .resizeAspectFill
        standbyPreviewView.backgroundColor = UIColor(
            red: 0.86,
            green: 0.78,
            blue: 0.74,
            alpha: 1
        )
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.wasInterruptedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.suspended = true
            self?.status = .interrupted
        }
        NotificationCenter.default.addObserver(
            forName: AVCaptureSession.interruptionEndedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let session = notification.object as? AVCaptureSession,
                  session === self.session else { return }
            self.suspended = false
            self.captureQueue.async {
                guard !self.stopping else { return }
                self.startSessionIfNeeded()
            }
        }
    }

    deinit {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        NotificationCenter.default.removeObserver(self)
        stop()
    }

    func start() {
        guard status != .running,
              status != .starting,
              status != .requestingPermission else { return }
        stopping = false
        errorMessage = nil
        status = .requestingPermission
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            captureQueue.async { [weak self] in self?.configure() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                DispatchQueue.main.async {
                    guard granted else {
                        self.status = .failed
                        self.errorMessage = "Camera permission was denied."
                        return
                    }
                }
                if granted {
                    self.captureQueue.async { [weak self] in
                        guard let self, !self.stopping else { return }
                        self.configure()
                    }
                }
            }
        case .denied, .restricted:
            status = .failed
            errorMessage = "Camera permission is required for local camera capture."
        @unknown default:
            status = .failed
            errorMessage = "Camera permission is unavailable."
        }
    }

    func stop() {
        stopping = true
        captureQueue.async { [weak self] in
            guard let self else { return }
            self.session?.stopRunning()
            self.session = nil
            self.input = nil
            self.output = nil
            self.activeDevice = nil
            DispatchQueue.main.async {
                self.previewView.reset()
                self.standbyPreviewView.reset()
                self.status = .stopped
                self.errorMessage = nil
            }
        }
    }

    func switchCamera() {
        let next: AVCaptureDevice.Position = position == .back ? .front : .back
        captureQueue.async { [weak self] in
            guard let self else { return }
            self.configure(position: next)
        }
    }

    func selectCamera(deviceID: String) {
        captureQueue.async { [weak self] in
            guard let self else { return }
            self.configure(deviceIdentifier: deviceID)
        }
    }

    func setZoom(_ factor: CGFloat) {
        guard factor.isFinite else {
            errorMessage = "Zoom must be a finite value."
            return
        }
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                let value = min(max(factor, device.minAvailableVideoZoomFactor),
                                device.maxAvailableVideoZoomFactor)
                device.videoZoomFactor = value
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.zoomFactor = value
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to change zoom."
                }
            }
        }
    }

    func setFocusAndExposure(at point: CGPoint) {
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                let point = CGPoint(x: min(max(point.x, 0), 1),
                                    y: min(max(point.y, 0), 1))
                device.focusMode = .autoFocus
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = point
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = point
                    if !self.manualExposureEnabled,
                       device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.manualFocusEnabled = false
                    self.focusAndExposureLocked = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to set focus and exposure."
                }
            }
        }
    }

    func setManualFocus(position: Float) {
        guard position.isFinite else {
            errorMessage = "Focus position must be a finite value."
            return
        }
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice,
                  device.isFocusModeSupported(.locked) else { return }
            let value = min(max(position, 0), 1)
            do {
                try device.lockForConfiguration()
                device.setFocusModeLocked(lensPosition: value, completionHandler: nil)
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.focusPosition = value
                    self.manualFocusEnabled = true
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to set manual focus."
                }
            }
        }
    }

    func setAutomaticFocus() {
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.manualFocusEnabled = false
                    self.focusAndExposureLocked = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to restore automatic focus."
                }
            }
        }
    }

    func toggleFocusAndExposureLock() {
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                let canLockFocus = device.isFocusModeSupported(.locked)
                let canLockExposure = device.isExposureModeSupported(.locked)
                guard canLockFocus || canLockExposure else {
                    device.unlockForConfiguration()
                    DispatchQueue.main.async {
                        self.errorMessage = "Focus and exposure locking are unavailable on this camera."
                    }
                    return
                }
                let lock = !self.focusAndExposureLocked
                if lock {
                    if canLockFocus { device.focusMode = .locked }
                    if canLockExposure { device.exposureMode = .locked }
                } else {
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.focusAndExposureLocked = lock
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to lock focus and exposure."
                }
            }
        }
    }

    func setExposureCompensation(_ value: Float) {
        guard value.isFinite else {
            errorMessage = "Exposure compensation must be a finite value."
            return
        }
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                if !self.manualExposureEnabled
                    && device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                let range = device.minExposureTargetBias...device.maxExposureTargetBias
                let clamped = min(max(value, range.lowerBound), range.upperBound)
                device.setExposureTargetBias(clamped)
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.exposureCompensation = clamped
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to set exposure compensation."
                }
            }
        }
    }

    func setISOAndShutter(iso: Float, denominator: Float) {
        guard iso.isFinite, denominator.isFinite, denominator > 0 else {
            errorMessage = "ISO and shutter values must be valid numbers."
            return
        }
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice,
                  device.isExposureModeSupported(.custom),
                  !self.supportedShutterDenominators.isEmpty else {
                DispatchQueue.main.async {
                    self?.errorMessage = "Manual exposure is unavailable on this camera."
                }
                return
            }
            do {
                try device.lockForConfiguration()
                let range = device.activeFormat.minISO...device.activeFormat.maxISO
                let clampedISO = min(max(iso, Float(range.lowerBound)),
                                     Float(range.upperBound))
                let requested = Int(denominator.rounded())
                let shutter = self.supportedShutterDenominators.min {
                    abs($0 - requested) < abs($1 - requested)
                } ?? requested
                let duration = CMTime(value: 1_000_000_000 / Int64(shutter),
                                      timescale: 1_000_000_000)
                device.exposureMode = .custom
                device.setExposureModeCustom(duration: duration, iso: clampedISO)
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.iso = clampedISO
                    self.shutterDenominator = Float(shutter)
                    self.manualExposureEnabled = true
                    self.errorMessage = nil
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Manual exposure is unavailable: \(error.localizedDescription)"
                }
            }
        }
    }

    func setAutomaticExposure() {
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            guard device.isExposureModeSupported(.continuousAutoExposure) else {
                DispatchQueue.main.async {
                    self.errorMessage = "Automatic exposure is unavailable on this camera."
                }
                return
            }
            do {
                try device.lockForConfiguration()
                device.exposureMode = .continuousAutoExposure
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.manualExposureEnabled = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to restore automatic exposure."
                }
            }
        }
    }

    func setWhiteBalanceKelvin(_ kelvin: Int) {
        guard kelvin >= 2800, kelvin <= 10000 else {
            errorMessage = "White balance must be between 2800 K and 10000 K."
            return
        }
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                guard device.isWhiteBalanceModeSupported(.locked) else {
                    device.unlockForConfiguration()
                    DispatchQueue.main.async {
                        self.errorMessage = "Manual white balance is unavailable on this camera."
                    }
                    return
                }
                if device.isWhiteBalanceModeSupported(.locked) {
                    let temperature = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                    temperature: Float(kelvin),
                    tint: 0
                    )
                    let gains = device.deviceWhiteBalanceGains(for: temperature)
                    let maxGain = device.maxWhiteBalanceGain
                    let clamped = AVCaptureDevice.WhiteBalanceGains(
                        redGain: min(max(gains.redGain, 1), maxGain),
                        greenGain: min(max(gains.greenGain, 1), maxGain),
                        blueGain: min(max(gains.blueGain, 1), maxGain)
                    )
                    device.setWhiteBalanceModeLocked(with: clamped)
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.whiteBalanceLocked = true
                    self.whiteBalanceKelvin = kelvin
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to set white balance."
                }
            }
        }
    }

    func toggleWhiteBalanceLock() {
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                guard device.isWhiteBalanceModeSupported(.locked) else {
                    device.unlockForConfiguration()
                    DispatchQueue.main.async {
                        self.errorMessage = "White-balance locking is unavailable on this camera."
                    }
                    return
                }
                if self.whiteBalanceLocked {
                    if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                        device.whiteBalanceMode = .continuousAutoWhiteBalance
                    }
                } else if device.isWhiteBalanceModeSupported(.locked) {
                    device.whiteBalanceMode = .locked
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.whiteBalanceLocked = !self.whiteBalanceLocked
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to change white balance."
                }
            }
        }
    }

    func setAutomaticWhiteBalance() {
        captureQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            guard device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) else {
                DispatchQueue.main.async {
                    self.errorMessage = "Automatic white balance is unavailable on this camera."
                }
                return
            }
            do {
                try device.lockForConfiguration()
                device.whiteBalanceMode = .continuousAutoWhiteBalance
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.whiteBalanceLocked = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to restore automatic white balance."
                }
            }
        }
    }

    private func configure(
        position: AVCaptureDevice.Position? = nil,
        deviceIdentifier: String? = nil
    ) {
        guard !stopping else { return }
        DispatchQueue.main.async {
            self.status = .starting
            self.errorMessage = nil
        }

        let targetPosition = position ?? .back
        let devices = discoveryDevices()
        DispatchQueue.main.async {
            self.availablePositions = Array(Set(devices.map(\.position)))
            self.availableCameras = devices.map {
                LocalCameraOption(id: $0.uniqueID, name: $0.localizedName, position: $0.position)
            }
        }
        let selectedDevice: AVCaptureDevice?
        if let deviceIdentifier {
            selectedDevice = devices.first(where: { $0.uniqueID == deviceIdentifier })
        } else {
            selectedDevice = devices.first(where: { $0.position == targetPosition })
                ?? devices.first(where: { $0.position == .back })
                ?? devices.first
        }
        guard let device = selectedDevice else {
            session?.stopRunning()
            session = nil
            input = nil
            output = nil
            activeDevice = nil
            DispatchQueue.main.async {
                self.activeCameraID = nil
                self.status = .failed
                self.errorMessage = deviceIdentifier == nil
                    ? "No available local camera was found."
                    : "The selected camera is no longer available."
            }
            return
        }

        do {
            if let currentInput = input {
                session?.removeInput(currentInput)
            }
            let newInput = try AVCaptureDeviceInput(device: device)
            let newSession = AVCaptureSession()
            newSession.beginConfiguration()
            newSession.sessionPreset = .inputPriority
            guard newSession.canAddInput(newInput) else {
                throw NSError(domain: "LocalCameraCapture", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "The camera input could not be added."])
            }
            newSession.addInput(newInput)

            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String:
                    kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            ]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: captureQueue)
            guard newSession.canAddOutput(output) else {
                throw NSError(domain: "LocalCameraCapture", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "The camera output could not be added."])
            }
            newSession.addOutput(output)

            try configureDeviceAndFormat(device)
            newSession.commitConfiguration()

            session?.stopRunning()
            session = newSession
            input = newInput
            self.output = output
            activeDevice = device
            newSession.startRunning()
            guard newSession.isRunning else {
                throw NSError(domain: "LocalCameraCapture", code: 3,
                              userInfo: [NSLocalizedDescriptionKey: "The capture session did not start."])
            }

            DispatchQueue.main.async {
                self.position = device.position
                self.activeCameraID = device.uniqueID
                self.minZoomFactor = device.minAvailableVideoZoomFactor
                self.maxZoomFactor = device.maxAvailableVideoZoomFactor
                self.zoomFactor = 1
                self.status = .running
                self.errorMessage = nil
            }
        } catch {
            DispatchQueue.main.async {
                self.status = .failed
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func configureDeviceAndFormat(_ device: AVCaptureDevice) throws {
        var selectedFormat: AVCaptureDevice.Format?
        for format in device.formats {
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let supports30 = format.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= 30 && $0.maxFrameRate >= 30
            }
            if dimensions.width == 1920 && dimensions.height == 1080 && supports30 {
                selectedFormat = format
                break
            }
        }
        if selectedFormat == nil {
            selectedFormat = device.formats.first { format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                return dimensions.width == 1280 && dimensions.height == 720
            }
        }

        try device.lockForConfiguration()
        if let format = selectedFormat {
            device.activeFormat = format
        }
        let frameDuration = CMTime(value: 1, timescale: 30)
        if formatSupportsFrameRate(selectedFormat, frameRate: 30) {
            device.activeVideoMinFrameDuration = frameDuration
            device.activeVideoMaxFrameDuration = frameDuration
        }
        if device.isLowLightBoostSupported {
            device.automaticallyEnablesLowLightBoostWhenAvailable = true
        }
        if device.isSmoothAutoFocusSupported {
            device.isSmoothAutoFocusEnabled = true
        }
        device.unlockForConfiguration()

        let activeFormat = device.activeFormat
        let minExposure = activeFormat.minExposureDuration.seconds
        let maxExposure = activeFormat.maxExposureDuration.seconds
        let shutterPresets = [30, 50, 60, 100, 120, 250, 500]
        let maximumSupportedFrameRate = selectedFormat?
            .videoSupportedFrameRateRanges
            .map(\.maxFrameRate)
            .max() ?? 30
        let frameRateLimit = min(30, maximumSupportedFrameRate)
        let shutters = device.isExposureModeSupported(.custom)
            ? shutterPresets.filter { denominator in
            let duration = 1.0 / Double(denominator)
            return duration >= minExposure
                && duration <= maxExposure
                && duration <= 1.0 / frameRateLimit
            }
            : []
        let isoRange = Float(activeFormat.minISO)...Float(activeFormat.maxISO)
        let exposureRange = device.minExposureTargetBias...device.maxExposureTargetBias
        let focusPosition = device.isFocusModeSupported(.locked)
            ? device.lensPosition : 0.5
        let dimensions = selectedFormat.map {
            CMVideoFormatDescriptionGetDimensions($0.formatDescription)
        }
        DispatchQueue.main.async {
            self.width = Int(dimensions?.width ?? 0)
            self.height = Int(dimensions?.height ?? 0)
            self.isoRange = isoRange
            self.supportedShutterDenominators = shutters
            self.exposureCompensationRange = exposureRange
            self.manualExposureEnabled = false
            self.supportsManualFocus = device.isFocusModeSupported(.locked)
            self.supportsManualWhiteBalance = device.isWhiteBalanceModeSupported(.locked)
            self.focusPosition = focusPosition
            self.manualFocusEnabled = false
        }
    }

    private func formatSupportsFrameRate(_ format: AVCaptureDevice.Format?, frameRate: Double) -> Bool {
        guard let format else { return false }
        return format.videoSupportedFrameRateRanges.contains {
            $0.minFrameRate <= frameRate && $0.maxFrameRate >= frameRate
        }
    }

    private func discoveryDevices() -> [AVCaptureDevice] {
        let types: [AVCaptureDevice.DeviceType] = [
            .builtInWideAngleCamera,
            .builtInTelephotoCamera,
            .builtInUltraWideCamera,
            .builtInDualCamera,
            .builtInDualWideCamera,
            .builtInTripleCamera
        ]
        return AVCaptureDevice.DiscoverySession(
            deviceTypes: types,
            mediaType: .video,
            position: .unspecified
        ).devices
    }

    private func startSessionIfNeeded() {
        guard !stopping, !suspended, let session else { return }
        if !session.isRunning {
            session.startRunning()
        }
        if session.isRunning {
            DispatchQueue.main.async {
                self.status = .running
                self.errorMessage = nil
            }
        }
    }
}

struct LocalCameraOption: Identifiable, Equatable {
    let id: String
    let name: String
    let position: AVCaptureDevice.Position
}

extension LocalCameraCapture: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard CMSampleBufferDataIsReady(sampleBuffer),
              CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.previewView.enqueue(sampleBuffer)
            self.standbyPreviewView.enqueue(sampleBuffer)
        }
        onFrame?(sampleBuffer)
    }

}
