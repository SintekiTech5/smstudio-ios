import Foundation
import Network
import Darwin
import AVFoundation
import CoreMedia
import CoreImage
import CoreVideo
import VideoToolbox

enum DesktopSRTStatus: Equatable {
    case stopped
    case searching
    case connecting
    case connected
    case failed
    case reconnecting

    var title: String {
        switch self {
        case .stopped: return "Desktop output stopped"
        case .searching: return "Searching for desktop"
        case .connecting: return "Connecting to desktop"
        case .connected: return "Desktop connected"
        case .failed: return "Desktop output failed"
        case .reconnecting: return "Reconnecting to desktop"
        }
    }
}

private final class DesktopEncoderCallbackContext {
    weak var output: DesktopSRTOutput?
    init(output: DesktopSRTOutput) { self.output = output }
}

private func desktopEncoderCallback(
    outputCallbackRefCon: UnsafeMutableRawPointer?,
    sourceFrameRefCon: UnsafeMutableRawPointer?,
    status: OSStatus,
    infoFlags: VTEncodeInfoFlags,
    sampleBuffer: CMSampleBuffer?
) {
    guard status == noErr,
          let refCon = outputCallbackRefCon,
          let sampleBuffer,
          let context = Unmanaged<DesktopEncoderCallbackContext>.fromOpaque(refCon)
            .takeUnretainedValue().output else { return }
    context.handleEncodedSample(sampleBuffer)
}

