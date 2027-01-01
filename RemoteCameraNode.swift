import AVFoundation
import CoreImage
import CoreMedia
import CoreVideo
import CryptoKit
import Foundation
import VideoToolbox
import Darwin

enum RemoteCameraNodeError: LocalizedError {
    case cameraPermissionDenied
    case cameraUnavailable
    case unsupportedVideoFormat
    case cameraConfiguration(String)
    case captureSession(String)
    case encoderCreation(OSStatus)
    case encoderConfiguration(OSStatus)
    case encoderNotHardwareAccelerated
    case effectsProcessing
    case encoding(OSStatus)
    case malformedEncodedSample
    case malformedNALUnit
    case serviceResolution(String)
    case serviceAddressUnavailable
    case invalidPairingCode

    var errorDescription: String? {
        switch self {
        case .cameraPermissionDenied:
            return "Camera access was denied. Allow camera access in Settings to stream video."
        case .cameraUnavailable:
            return "No rear-facing camera is available."
        case .unsupportedVideoFormat:
            return "The rear camera does not support 1920x1080 capture at 30 fps."
        case .cameraConfiguration(let message):
            return "Camera configuration failed: \(message)"
        case .captureSession(let message):
            return "Capture session failed: \(message)"
        case .encoderCreation(let status):
            return "Unable to create the H.264 encoder (OSStatus \(status))."
        case .encoderConfiguration(let status):
            return "Unable to configure the H.264 encoder (OSStatus \(status))."
        case .encoderNotHardwareAccelerated:
            return "VideoToolbox did not create a hardware-accelerated H.264 encoder."
        case .effectsProcessing:
            return "The camera effects pipeline could not allocate an output frame."
        case .encoding(let status):
            return "H.264 encoding failed (OSStatus \(status))."
        case .malformedEncodedSample:
            return "VideoToolbox returned an invalid encoded sample."
        case .malformedNALUnit:
            return "VideoToolbox returned a malformed H.264 NAL unit."
        case .serviceResolution(let message):
            return "Bonjour service resolution failed: \(message)"
        case .serviceAddressUnavailable:
            return "The discovered Bonjour service did not provide a usable IP address."
        case .invalidPairingCode:
            return "Enter the six-digit pairing code shown on the Master Hub."
        }
    }
}

struct EncodedAccessUnit {
    let nalUnits: [Data]
    let isKeyFrame: Bool

    var annexBData: Data {
        var result = Data()
        for nal in nalUnits {
            result.append(contentsOf: [0, 0, 0, 1])
            result.append(nal)
        }
        return result
    }
}

struct RemoteCameraNodeControls: Equatable {
    var zoom: Float = 1
    var exposureCompensation: Float = 0
    var manualExposureEnabled = false
    var iso: Float = 100
    var shutterDenominator = 60
    var manualFocusEnabled = false
    var focusLocked = false
    var focusPosition: Float = 0.5
    var exposureLocked = false
    var whiteBalancePreset: RemoteCameraWhiteBalancePreset = .auto
    var whiteBalanceKelvin = 5600
}

enum RemoteCameraWhiteBalancePreset: String, CaseIterable, Identifiable {
    case auto
    case daylight
    case cloudy
    case shade
    case tungsten
    case fluorescent
    case manualKelvin

    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: return "Auto"
        case .daylight: return "Daylight"
        case .cloudy: return "Cloudy"
        case .shade: return "Shade"
        case .tungsten: return "Tungsten"
        case .fluorescent: return "Fluorescent"
        case .manualKelvin: return "Manual Kelvin"
        }
    }

    var temperature: Int? {
        switch self {
        case .auto: return nil
        case .daylight: return 5600
        case .cloudy: return 6500
        case .shade: return 7500
        case .tungsten: return 3200
        case .fluorescent: return 4000
        case .manualKelvin: return nil
        }
    }
}

struct RemoteCameraNodeCapabilities: Equatable {
    let deviceID: String
    let deviceName: String
    let isoRange: ClosedRange<Float>
    let shutterDenominators: [Int]
    let exposureCompensationRange: ClosedRange<Float>
    let zoomRange: ClosedRange<Float>
    let manualFocusAvailable: Bool
    let manualWhiteBalanceAvailable: Bool
    let focusLockAvailable: Bool
    let exposureLockAvailable: Bool
}

