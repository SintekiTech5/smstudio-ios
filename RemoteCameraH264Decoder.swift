import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

private func remoteCameraDecompressionCallback(
    decompressionOutputRefCon: UnsafeMutableRawPointer?,
    sourceFrameRefCon: UnsafeMutableRawPointer?,
    status: OSStatus,
    infoFlags: VTDecodeInfoFlags,
    imageBuffer: CVImageBuffer?,
    presentationTimeStamp: CMTime,
    presentationDuration: CMTime
) {
    guard status == noErr,
          let refCon = decompressionOutputRefCon,
          let imageBuffer else { return }
    let decoder = Unmanaged<RemoteCameraH264Decoder>
        .fromOpaque(refCon)
        .takeUnretainedValue()
    decoder.enqueueDecodedImage(
        imageBuffer,
        presentationTimeStamp: presentationTimeStamp,
        presentationDuration: presentationDuration
    )
}

final class RemoteCameraH264Decoder {
    private let source: RemoteCameraSource
    private let decodeQueue = DispatchQueue(label: "com.masterswitcher.remote-camera-decoder")
    private let stateLock = NSLock()
    private var session: VTDecompressionSession?
    private var formatDescription: CMVideoFormatDescription?
    private var configuredWidth = 0
    private var configuredHeight = 0
    private var stopped = false
    private var droppedFrames = 0
    private var pendingDecodeFrames = 0

    init(source: RemoteCameraSource) {
        self.source = source
    }

    func decode(_ annexBAccessUnit: Data, presentationTimeUs: UInt64? = nil) {
        stateLock.lock()
        guard pendingDecodeFrames < 4, !stopped else {
            stateLock.unlock()
            droppedFrames += 1
            return
        }
        pendingDecodeFrames += 1
        stateLock.unlock()
        decodeQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.stateLock.lock()
                self.pendingDecodeFrames -= 1
                self.stateLock.unlock()
            }
            self.stateLock.lock()
            let stopped = self.stopped
            self.stateLock.unlock()
            guard !stopped, !annexBAccessUnit.isEmpty else { return }

            let nalUnits = Self.splitNALUnits(annexBAccessUnit)
            guard !nalUnits.isEmpty else { return }
            let sps = nalUnits.first(where: { ($0.first.map { Int($0) & 0x1f } == 7) })
            let pps = nalUnits.first(where: { ($0.first.map { Int($0) & 0x1f } == 8) })

            if let sps, let pps {
                let headerWidth = source.width
                let headerHeight = source.height
                let dimensions = headerWidth != nil && headerHeight != nil
                    ? (headerWidth!, headerHeight!)
                    : Self.spsDimensions(sps)
                guard let dimensions else {
                    DispatchQueue.main.async {
                        self.source.status = .decoderError
                        self.source.errorMessage = "The H.264 stream did not provide usable dimensions."
                    }
                    return
                }
                if !configure(width: dimensions.0, height: dimensions.1, sps: sps, pps: pps) {
                    return
                }
            } else {
                stateLock.lock()
                let session = self.session
                stateLock.unlock()
                guard session != nil else {
                    DispatchQueue.main.async {
                        self.source.status = .connected
                    }
                    return
                }
            }

            guard var avcc = Self.toAVCC(nalUnits) else {
                DispatchQueue.main.async {
                    self.source.status = .decoderError
                    self.source.errorMessage = "The H.264 access unit is malformed."
                }
                return
            }
            stateLock.lock()
            let session = self.session
            stateLock.unlock()
            guard let session else { return }