final class DesktopSRTOutput: NSObject, ObservableObject, NetServiceBrowserDelegate,
                              NetServiceDelegate {
    static let serviceName = "SMSTUDIO-DESKTOP"
    static let serviceType = "_smstudio-desktop._tcp."
    static let videoWidth = 1280
    static let videoHeight = 720

    @Published private(set) var status: DesktopSRTStatus = .stopped
    @Published private(set) var errorMessage: String?

    private var browser: NetServiceBrowser?
    private var resolvedService: NetService?
    private let transport = SRTTransport()
    private var pairingCode: String?
    private var passphrase: String?
    private var active = false
    private var resolvedTarget: (host: String, port: Int)?
    private var retryAttempt = 0
    private var retryWorkItem: DispatchWorkItem?
    private var compressionSession: VTCompressionSession?
    private var compressionCallbackContext: UnsafeMutableRawPointer?
    private var encoderInputPool: CVPixelBufferPool?
    private let imageContext = CIContext(options: [.useSoftwareRenderer: false])

    override init() {
        super.init()
        transport.onError = { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.active else { return }
                self.errorMessage = error.localizedDescription
                self.status = .failed
                self.scheduleRetry()
            }
        }
    }

    func start(pairingCode: String) {
        guard !active else { return }
        guard PairingCodeManager.isValid(pairingCode) else {
            status = .failed
            errorMessage = "The desktop pairing code is invalid."
            return
        }
        do {
            passphrase = try PairingCodeManager.passphrase(for: pairingCode)
        } catch {
            status = .failed
            errorMessage = error.localizedDescription
            return
        }
        self.pairingCode = pairingCode
        active = true
        retryAttempt = 0
        errorMessage = nil
        status = .searching

        let browser = NetServiceBrowser()
        browser.includesPeerToPeer = false
        browser.delegate = self
        browser.schedule(in: .main, forMode: .common)
        self.browser = browser
        browser.searchForServices(ofType: Self.serviceType, inDomain: "local.")
    }

    func stop() {
        active = false
        retryWorkItem?.cancel()
        retryWorkItem = nil
        transport.disconnect()
        browser?.stop()
        browser?.delegate = nil
        browser = nil
        resolvedService?.stop()
        resolvedService?.delegate = nil
        resolvedService = nil
        resolvedTarget = nil
        pairingCode = nil
        passphrase = nil
        invalidateEncoder()
        status = .stopped
        errorMessage = nil
    }

    func offerVideo(_ sampleBuffer: CMSampleBuffer) {
        guard active, status == .connected else { return }
        if compressionSession == nil {
            if !createEncoder() { return }
        }
        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let session = compressionSession,
              let encoderInputPool,
              CVPixelBufferGetWidth(imageBuffer) > 0,
              CVPixelBufferGetHeight(imageBuffer) > 0 else { return }
        var scaledBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(
            kCFAllocatorDefault,
            encoderInputPool,
            &scaledBuffer
        ) == kCVReturnSuccess, let scaledBuffer else { return }
        let inputImage = CIImage(cvPixelBuffer: imageBuffer)
        let scaleX = CGFloat(Self.videoWidth) / CGFloat(CVPixelBufferGetWidth(imageBuffer))
        let scaleY = CGFloat(Self.videoHeight) / CGFloat(CVPixelBufferGetHeight(imageBuffer))
        let outputBounds = CGRect(x: 0, y: 0, width: Self.videoWidth, height: Self.videoHeight)
        let scaledImage = inputImage
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .cropped(to: outputBounds)
        imageContext.render(
            scaledImage,
            to: scaledBuffer,
            bounds: outputBounds,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: scaledBuffer,
            presentationTimeStamp: pts,
            duration: CMTime(value: 1, timescale: 30),
            frameProperties: nil,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )
    }

    func sendVideo(_ annexB: Data) {
        guard active, status == .connected else { return }
        transport.sendRawStream(annexB)
    }

    private func createEncoder() -> Bool {
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Self.videoWidth,
            kCVPixelBufferHeightKey as String: Self.videoHeight,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        var inputPool: CVPixelBufferPool?
        guard CVPixelBufferPoolCreate(
            kCFAllocatorDefault,
            nil,
            attributes as CFDictionary,
            &inputPool
        ) == kCVReturnSuccess, let inputPool else {
            errorMessage = "Unable to allocate desktop H264 input buffers."
            status = .failed
            return false
        }
        var session: VTCompressionSession?
        let context = DesktopEncoderCallbackContext(output: self)
        let callbackPointer = Unmanaged.passRetained(context).toOpaque()
        let encoderSpecification: CFDictionary?
        if #available(iOS 17.4, *) {
            encoderSpecification = [
                kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true
            ] as CFDictionary
        } else {
            encoderSpecification = nil
        }
        let createStatus = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(Self.videoWidth),
            height: Int32(Self.videoHeight),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: encoderSpecification,
            imageBufferAttributes: attributes as CFDictionary,
            compressedDataAllocator: nil,
            outputCallback: desktopEncoderCallback,
            refcon: callbackPointer,
            compressionSessionOut: &session
        )
        guard createStatus == noErr, let session else {
            Unmanaged<DesktopEncoderCallbackContext>.fromOpaque(callbackPointer).release()
            errorMessage = "Unable to initialize desktop H264 output."
            status = .failed
            return false
        }
        let properties: [(CFString, CFTypeRef)] = [
            (kVTCompressionPropertyKey_RealTime, kCFBooleanTrue),
            (kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_H264_Baseline_AutoLevel),
            (kVTCompressionPropertyKey_AverageBitRate, NSNumber(value: 4_000_000)),
            (kVTCompressionPropertyKey_ExpectedFrameRate, NSNumber(value: 30)),
            (kVTCompressionPropertyKey_MaxKeyFrameInterval, NSNumber(value: 60)),
            (kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse)
        ]
        for (key, value) in properties {
            guard VTSessionSetProperty(session, key: key, value: value) == noErr else {
                VTCompressionSessionInvalidate(session)
                Unmanaged<DesktopEncoderCallbackContext>.fromOpaque(callbackPointer).release()
                errorMessage = "Unable to configure desktop H264 output."
                status = .failed
                return false
            }
        }
        guard VTCompressionSessionPrepareToEncodeFrames(session) == noErr else {
            VTCompressionSessionInvalidate(session)
            Unmanaged<DesktopEncoderCallbackContext>.fromOpaque(callbackPointer).release()
            errorMessage = "Unable to prepare desktop H264 output."
            status = .failed
            return false
        }
        compressionSession = session
        compressionCallbackContext = callbackPointer
        encoderInputPool = inputPool
        return true
    }

    fileprivate func handleEncodedSample(_ sampleBuffer: CMSampleBuffer) {
        guard active, status == .connected,
              CMSampleBufferDataIsReady(sampleBuffer),
              let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer),
              let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
        var nalHeaderLength: Int32 = 0
        var parameterSetCount = 0
        guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            formatDescription,
            parameterSetIndex: 0,
            parameterSetPointerOut: nil,
            parameterSetSizeOut: nil,
            parameterSetCountOut: &parameterSetCount,
            nalUnitHeaderLengthOut: &nalHeaderLength
        ) == noErr, nalHeaderLength > 0 else { return }

        var annexB = Data()
        let notSync = (CMGetAttachment(
            sampleBuffer,
            key: kCMSampleAttachmentKey_NotSync,
            attachmentModeOut: nil
        ) as? NSNumber)?.boolValue ?? false
        if !notSync {
            for index in 0..<parameterSetCount {
                var parameterPointer: UnsafePointer<UInt8>?
                var parameterSize = 0
                guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                    formatDescription,
                    parameterSetIndex: index,
                    parameterSetPointerOut: &parameterPointer,
                    parameterSetSizeOut: &parameterSize,
                    parameterSetCountOut: nil,
                    nalUnitHeaderLengthOut: nil
                ) == noErr, let parameterPointer, parameterSize > 0 else { continue }
                annexB.append(contentsOf: [0, 0, 0, 1])
                annexB.append(Data(bytes: parameterPointer, count: parameterSize))
            }
        }

        let totalLength = CMBlockBufferGetDataLength(blockBuffer)
        guard totalLength > 0 else { return }
        var avcc = [UInt8](repeating: 0, count: totalLength)
        guard avcc.withUnsafeMutableBytes({ bytes in
            CMBlockBufferCopyDataBytes(
                blockBuffer,
                atOffset: 0,
                dataLength: totalLength,
                destination: bytes.baseAddress!
            )
        }) == kCMBlockBufferNoErr else { return }
        var offset = 0
        let lengthFieldSize = Int(nalHeaderLength)
        while offset + lengthFieldSize <= avcc.count {
            var length = 0
            for index in 0..<lengthFieldSize {
                length = (length << 8) | Int(avcc[offset + index])
            }
            offset += lengthFieldSize
            guard length > 0, length <= avcc.count - offset else { return }
            annexB.append(contentsOf: [0, 0, 0, 1])
            annexB.append(Data(avcc[offset..<(offset + length)]))
            offset += length
        }
        if !annexB.isEmpty {
            sendVideo(annexB)
        }
    }

    private func invalidateEncoder() {
        if let session = compressionSession {
            VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(session)
        }
        compressionSession = nil
        encoderInputPool = nil
        if let context = compressionCallbackContext {
            Unmanaged<DesktopEncoderCallbackContext>.fromOpaque(context).release()
            compressionCallbackContext = nil
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService,
                           moreComing: Bool) {
        guard active, service.name == Self.serviceName else { return }
        browser.stop()
        resolvedService = service
        service.delegate = self
        service.resolve(withTimeout: 5)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser,
                           didNotSearch errorDict: [String: NSNumber]) {
        guard active else { return }
        errorMessage = "Desktop Bonjour search failed."
        status = .failed
        scheduleRetry()
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        guard active, let passphrase,
              let address = sender.addresses?.compactMap({ data -> String? in
                  data.withUnsafeBytes { raw in
                      var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                      let result = getnameinfo(
                          raw.baseAddress?.assumingMemoryBound(to: sockaddr.self),
                          socklen_t(data.count),
                          &host,
                          socklen_t(host.count),
                          nil,
                          0,
                          NI_NUMERICHOST
                      )
                      return result == 0 ? String(cString: host) : nil
                  }
              }).first(where: { $0.contains(".") }),
              sender.port > 0 else {
            errorMessage = "The desktop service returned an invalid address."
            status = .failed
            scheduleRetry()
            return
        }
        resolvedTarget = (address, sender.port)
        status = .connecting
        transport.connect(host: address, port: sender.port, passphrase: passphrase) { [weak self] error in
            guard let self, self.active else { return }
            DispatchQueue.main.async {
                if let error {
                    self.errorMessage = error.localizedDescription
                    self.status = .failed
                    self.scheduleRetry()
                } else {
                    self.retryAttempt = 0
                    self.errorMessage = nil
                    self.status = .connected
                }
            }
        }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        guard active else { return }
        errorMessage = "The desktop service could not be resolved."
        status = .failed
        scheduleRetry()
    }

    private func scheduleRetry() {
        guard active, retryWorkItem == nil, retryAttempt < 5 else { return }
        let delay = min(30, 1 << retryAttempt)
        retryAttempt += 1
        status = .reconnecting
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.active else { return }
            self.retryWorkItem = nil
            self.transport.disconnect()
            self.resolvedService = nil
            self.status = .searching
            let browser = NetServiceBrowser()
            browser.includesPeerToPeer = false
            browser.delegate = self
            browser.schedule(in: .main, forMode: .common)
            self.browser = browser
            browser.searchForServices(ofType: Self.serviceType, inDomain: "local.")
        }
        retryWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(delay), execute: workItem)
    }
}