protocol RemoteCameraNodeDelegate: AnyObject {
    func remoteCameraNode(_ node: RemoteCameraNode, didChangeState state: RemoteCameraNode.State)
    func remoteCameraNode(_ node: RemoteCameraNode, didFail error: Error)
    func remoteCameraNode(_ node: RemoteCameraNode, didProduce accessUnit: EncodedAccessUnit)
    func remoteCameraNode(
        _ node: RemoteCameraNode,
        didUpdateCameraCapabilities capabilities: RemoteCameraNodeCapabilities
    )
}

private final class CompressionCallbackContext {
    weak var node: RemoteCameraNode?

    init(node: RemoteCameraNode) {
        self.node = node
    }
}

extension RemoteCameraNodeDelegate {
    func remoteCameraNode(_ node: RemoteCameraNode, didChangeState state: RemoteCameraNode.State) {}
    func remoteCameraNode(_ node: RemoteCameraNode, didFail error: Error) {}
    func remoteCameraNode(_ node: RemoteCameraNode, didProduce accessUnit: EncodedAccessUnit) {}
    func remoteCameraNode(
        _ node: RemoteCameraNode,
        didUpdateCameraCapabilities capabilities: RemoteCameraNodeCapabilities
    ) {}
}

final class RemoteCameraNode: NSObject {
    enum State: Equatable {
        case stopped
        case requestingPermission
        case searching
        case connecting
        case streaming
    }

    static let serviceType = "_multicam-srt._tcp."

    weak var delegate: RemoteCameraNodeDelegate?
    var onPreviewSessionChanged: ((AVCaptureSession?) -> Void)?

    private let captureQueue = DispatchQueue(label: "com.multicam.remote-camera.capture")
    private let captureQueueKey = DispatchSpecificKey<Void>()
    private let deliveryQueue = DispatchQueue.main
    private let transport = SRTTransport()
    private let effects = RemoteCameraEffects(width: 1920, height: 1080)
    private let stateLock = NSLock()
    private var storedState: State = .stopped
    private var captureSession: AVCaptureSession?
    private var captureDevice: AVCaptureDevice?
    private var videoOutput: AVCaptureVideoDataOutput?
    private var compressionSession: VTCompressionSession?
    private var compressionCallbackContext: UnsafeMutableRawPointer?
    private var browser: NetServiceBrowser?
    private var services: [ObjectIdentifier: NetService] = [:]
    private var isStopping = false
    private var pairingCode = ""
    private var srtPassphrase = ""
    private let audioEngine = AVAudioEngine()
    private let audioQueue = DispatchQueue(label: "com.multicam.remote-camera.audio")
    private var accumulatedPcm = [Int16]()
    private var audioPresentationTimeUs: UInt64 = 0
    private let stableRemoteDeviceID: String
    private var cameraControls = RemoteCameraNodeControls()

    var state: State {
        stateLock.lock()
        defer { stateLock.unlock() }
        return storedState
    }

    override init() {
        if let stored = UserDefaults.standard.string(forKey: "com.masterswitcher.remote-device-id"),
           !stored.isEmpty,
           stored.utf8.count <= 64 {
            stableRemoteDeviceID = stored
        } else {
            let generated = UUID().uuidString
            UserDefaults.standard.set(generated, forKey: "com.masterswitcher.remote-device-id")
            stableRemoteDeviceID = generated
        }
        super.init()
        captureQueue.setSpecific(key: captureQueueKey, value: ())
        transport.onError = { [weak self] error in
            guard let self else { return }
            self.report(error)
            if let transportError = error as? SRTTransportError {
                switch transportError {
                case .send, .notConnected:
                    if self.state != .stopped {
                        self.setState(.searching)
                    }
                case .invalidAddress, .connection, .backpressure:
                    break
                }
            }
        }
    }

    deinit {
        let browser = self.browser
        let cleanup = {
            self.videoOutput?.setSampleBufferDelegate(nil, queue: nil)
            self.captureSession?.stopRunning()
            self.captureSession = nil
            self.onPreviewSessionChanged?(nil)
            self.captureDevice = nil
            self.videoOutput = nil
            self.invalidateEncoder()
            self.transport.disconnect()
            self.stopMicrophone()
        }
        if DispatchQueue.getSpecific(key: captureQueueKey) != nil {
            cleanup()
        } else {
            captureQueue.sync(execute: cleanup)
        }
        if let browser {
            DispatchQueue.main.async {
                browser.stop()
                browser.delegate = nil
            }
        }
    }