            var avccCopy = avcc
            let avccLength = avccCopy.count
            avccCopy.withUnsafeMutableBytes { buffer in
                guard let baseAddress = buffer.baseAddress else { return }
                var blockBuffer: CMBlockBuffer?
                var status = CMBlockBufferCreateWithMemoryBlock(
                    allocator: kCFAllocatorDefault,
                    memoryBlock: baseAddress,
                    blockLength: avccLength,
                    blockAllocator: kCFAllocatorNull,
                    customBlockSource: nil,
                    offsetToData: 0,
                    dataLength: avccLength,
                    flags: 0,
                    blockBufferOut: &blockBuffer
                )
                guard status == kCMBlockBufferNoErr, let blockBuffer,
                      let formatDescription = self.formatDescription else { return }
                var sampleBuffer: CMSampleBuffer?
                var timing = CMSampleTimingInfo(
                    duration: CMTime(value: 33333, timescale: 1_000_000),
                    presentationTimeStamp: CMTime(
                        value: Int64(presentationTimeUs ?? UInt64(Date().timeIntervalSince1970 * 1_000_000)),
                        timescale: 1_000_000
                    ),
                    decodeTimeStamp: .invalid
                )
                var sampleSize = avccLength
                status = CMSampleBufferCreate(
                    allocator: kCFAllocatorDefault,
                    dataBuffer: blockBuffer,
                    dataReady: true,
                    makeDataReadyCallback: nil,
                    refcon: nil,
                    formatDescription: formatDescription,
                    sampleCount: 1,
                    sampleTimingEntryCount: 1,
                    sampleTimingArray: &timing,
                    sampleSizeEntryCount: 1,
                    sampleSizeArray: &sampleSize,
                    sampleBufferOut: &sampleBuffer
                )
                guard status == noErr, let sampleBuffer else { return }
                var infoFlags = VTDecodeInfoFlags()
                let decodeStatus = VTDecompressionSessionDecodeFrame(
                    session,
                    sampleBuffer: sampleBuffer,
                    flags: [],
                    frameRefcon: nil,
                    infoFlagsOut: &infoFlags
                )
                if decodeStatus != noErr {
                    self.droppedFrames += 1
                    DispatchQueue.main.async {
                        self.source.status = .decoderError
                        self.source.errorMessage = "H.264 frame decoding failed."
                    }
                } else {
                    DispatchQueue.main.async {
                        self.source.status = .decoding
                    }
                }
            }
        }
    }

    func stop() {
        stateLock.lock()
        stopped = true
        let session = self.session
        self.session = nil
        stateLock.unlock()
        decodeQueue.async {
            if let session { VTDecompressionSessionInvalidate(session) }
        }
    }

    fileprivate func enqueueDecodedImage(
        _ imageBuffer: CVImageBuffer,
        presentationTimeStamp: CMTime,
        presentationDuration: CMTime
    ) {
        guard let formatDescription else { return }
        var timing = CMSampleTimingInfo(
            duration: presentationDuration.isValid ? presentationDuration : CMTime(value: 33333, timescale: 1_000_000),
            presentationTimeStamp: presentationTimeStamp,
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: imageBuffer,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        guard status == noErr, let sampleBuffer else { return }
        DispatchQueue.main.async { [weak self, weak source = source] in
            guard let self, let source else { return }
            self.source.previewView.enqueue(sampleBuffer)
            source.recordFrame()
        }
        source.onProgramFrame?(
            imageBuffer,
            presentationTimeStamp,
            source.rotationDegrees,
            source.isPortrait
        )
    }

    private func configure(width: Int, height: Int, sps: Data, pps: Data) -> Bool {
        stateLock.lock()
        let unchanged = session != nil
            && configuredWidth == width
            && configuredHeight == height
        stateLock.unlock()
        if unchanged { return true }

        if let existing = session {
            VTDecompressionSessionInvalidate(existing)
        }

        var formatDescription: CMVideoFormatDescription?
        let parameterSets = [sps, pps]
        var sizes = parameterSets.map { $0.count }
        var formatStatus: OSStatus = -1
        sps.withUnsafeBytes { spsBuffer in
            pps.withUnsafeBytes { ppsBuffer in
                let spsPointer = spsBuffer.bindMemory(to: UInt8.self).baseAddress!
                let ppsPointer = ppsBuffer.bindMemory(to: UInt8.self).baseAddress!
                var pointers: [UnsafePointer<UInt8>] = [spsPointer, ppsPointer]
                formatStatus = pointers.withUnsafeMutableBufferPointer { pointerBuffer in
                    sizes.withUnsafeMutableBufferPointer { sizeBuffer in
                        CMVideoFormatDescriptionCreateFromH264ParameterSets(
                            allocator: kCFAllocatorDefault,
                            parameterSetCount: pointerBuffer.count,
                            parameterSetPointers: pointerBuffer.baseAddress!,
                            parameterSetSizes: sizeBuffer.baseAddress!,
                            nalUnitHeaderLength: 4,
                            formatDescriptionOut: &formatDescription
                        )
                    }
                }
            }
        }
        guard formatStatus == noErr, let formatDescription else {
            DispatchQueue.main.async {
                self.source.status = .decoderError
                self.source.errorMessage = "Unable to create the H.264 format description."
            }
            return false
        }

        var outputCallback = VTDecompressionOutputCallbackRecord(
            decompressionOutputCallback: remoteCameraDecompressionCallback,
            decompressionOutputRefCon: Unmanaged.passUnretained(self).toOpaque()
        )
        let attributes: [NSString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferWidthKey: width,
            kCVPixelBufferHeightKey: height,
            kCVPixelBufferOpenGLESCompatibilityKey: true
        ]
        var session: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            formatDescription: formatDescription,
            decoderSpecification: nil,
            imageBufferAttributes: attributes as CFDictionary,
            outputCallback: &outputCallback,
            decompressionSessionOut: &session
        )
        guard status == noErr, let session else {
            DispatchQueue.main.async {
                self.source.status = .decoderError
                self.source.errorMessage = "Unable to initialize the H.264 decoder."
            }
            return false
        }
        stateLock.lock()
        self.session = session
        self.formatDescription = formatDescription
        configuredWidth = width
        configuredHeight = height
        stateLock.unlock()
        DispatchQueue.main.async {
            self.source.width = width
            self.source.height = height
            self.source.status = .decoding
            self.source.errorMessage = nil
        }
        return true
    }

    private static func splitNALUnits(_ accessUnit: Data) -> [Data] {
        var units: [Data] = []
        var index = 0
        while index + 3 < accessUnit.count {
            var startLength = 0
            if accessUnit[index] == 0, accessUnit[index + 1] == 0,
               accessUnit[index + 2] == 1 {
                startLength = 3
            } else if index + 4 < accessUnit.count,
                      accessUnit[index] == 0, accessUnit[index + 1] == 0,
                      accessUnit[index + 2] == 0, accessUnit[index + 3] == 1 {
                startLength = 4
            }
            if startLength == 0 {
                index += 1
                continue
            }
            let start = index + startLength
            var end = start
            while end + 3 < accessUnit.count {
                if accessUnit[end] == 0, accessUnit[end + 1] == 0,
                   accessUnit[end + 2] == 1 {
                    break
                }
                if end + 4 < accessUnit.count,
                   accessUnit[end] == 0, accessUnit[end + 1] == 0,
                   accessUnit[end + 2] == 0, accessUnit[end + 3] == 1 {
                    break
                }
                end += 1
            }
            if end >= accessUnit.count { end = accessUnit.count }
            if end > start { units.append(accessUnit.subdata(in: start..<end)) }
            index = end
        }
        return units
    }

    private static func toAVCC(_ nalUnits: [Data]) -> Data? {
        var avcc = Data()
        avcc.reserveCapacity(nalUnits.reduce(0) { $0 + $1.count + 4 })
        for nal in nalUnits {
            guard !nal.isEmpty, nal.count <= UInt32.max else { return nil }
            var length = UInt32(nal.count).bigEndian
            withUnsafeBytes(of: &length) { avcc.append(contentsOf: $0) }
            avcc.append(nal)
        }
        return avcc
    }

    private static func spsDimensions(_ sps: Data) -> (Int, Int)? {
        guard sps.count >= 8 else { return nil }
        var data = Array(sps)
        var bitPosition = 24
        let totalBits = data.count * 8
        func readBits(_ count: Int) -> Int? {
            var value = 0
            for _ in 0..<count {
                guard bitPosition < totalBits else { return nil }
                let byteIndex = bitPosition / 8
                let bitIndex = 7 - (bitPosition % 8)
                value = (value << 1) | ((Int(data[byteIndex]) >> bitIndex) & 1)
                bitPosition += 1
            }
            return value
        }
        func ue() -> Int? {
            var zeros = 0
            while bitPosition < totalBits {
                guard let bit = readBits(1) else { return nil }
                if bit == 0 { zeros += 1 } else { break }
            }
            guard zeros < 32, let suffix = readBits(zeros) else { return nil }
            return (1 << zeros) - 1 + suffix
        }
        guard let profileIdc = readBits(8),
              profileIdc >= 0,
              readBits(8) != nil,
              readBits(8) != nil,
              let seqParameterSetId = ue(),
              seqParameterSetId >= 0 else { return nil }
        var chromaFormatIdc = 1
        if [44, 83, 100, 110, 122, 244, 44, 64].contains(profileIdc) {
            guard let chroma = ue() else { return nil }
            chromaFormatIdc = chroma
            if chroma == 3 {
                guard readBits(1) != nil else { return nil }
            }
            _ = ue()
            _ = readBits(1)
            let seqScalingMatrixPresent = readBits(1)
            if seqScalingMatrixPresent == 1 {
                for _ in 0..<((chromaFormatIdc != 3 ? 8 : 12)) {
                    if readBits(1) == 1 {
                        for _ in 0..<6 { _ = ue() }
                    }
                }
            }
        }
        guard let widthMinusOne = ue(), let heightMinusOne = ue() else { return nil }
        let frameMbsOnlyFlag = readBits(1)
        let width = (widthMinusOne + 1) * 16
        let height = (heightMinusOne + 1) * 16 * (frameMbsOnlyFlag == 0 ? 2 : 1)
        return (width, height)
    }
}