    func start(pairingCode: String) {
        guard PairingCodeManager.isValid(pairingCode) else {
            report(RemoteCameraNodeError.invalidPairingCode)
            return
        }
        captureQueue.async { [weak self] in
            guard let self, self.state == .stopped else { return }
            self.isStopping = false
            self.pairingCode = pairingCode
            do {
                self.srtPassphrase = try PairingCodeManager.passphrase(for: pairingCode)
            } catch {
                self.report(RemoteCameraNodeError.invalidPairingCode)
                self.setState(.stopped)
                return
            }
            self.setState(.requestingPermission)
            self.requestCameraPermission()
        }
    }

    func updateEffects(_ settings: RemoteCameraEffectsSettings) {
        effects.update(settings)
    }

    func updateCameraControls(_ controls: RemoteCameraNodeControls) {
        guard controls.zoom.isFinite,
              controls.exposureCompensation.isFinite,
              controls.iso.isFinite,
              controls.focusPosition.isFinite,
              controls.shutterDenominator > 0 else {
            report(RemoteCameraNodeError.cameraConfiguration(
                "Camera controls must contain finite values and a positive shutter speed."
            ))
            return
        }
        captureQueue.async { [weak self] in
            guard let self else { return }
            self.cameraControls = controls
            self.applyCameraControls()
        }
    }

    func focusOnce(at point: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        guard point.x.isFinite, point.y.isFinite else {
            report(RemoteCameraNodeError.cameraConfiguration(
                "The focus point must contain finite coordinates."
            ))
            return
        }
        captureQueue.async { [weak self] in
            guard let self, let device = self.captureDevice else { return }
            do {
                try device.lockForConfiguration()
                let point = CGPoint(x: min(max(point.x, 0), 1),
                                    y: min(max(point.y, 0), 1))
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = point
                }
                if device.isFocusModeSupported(.autoFocus) {
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = point
                    if !self.cameraControls.manualExposureEnabled,
                       !self.cameraControls.exposureLocked,
                       device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
                device.unlockForConfiguration()
            } catch {
                self.report(RemoteCameraNodeError.cameraConfiguration(
                    "Unable to focus the camera: \(error.localizedDescription)"
                ))
            }
        }
    }

    func stop() {
        captureQueue.async { [weak self] in
            guard let self else { return }
            self.isStopping = true
            DispatchQueue.main.async {
                self.browser?.stop()
                self.browser?.delegate = nil
                self.browser = nil
                self.services.removeAll()
            }
            self.captureSession?.stopRunning()
            self.captureSession = nil
            self.onPreviewSessionChanged?(nil)
            self.captureDevice = nil
            self.videoOutput = nil
            self.invalidateEncoder()
            self.transport.disconnect()
            self.stopMicrophone()
            self.setState(.stopped)
        }
    }

    private func requestCameraPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            if configureCaptureAndEncoder() { beginBonjourSearch() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                self.captureQueue.async {
                    guard !self.isStopping else { return }
                    guard granted else {
                        self.setState(.stopped)
                        self.report(RemoteCameraNodeError.cameraPermissionDenied)
                        return
                    }
                    if self.configureCaptureAndEncoder() { self.beginBonjourSearch() }
                }
            }
        case .denied, .restricted:
            setState(.stopped)
            report(RemoteCameraNodeError.cameraPermissionDenied)
        @unknown default:
            setState(.stopped)
            report(RemoteCameraNodeError.cameraPermissionDenied)
        }
    }

    @discardableResult
    private func configureCaptureAndEncoder() -> Bool {
        guard !isStopping else { return false }

        do {
            let deviceTypes: [AVCaptureDevice.DeviceType] = [
                .builtInWideAngleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera
            ]
            let discovery = AVCaptureDevice.DiscoverySession(
                deviceTypes: deviceTypes,
                mediaType: .video,
                position: .back
            )
            guard let device = discovery.devices.first(where: { $0.position == .back }) else {
                throw RemoteCameraNodeError.cameraUnavailable
            }

            guard let format = device.formats.first(where: { format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                let supports1080p = dimensions.width == 1920 && dimensions.height == 1080
                let supports30FPS = format.videoSupportedFrameRateRanges.contains {
                    $0.minFrameRate <= 30 && $0.maxFrameRate >= 30
                }
                return supports1080p && supports30FPS
            }) else {
                throw RemoteCameraNodeError.unsupportedVideoFormat
            }

            try device.lockForConfiguration()
            device.activeFormat = format
            let frameDuration = CMTime(value: 1, timescale: 30)
            device.activeVideoMinFrameDuration = frameDuration
            device.activeVideoMaxFrameDuration = frameDuration
            if device.isLowLightBoostSupported {
                device.automaticallyEnablesLowLightBoostWhenAvailable = true
            }
            device.unlockForConfiguration()
            captureDevice = device
            let capabilities = cameraCapabilities(for: device)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.delegate?.remoteCameraNode(
                    self,
                    didUpdateCameraCapabilities: capabilities
                )
            }
            applyCameraControls()

            let session = AVCaptureSession()
            session.beginConfiguration()
            session.sessionPreset = .inputPriority

            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                throw RemoteCameraNodeError.cameraConfiguration("The camera input could not be added.")
            }
            session.addInput(input)

            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            ]
            output.alwaysDiscardsLateVideoFrames = true
            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                throw RemoteCameraNodeError.cameraConfiguration("The video output could not be added.")
            }
            session.addOutput(output)
            output.setSampleBufferDelegate(self, queue: captureQueue)
            session.commitConfiguration()

            try createEncoder()
            captureSession = session
            videoOutput = output
            session.startRunning()
            guard session.isRunning else {
                throw RemoteCameraNodeError.captureSession("The capture session did not start.")
            }
            onPreviewSessionChanged?(session)
            self.startMicrophone()
            return true
        } catch let error as RemoteCameraNodeError {
            captureSession?.stopRunning()
            captureSession = nil
            captureDevice = nil
            videoOutput = nil
            invalidateEncoder()
            report(error)
            setState(.stopped)
            return false
        } catch {
            captureSession?.stopRunning()
            captureSession = nil
            captureDevice = nil
            videoOutput = nil
            invalidateEncoder()
            report(RemoteCameraNodeError.cameraConfiguration(error.localizedDescription))
            setState(.stopped)
            return false
        }
    }

    private func cameraCapabilities(for device: AVCaptureDevice) -> RemoteCameraNodeCapabilities {
        let format = device.activeFormat
        let minimumExposure = format.minExposureDuration.seconds
        let maximumExposure = min(
            format.maxExposureDuration.seconds,
            1.0 / 30.0
        )
        let shutters = device.isExposureModeSupported(.custom)
            ? [30, 50, 60, 100, 120, 250, 500].filter { denominator in
                let duration = 1.0 / Double(denominator)
                return duration >= minimumExposure && duration <= maximumExposure
            }
            : []
        return RemoteCameraNodeCapabilities(
            deviceID: device.uniqueID,
            deviceName: device.localizedName,
            isoRange: Float(format.minISO)...Float(format.maxISO),
            shutterDenominators: shutters,
            exposureCompensationRange: device.minExposureTargetBias...device.maxExposureTargetBias,
            zoomRange: Float(device.minAvailableVideoZoomFactor)...Float(device.maxAvailableVideoZoomFactor),
            manualFocusAvailable: device.isFocusModeSupported(.locked),
            manualWhiteBalanceAvailable: device.isWhiteBalanceModeSupported(.locked),
            focusLockAvailable: device.isFocusModeSupported(.locked),
            exposureLockAvailable: device.isExposureModeSupported(.locked)
        )
    }

    private func applyCameraControls() {
        guard let device = captureDevice else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            let zoom = min(
                max(CGFloat(cameraControls.zoom), device.minAvailableVideoZoomFactor),
                device.maxAvailableVideoZoomFactor
            )
            device.videoZoomFactor = zoom

            if cameraControls.manualExposureEnabled,
               device.isExposureModeSupported(.custom) {
                let capabilities = cameraCapabilities(for: device)
                guard !capabilities.shutterDenominators.isEmpty else {
                    throw RemoteCameraNodeError.cameraConfiguration(
                        "Manual shutter speeds are unavailable for this camera format."
                    )
                }
                let iso = min(
                    max(cameraControls.iso, capabilities.isoRange.lowerBound),
                    capabilities.isoRange.upperBound
                )
                let shutter = capabilities.shutterDenominators.min {
                    abs($0 - cameraControls.shutterDenominator)
                        < abs($1 - cameraControls.shutterDenominator)
                } ?? cameraControls.shutterDenominator
                cameraControls.iso = iso
                cameraControls.shutterDenominator = shutter
                device.exposureMode = .custom
                device.setExposureModeCustom(
                    duration: CMTime(value: 1_000_000_000 / Int64(shutter),
                                     timescale: 1_000_000_000),
                    iso: iso
                )
            } else {
                let range = device.minExposureTargetBias...device.maxExposureTargetBias
                device.setExposureTargetBias(
                    min(max(cameraControls.exposureCompensation, range.lowerBound),
                        range.upperBound)
                )
                if cameraControls.exposureLocked,
                   device.isExposureModeSupported(.locked) {
                    device.exposureMode = .locked
                } else if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
            }

            if cameraControls.manualFocusEnabled,
               device.isFocusModeSupported(.locked) {
                let position = min(max(cameraControls.focusPosition, 0), 1)
                device.setFocusModeLocked(lensPosition: position, completionHandler: nil)
                cameraControls.focusPosition = position
            } else if cameraControls.focusLocked,
                      device.isFocusModeSupported(.locked) {
                device.focusMode = .locked
            } else if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }

            let whiteBalanceKelvin = cameraControls.whiteBalancePreset.temperature
                ?? cameraControls.whiteBalanceKelvin
            if cameraControls.whiteBalancePreset != .auto,
               device.isWhiteBalanceModeSupported(.locked) {
                let kelvin = min(max(whiteBalanceKelvin, 2000), 10000)
                let temperature = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                    temperature: Float(kelvin),
                    tint: 0
                )
                let gains = device.deviceWhiteBalanceGains(for: temperature)
                let maximumGain = device.maxWhiteBalanceGain
                device.setWhiteBalanceModeLocked(
                    with: AVCaptureDevice.WhiteBalanceGains(
                        redGain: min(max(gains.redGain, 1), maximumGain),
                        greenGain: min(max(gains.greenGain, 1), maximumGain),
                        blueGain: min(max(gains.blueGain, 1), maximumGain)
                    ),
                    completionHandler: nil
                )
                cameraControls.whiteBalanceKelvin = kelvin
            } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
        } catch {
            report(RemoteCameraNodeError.cameraConfiguration(error.localizedDescription))
        }
    }

    private func createEncoder() throws {
        var session: VTCompressionSession?
        let callbackContext = Unmanaged.passRetained(CompressionCallbackContext(node: self))
        let callbackPointer = callbackContext.toOpaque()
        var callbackContextTransferred = false
        defer {
            if !callbackContextTransferred {
                callbackContext.release()
            }
        }
        var attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferWidthKey: 1920,
            kCVPixelBufferHeightKey: 1080
        ]
        if #available(iOS 17.4, *) {
            attributes[kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder] = true
        }
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: 1920,
            height: 1080,
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: attributes as CFDictionary,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: RemoteCameraNode.compressionOutputCallback,
            refcon: callbackPointer,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else {
            throw RemoteCameraNodeError.encoderCreation(status)
        }

        let properties: [(CFString, CFTypeRef)] = [
            (kVTCompressionPropertyKey_RealTime, kCFBooleanTrue),
            (kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse),
            (kVTCompressionPropertyKey_AverageBitRate, NSNumber(value: 4_000_000)),
            (kVTCompressionPropertyKey_ExpectedFrameRate, NSNumber(value: 30)),
            (kVTCompressionPropertyKey_MaxKeyFrameInterval, NSNumber(value: 30)),
            (kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_H264_Main_AutoLevel)
        ]
        for (key, value) in properties {
            let propertyStatus = VTSessionSetProperty(session, key: key, value: value)
            guard propertyStatus == noErr else {
                VTCompressionSessionInvalidate(session)
                throw RemoteCameraNodeError.encoderConfiguration(propertyStatus)
            }
        }

        let prepareStatus = VTCompressionSessionPrepareToEncodeFrames(session)
        guard prepareStatus == noErr else {
            VTCompressionSessionInvalidate(session)
            throw RemoteCameraNodeError.encoderConfiguration(prepareStatus)
        }

        if #available(iOS 17.4, *) {
            var usingHardware: CFTypeRef?
            let hardwareStatus = VTSessionCopyProperty(
                session,
                key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder,
                allocator: kCFAllocatorDefault,
                valueOut: &usingHardware
            )
            guard hardwareStatus == noErr,
                  (usingHardware as? NSNumber)?.boolValue == true else {
                VTCompressionSessionInvalidate(session)
                throw RemoteCameraNodeError.encoderNotHardwareAccelerated
            }
        }
        compressionSession = session
        compressionCallbackContext = callbackPointer
        callbackContextTransferred = true
    }

    private func startMicrophone() {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted:
            configureMicrophone()
        case .denied, .undetermined:
            AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
                guard granted else { return }
                self?.captureQueue.async {
                    self?.configureMicrophone()
                }
            }
        @unknown default:
            return
        }
    }

    private func configureMicrophone() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord,
                                    mode: .videoChat,
                                    options: [.defaultToSpeaker, .allowBluetooth])
            try session.setPreferredSampleRate(48_000)
            try session.setPreferredIOBufferDuration(10 / 1_000)
            try session.setActive(true)

            let input = audioEngine.inputNode
            let inputFormat = input.outputFormat(forBus: 0)
            guard let targetFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 48_000,
                channels: 2,
                interleaved: false
            ) else { return }
            guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
                return
            }

            input.installTap(onBus: 0, bufferSize: 480, format: inputFormat) { [weak self] buffer, _ in
                guard let self else { return }
                guard let output = AVAudioPCMBuffer(
                    pcmFormat: targetFormat,
                    frameCapacity: AVAudioFrameCount(960)
                ) else { return }
                var error: NSError?
                var supplied = false
                converter.convert(to: output, error: &error) { _, status in
                    guard !supplied else {
                        status.pointee = .noDataNow
                        return nil
                    }
                    supplied = true
                    status.pointee = .haveData
                    return buffer
                }
                guard error == nil,
                      let left = output.floatChannelData?[0],
                      let right = output.floatChannelData?[1] else { return }
                self.audioQueue.async {
                    let frames = Int(output.frameLength)
                    for index in 0..<frames {
                        let leftSample = Int16(max(-1, min(1, left[index])) * 32767)
                        let rightSample = Int16(max(-1, min(1, right[index])) * 32767)
                        self.accumulatedPcm.append(leftSample)
                        self.accumulatedPcm.append(rightSample)
                    }
                    while self.accumulatedPcm.count >= 1920 {
                        var pcm = Data()
                        pcm.reserveCapacity(3840)
                        for index in 0..<1920 {
                            var littleEndian = self.accumulatedPcm[index].littleEndian
                            withUnsafeBytes(of: &littleEndian) { pcm.append(contentsOf: $0) }
                        }
                        self.accumulatedPcm.removeFirst(1920)
                        self.audioPresentationTimeUs &+= 20_000
                        self.transport.sendAudio(pcm,
                                                 presentationTimeUs: self.audioPresentationTimeUs)
                    }
                }
            }
            try audioEngine.start()
        } catch {
            report(RemoteCameraNodeError.captureSession("Unable to start camera microphone audio."))
        }
    }

    private func stopMicrophone() {
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        accumulatedPcm.removeAll(keepingCapacity: false)
        try? AVAudioSession.sharedInstance().setActive(false,
                                                       options: .notifyOthersOnDeactivation)
    }

    private func beginBonjourSearch() {
        guard !isStopping else { return }
        setState(.searching)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state != .stopped else { return }
            let serviceBrowser = NetServiceBrowser()
            serviceBrowser.delegate = self
            serviceBrowser.includesPeerToPeer = false
            serviceBrowser.schedule(in: .main, forMode: .common)
            self.browser = serviceBrowser
            serviceBrowser.searchForServices(ofType: Self.serviceType, inDomain: "local.")
        }
    }

    private func invalidateEncoder() {
        guard let session = compressionSession else { return }
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(session)
        compressionSession = nil
        if let callbackContext = compressionCallbackContext {
            Unmanaged<CompressionCallbackContext>.fromOpaque(callbackContext).release()
            compressionCallbackContext = nil
        }
    }

    private func encode(_ sampleBuffer: CMSampleBuffer) {
        guard !isStopping,
              let session = compressionSession,
              let capturedBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        guard let imageBuffer = effects.process(capturedBuffer) else {
            report(RemoteCameraNodeError.effectsProcessing)
            return
        }
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let duration = CMSampleBufferGetDuration(sampleBuffer)
        let status = VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: imageBuffer,
            presentationTimeStamp: presentationTime,
            duration: duration.isValid ? duration : CMTime(value: 1, timescale: 30),
            frameProperties: nil,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )
        if status != noErr {
            report(RemoteCameraNodeError.encoding(status))
        }
    }

    private func handleEncodedSample(_ sampleBuffer: CMSampleBuffer) {
        guard CMSampleBufferDataIsReady(sampleBuffer),
              let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            report(RemoteCameraNodeError.malformedEncodedSample)
            return
        }

        let notSync = (CMGetAttachment(
            sampleBuffer,
            key: kCMSampleAttachmentKey_NotSync,
            attachmentModeOut: nil
        ) as? NSNumber)?.boolValue ?? false
        let isKeyFrame = !notSync
        var nals: [Data] = []
        var parameterSetCount = 0
        var nalUnitHeaderLength: Int32 = 0
        let formatStatus = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            formatDescription,
            parameterSetIndex: 0,
            parameterSetPointerOut: nil,
            parameterSetSizeOut: nil,
            parameterSetCountOut: &parameterSetCount,
            nalUnitHeaderLengthOut: &nalUnitHeaderLength
        )
        guard formatStatus == noErr,
              (1...4).contains(nalUnitHeaderLength),
              parameterSetCount >= 2 else {
            report(RemoteCameraNodeError.malformedEncodedSample)
            return
        }

        if isKeyFrame {
            for index in 0..<parameterSetCount {
                var parameterSetPointer: UnsafePointer<UInt8>?
                var parameterSetSize = 0
                let parameterStatus = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                    formatDescription,
                    parameterSetIndex: index,
                    parameterSetPointerOut: &parameterSetPointer,
                    parameterSetSizeOut: &parameterSetSize,
                    parameterSetCountOut: nil,
                    nalUnitHeaderLengthOut: nil
                )
                guard parameterStatus == noErr,
                      let parameterSetPointer,
                      parameterSetSize > 0 else {
                    report(RemoteCameraNodeError.malformedEncodedSample)
                    return
                }
                nals.append(Data(bytes: parameterSetPointer, count: parameterSetSize))
            }
        }

        let totalLength = CMBlockBufferGetDataLength(blockBuffer)
        guard totalLength > 0 else {
            report(RemoteCameraNodeError.malformedEncodedSample)
            return
        }
        var bytes = [UInt8](repeating: 0, count: totalLength)
        let copyStatus = bytes.withUnsafeMutableBytes { buffer in
            CMBlockBufferCopyDataBytes(
                blockBuffer,
                atOffset: 0,
                dataLength: totalLength,
                destination: buffer.baseAddress!
            )
        }
        guard copyStatus == kCMBlockBufferNoErr else {
            report(RemoteCameraNodeError.malformedEncodedSample)
            return
        }

        var offset = 0
        let lengthFieldSize = Int(nalUnitHeaderLength)
        while offset < bytes.count {
            guard bytes.count - offset >= lengthFieldSize else {
                report(RemoteCameraNodeError.malformedNALUnit)
                return
            }
            var nalLength: UInt32 = 0
            for index in 0..<lengthFieldSize {
                nalLength = (nalLength << 8) | UInt32(bytes[offset + index])
            }
            offset += lengthFieldSize
            guard nalLength > 0, nalLength <= UInt32(bytes.count - offset) else {
                report(RemoteCameraNodeError.malformedNALUnit)
                return
            }
            nals.append(Data(bytes[offset..<(offset + Int(nalLength))]))
            offset += Int(nalLength)
        }

        guard !nals.isEmpty else {
            report(RemoteCameraNodeError.malformedEncodedSample)
            return
        }
        let accessUnit = EncodedAccessUnit(nalUnits: nals, isKeyFrame: isKeyFrame)
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let presentationTimeUs = CMTimeConvertScale(
            presentationTime, timescale: 1_000_000, method: .default
        )
        guard presentationTimeUs.isValid, presentationTimeUs.value >= 0 else {
            report(RemoteCameraNodeError.malformedEncodedSample)
            return
        }
        deliveryQueue.async { [weak self] in
            guard let self else { return }
            self.delegate?.remoteCameraNode(self, didProduce: accessUnit)
        }
        transport.sendVideo(
            accessUnit.annexBData,
            width: 1920,
            height: 1080,
            presentationTimeUs: UInt64(presentationTimeUs.value)
        )
    }

    private func resolvedAddress(for service: NetService) -> String? {
        guard let addresses = service.addresses else { return nil }
        for addressData in addresses {
            let host = addressData.withUnsafeBytes { rawBuffer -> String? in
                guard let baseAddress = rawBuffer.baseAddress else { return nil }
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let result = getnameinfo(
                    baseAddress.assumingMemoryBound(to: sockaddr.self),
                    socklen_t(addressData.count),
                    &hostBuffer,
                    socklen_t(hostBuffer.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                return result == 0 ? String(cString: hostBuffer) : nil
            }
            if let host { return host }
        }
        return nil
    }

    private func setState(_ newState: State) {
        stateLock.lock()
        storedState = newState
        stateLock.unlock()
        deliveryQueue.async { [weak self] in
            guard let self else { return }
            self.delegate?.remoteCameraNode(self, didChangeState: newState)
        }
    }

    private func report(_ error: Error) {
        deliveryQueue.async { [weak self] in
            guard let self else { return }
            self.delegate?.remoteCameraNode(self, didFail: error)
        }
    }

    private static let compressionOutputCallback: VTCompressionOutputCallback = {
        outputRefcon, _, status, _, sampleBuffer in
        guard let outputRefcon else { return }
        let context = Unmanaged<CompressionCallbackContext>.fromOpaque(outputRefcon).takeUnretainedValue()
        guard let node = context.node else { return }
        guard status == noErr, let sampleBuffer else {
            if status != noErr {
                node.report(RemoteCameraNodeError.encoding(status))
            }
            return
        }
        node.handleEncodedSample(sampleBuffer)
    }
}

extension RemoteCameraNode: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        encode(sampleBuffer)
    }
}

extension RemoteCameraNode: NetServiceBrowserDelegate {
    func netServiceBrowser(
        _ browser: NetServiceBrowser,
        didFind service: NetService,
        moreComing: Bool
    ) {
        guard state != .stopped,
              service.name == "SMSTUDIO" else { return }
        service.delegate = self
        services[ObjectIdentifier(service)] = service
        service.resolve(withTimeout: 5)
    }

    func netServiceBrowser(
        _ browser: NetServiceBrowser,
        didRemove service: NetService,
        moreComing: Bool
    ) {
        services.removeValue(forKey: ObjectIdentifier(service))
    }

    func netServiceBrowser(
        _ browser: NetServiceBrowser,
        didNotSearch errorDict: [String: NSNumber]
    ) {
        report(RemoteCameraNodeError.serviceResolution(
            errorDict[NetService.errorCode]?.stringValue ?? "The Bonjour search could not start."
        ))
    }
}

extension RemoteCameraNode: NetServiceDelegate {
    func netServiceDidResolveAddress(_ sender: NetService) {
        guard state == .searching else {
            sender.stop()
            return
        }
        guard let host = resolvedAddress(for: sender), sender.port > 0 else {
            report(RemoteCameraNodeError.serviceAddressUnavailable)
            return
        }
        sender.stop()
        services.removeValue(forKey: ObjectIdentifier(sender))
        setState(.connecting)
        transport.connect(
            host: host,
            port: sender.port,
            passphrase: srtPassphrase
        ) { [weak self] error in
            guard let self, self.state != .stopped else { return }
            if error == nil {
                self.transport.sendRemoteDeviceID(self.stableRemoteDeviceID)
                self.setState(.streaming)
            } else {
                self.setState(.searching)
            }
        }
    }

    func netService(
        _ sender: NetService,
        didNotResolve errorDict: [String: NSNumber]
    ) {
        services.removeValue(forKey: ObjectIdentifier(sender))
        report(RemoteCameraNodeError.serviceResolution(
            errorDict[NetService.errorCode]?.stringValue ?? "The service could not be resolved."
        ))
    }
}
