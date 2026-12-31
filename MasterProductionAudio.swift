import AVFoundation
import Combine
import CoreMedia
import Foundation

enum AudioNoiseSuppressionMode: String, CaseIterable, Identifiable {
    case native
    case rnnoise

    var id: String { rawValue }

    var title: String {
        switch self {
        case .native: return "iOS voice processing"
        case .rnnoise: return "RNNoise"
        }
    }
}

enum AudioInputSampleRatePreference: String, CaseIterable, Identifiable {
    case hz44100
    case hz48000

    var id: String { rawValue }
    var sampleRate: Double {
        switch self {
        case .hz44100: return 44_100
        case .hz48000: return 48_000
        }
    }

    var title: String {
        switch self {
        case .hz44100: return "44.1 kHz"
        case .hz48000: return "48 kHz"
        }
    }
}

enum AudioNoiseSuppressionStatus: Equatable {
    case off
    case waitingForInput
    case nativeEnabled
    case rnnoiseEnabled
    case fallback(String)
    case unavailable(String)

    var message: String {
        switch self {
        case .off:
            return "Noise suppression is off."
        case .waitingForInput:
            return "Waiting for a microphone route."
        case .nativeEnabled:
            return "Using iOS voice processing."
        case .rnnoiseEnabled:
            return "Using RNNoise."
        case let .fallback(detail), let .unavailable(detail):
            return detail
        }
    }
}

final class RNNoiseProcessor {
    private var handle: OpaquePointer?

    init() throws {
        guard let handle = smstudio_rnnoise_create() else {
            throw NSError(
                domain: "RNNoise",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "RNNoise could not initialize."]
            )
        }
        self.handle = handle
    }

    func process(_ samples: inout [Float]) -> Bool {
        guard let handle, samples.count == 480 else { return false }
        return samples.withUnsafeMutableBufferPointer { buffer in
            guard let baseAddress = buffer.baseAddress else { return false }
            return smstudio_rnnoise_process(handle, baseAddress, buffer.count) == 1
        }
    }

    deinit {
        if let handle {
            smstudio_rnnoise_destroy(handle)
        }
    }
}

enum MasterAudioStatus: Equatable {
    case stopped
    case requestingPermission
    case waitingForRoute
    case running
    case interrupted
    case failed

    var isActive: Bool {
        switch self {
        case .running, .waitingForRoute, .interrupted:
            return true
        case .stopped, .requestingPermission, .failed:
            return false
        }
    }

    var title: String {
        switch self {
        case .stopped: return "Stopped"
        case .requestingPermission: return "Requesting microphone permission"
        case .waitingForRoute: return "Waiting for an audio input"
        case .running: return "Microphone active"
        case .interrupted: return "Audio interrupted"
        case .failed: return "Audio unavailable"
        }
    }
}

struct MasterAudioMeter: Equatable {
    var peak: Float = 0
    var rms: Float = 0
}

struct MasterAudioChannel: Identifiable, Equatable {
    let id: UUID
    var name: String
    var volume: Float
    var gain: Float
    var muted: Bool
    var solo: Bool
    var meter: MasterAudioMeter
    var effects: AudioChannelEffects
    var isConnected: Bool

    init(id: UUID = UUID(), name: String, volume: Float = 1, gain: Float = 1,
         muted: Bool = false, solo: Bool = false,
         effects: AudioChannelEffects = AudioChannelEffects(),
         isConnected: Bool = true) {
        self.id = id
        self.name = name
        self.volume = volume
        self.gain = gain
        self.muted = muted
        self.solo = solo
        self.meter = MasterAudioMeter()
        self.effects = effects
        self.isConnected = isConnected
    }
}

struct AudioParametricEqBand: Equatable {
    var frequencyHz: Float = 1_000
    var gainDb: Float = 0
    var q: Float = 1

    var isValid: Bool {
        frequencyHz.isFinite && (20...20_000).contains(frequencyHz)
            && gainDb.isFinite && (-18...18).contains(gainDb)
            && q.isFinite && (0.1...10).contains(q)
    }
}

private struct AudioProcessingState {
    var channels: [UUID: MasterAudioChannel] = [:]
    var masterVolume: Float = 1
    var masterMuted = false
    var limiterEnabled = true
    var noiseGateEnabled = false
    var compressorEnabled = false
    var noiseReductionEnabled = true
    var noiseSuppressionMode: AudioNoiseSuppressionMode = .native
    var masterDuckingEnabled = true
    var eqGainsDb = [Float](repeating: 0, count: 10)
    var preferredInputUID: String?
    var preferredInputSampleRate = 48_000.0
    var speakerOutputOverride = false
}

struct AudioChannelEffects: Equatable {
    var bassGainDb: Float = 0
    var midGainDb: Float = 0
    var trebleGainDb: Float = 0
    var graphicEqGainsDb = [Float](repeating: 0, count: 10)
    var parametricBands: [AudioParametricEqBand] = []
    var noiseGateEnabled = false
    var gateThresholdDb: Float = -55
    var gateFloorDb: Float = -80
    var gateAttackMs: Float = 5
    var gateReleaseMs: Float = 100
    var compressorEnabled = false
    var compressorThresholdDb: Float = -18
    var compressorRatio: Float = 3
    var compressorAttackMs: Float = 10
    var compressorReleaseMs: Float = 120

    var isValid: Bool {
        bassGainDb.isFinite && (-18...18).contains(bassGainDb)
            && midGainDb.isFinite && (-18...18).contains(midGainDb)
            && trebleGainDb.isFinite && (-18...18).contains(trebleGainDb)
            && graphicEqGainsDb.count == 10
            && graphicEqGainsDb.allSatisfy { $0.isFinite && (-12...12).contains($0) }
            && parametricBands.count <= 4
            && parametricBands.allSatisfy { $0.isValid }
            && (-96...0).contains(gateThresholdDb)
            && (-96...0).contains(gateFloorDb)
            && (0.1...500).contains(gateAttackMs)
            && (1...2_000).contains(gateReleaseMs)
            && (-60...0).contains(compressorThresholdDb)
            && (1...20).contains(compressorRatio)
            && (0.1...500).contains(compressorAttackMs)
            && (1...2_000).contains(compressorReleaseMs)
    }
}

private let graphicEQFrequenciesHz: [Float] = [
    31, 62, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000
]

private struct BiquadCoefficients {
    let b0: Float
    let b1: Float
    let b2: Float
    let a1: Float
    let a2: Float

    static func peaking(
        frequency: Float,
        q: Float,
        gainDb: Float,
        sampleRate: Float
    ) -> BiquadCoefficients {
        let safeFrequency = min(frequency, sampleRate * 0.45)
        let omega = 2 * Float.pi * safeFrequency / sampleRate
        let alpha = sin(omega) / (2 * q)
        let amplitude = pow(10, gainDb / 40)
        return normalized(
            b0: 1 + alpha * amplitude,
            b1: -2 * cos(omega),
            b2: 1 - alpha * amplitude,
            a0: 1 + alpha / amplitude,
            a1: -2 * cos(omega),
            a2: 1 - alpha / amplitude
        )
    }

    static func lowShelf(frequency: Float, gainDb: Float, sampleRate: Float) -> BiquadCoefficients {
        let amplitude = pow(10, gainDb / 40)
        let omega = 2 * Float.pi * frequency / sampleRate
        let cosine = cos(omega)
        let alpha = sin(omega) / 2 * sqrt(2)
        let beta = 2 * sqrt(amplitude) * alpha
        return normalized(
            b0: amplitude * ((amplitude + 1) - (amplitude - 1) * cosine + beta),
            b1: 2 * amplitude * ((amplitude - 1) - (amplitude + 1) * cosine),
            b2: amplitude * ((amplitude + 1) - (amplitude - 1) * cosine - beta),
            a0: (amplitude + 1) + (amplitude - 1) * cosine + beta,
            a1: -2 * ((amplitude - 1) + (amplitude + 1) * cosine),
            a2: (amplitude + 1) + (amplitude - 1) * cosine - beta
        )
    }

    static func highShelf(frequency: Float, gainDb: Float, sampleRate: Float) -> BiquadCoefficients {
        let amplitude = pow(10, gainDb / 40)
        let omega = 2 * Float.pi * frequency / sampleRate
        let cosine = cos(omega)
        let alpha = sin(omega) / 2 * sqrt(2)
        let beta = 2 * sqrt(amplitude) * alpha
        return normalized(
            b0: amplitude * ((amplitude + 1) + (amplitude - 1) * cosine + beta),
            b1: -2 * amplitude * ((amplitude - 1) + (amplitude + 1) * cosine),
            b2: amplitude * ((amplitude + 1) + (amplitude - 1) * cosine - beta),
            a0: (amplitude + 1) - (amplitude - 1) * cosine + beta,
            a1: 2 * ((amplitude - 1) - (amplitude + 1) * cosine),
            a2: (amplitude + 1) - (amplitude - 1) * cosine - beta
        )
    }

    private static func normalized(
        b0: Float, b1: Float, b2: Float,
        a0: Float, a1: Float, a2: Float
    ) -> BiquadCoefficients {
        BiquadCoefficients(
            b0: b0 / a0,
            b1: b1 / a0,
            b2: b2 / a0,
            a1: a1 / a0,
            a2: a2 / a0
        )
    }
}

private struct BiquadState {
    var z1: Float = 0
    var z2: Float = 0

    mutating func process(_ sample: Float, coefficients: BiquadCoefficients) -> Float {
        let output = coefficients.b0 * sample + z1
        z1 = coefficients.b1 * sample - coefficients.a1 * output + z2
        z2 = coefficients.b2 * sample - coefficients.a2 * output
        return output
    }

    mutating func reset() {
        z1 = 0
        z2 = 0
    }
}

private final class StereoBiquad {
    private var left = BiquadState()
    private var right = BiquadState()
    private var coefficients = BiquadCoefficients.peaking(
        frequency: 1_000, q: 1, gainDb: 0, sampleRate: 48_000
    )

    func configure(_ coefficients: BiquadCoefficients) {
        self.coefficients = coefficients
    }

    func configure(frequency: Float, q: Float, gainDb: Float, sampleRate: Float) {
        configure(.peaking(
            frequency: frequency,
            q: q,
            gainDb: gainDb,
            sampleRate: sampleRate
        ))
    }

    func process(left leftSample: Float, right rightSample: Float) -> (Float, Float) {
        (
            left.process(leftSample, coefficients: coefficients),
            right.process(rightSample, coefficients: coefficients)
        )
    }

    func reset() {
        left.reset()
        right.reset()
    }
}

final class AudioInputResampler {
    private var inputSampleRate: Double?
    private var inputSamples: [Float] = []
    private var outputSamples: [Float] = []
    private var position = 0.0

    func append(_ samples: [Float], sampleRate: Double) throws -> [[Float]] {
        guard sampleRate.isFinite, (8_000...192_000).contains(sampleRate) else {
            throw NSError(
                domain: "MasterAudio",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "The microphone input sample rate is unsupported."]
            )
        }
        if let inputSampleRate, abs(inputSampleRate - sampleRate) > 0.5 {
            reset()
        }
        inputSampleRate = sampleRate
        inputSamples.append(contentsOf: samples)
        let step = sampleRate / 48_000
        while position + 1 < Double(inputSamples.count) {
            let lower = Int(position)
            let fraction = Float(position - Double(lower))
            let first = inputSamples[lower]
            let second = inputSamples[lower + 1]
            outputSamples.append(first + (second - first) * fraction)
            position += step
        }

        let consumed = min(Int(position), max(inputSamples.count - 1, 0))
        if consumed > 0 {
            inputSamples.removeFirst(consumed)
            position -= Double(consumed)
        }

        var blocks = [[Float]]()
        while outputSamples.count >= 480 {
            blocks.append(Array(outputSamples.prefix(480)))
            outputSamples.removeFirst(480)
        }
        return blocks
    }

    func reset() {
        inputSampleRate = nil
        inputSamples.removeAll(keepingCapacity: true)
        outputSamples.removeAll(keepingCapacity: true)
        position = 0
    }
}

final class AudioEffectsProcessor {
    private let filters = (0..<17).map { _ in StereoBiquad() }
    private var gateEnvelope: Float = 0
    private var gateGain: Float = 1
    private var compressorEnvelope: Float = 0
    private var compressorGain: Float = 1

    func reset() {
        filters.forEach { $0.reset() }
        gateEnvelope = 0
        gateGain = 1
        compressorEnvelope = 0
        compressorGain = 1
    }

    func process(_ samples: inout [Float], settings: AudioChannelEffects, sampleRate: Float) {
        guard settings.isValid, samples.count.isMultiple(of: 2), sampleRate > 0 else { return }
        filters[0].configure(.lowShelf(
            frequency: 140,
            gainDb: settings.bassGainDb,
            sampleRate: sampleRate
        ))
        filters[1].configure(.peaking(
            frequency: 1_000,
            q: 0.8,
            gainDb: settings.midGainDb,
            sampleRate: sampleRate
        ))
        filters[2].configure(.highShelf(
            frequency: 7_000,
            gainDb: settings.trebleGainDb,
            sampleRate: sampleRate
        ))
        for index in 0..<10 {
            filters[index + 3].configure(
                frequency: graphicEQFrequenciesHz[index],
                q: 1.4142135,
                gainDb: settings.graphicEqGainsDb[index],
                sampleRate: sampleRate
            )
        }
        for index in 0..<4 {
            if settings.parametricBands.indices.contains(index) {
                let band = settings.parametricBands[index]
                filters[index + 13].configure(
                    frequency: band.frequencyHz,
                    q: band.q,
                    gainDb: band.gainDb,
                    sampleRate: sampleRate
                )
            } else {
                filters[index + 13].configure(
                    frequency: 1_000,
                    q: 1,
                    gainDb: 0,
                    sampleRate: sampleRate
                )
            }
        }

        let gateThreshold = pow(10, settings.gateThresholdDb / 20)
        let gateFloor = pow(10, settings.gateFloorDb / 20)
        let compressorThreshold = pow(10, settings.compressorThresholdDb / 20)
        let gateAttack = Self.coefficient(milliseconds: settings.gateAttackMs, sampleRate: sampleRate)
        let gateRelease = Self.coefficient(milliseconds: settings.gateReleaseMs, sampleRate: sampleRate)
        let compressorAttack = Self.coefficient(milliseconds: settings.compressorAttackMs, sampleRate: sampleRate)
        let compressorRelease = Self.coefficient(milliseconds: settings.compressorReleaseMs, sampleRate: sampleRate)

        var frame = 0
        while frame < samples.count {
            var left = samples[frame]
            var right = samples[frame + 1]
            for filter in filters {
                (left, right) = filter.process(left: left, right: right)
            }

            let level = max(abs(left), abs(right))
            gateEnvelope = Self.follow(
                level, current: gateEnvelope,
                attack: gateAttack, release: gateRelease
            )
            compressorEnvelope = Self.follow(
                level, current: compressorEnvelope,
                attack: compressorAttack, release: compressorRelease
            )

            if settings.noiseGateEnabled {
                let target = gateEnvelope >= gateThreshold ? Float(1) : gateFloor
                let coefficient = target > gateGain ? gateAttack : gateRelease
                gateGain = coefficient * gateGain + (1 - coefficient) * target
                left *= gateGain
                right *= gateGain
            } else {
                gateGain = gateRelease * gateGain + (1 - gateRelease)
            }
            if settings.compressorEnabled, compressorEnvelope > compressorThreshold {
                let levelDb = 20 * log10(max(compressorEnvelope, 0.000001))
                let outputDb = settings.compressorThresholdDb
                    + (levelDb - settings.compressorThresholdDb) / settings.compressorRatio
                let target = pow(10, (outputDb - levelDb) / 20)
                compressorGain = compressorAttack * compressorGain
                    + (1 - compressorAttack) * target
            } else {
                compressorGain = compressorRelease * compressorGain
                    + (1 - compressorRelease)
            }
            left *= compressorGain
            right *= compressorGain
            samples[frame] = left
            samples[frame + 1] = right
            frame += 2
        }
    }

    private static func coefficient(milliseconds: Float, sampleRate: Float) -> Float {
        exp(-1 / (max(milliseconds, 0.1) * 0.001 * sampleRate))
    }

    private static func follow(
        _ value: Float,
        current: Float,
        attack: Float,
        release: Float
    ) -> Float {
        let coefficient = value > current ? attack : release
        return coefficient * current + (1 - coefficient) * value
    }
}

final class RemoteAudioSynchronizer {
    private let packetFrames = 960
    private let capacity = 8
    private let targetPackets = 2
    private var packets = [[Int16]]()
    private var timestamps = [UInt64]()
    private var readIndex = 0
    private var writeIndex = 0
    private var playbackStarted = false
    private var expectedTimestamp: UInt64 = 0
    private var lastTimestamp: UInt64 = 0
    private var hasTimestamp = false
    private(set) var droppedPackets: UInt64 = 0
    private var currentPacket = [Int16](repeating: 0, count: 960 * 2)
    private var currentOffsetFrames = 960

    init() {
        packets = (0..<capacity).map { _ in [Int16](repeating: 0, count: packetFrames * 2) }
        timestamps = [UInt64](repeating: 0, count: capacity)
    }

    func offer(pcm: Data, presentationTimeUs: UInt64) -> Bool {
        guard pcm.count == packetFrames * 2 * 2,
              presentationTimeUs <= UInt64.max - 20_000,
              !hasTimestamp || presentationTimeUs > lastTimestamp else {
            droppedPackets += 1
            return false
        }
        if writeIndex - readIndex >= capacity {
            droppedPackets += 1
            return false
        }
        var samples = [Int16](repeating: 0, count: packetFrames * 2)
        pcm.withUnsafeBytes { bytes in
            for index in 0..<samples.count {
                let offset = index * 2
                let value = UInt16(bytes[offset])
                    | (UInt16(bytes[offset + 1]) << 8)
                samples[index] = Int16(bitPattern: value)
            }
        }
        let slot = writeIndex & (capacity - 1)
        packets[slot] = samples
        timestamps[slot] = presentationTimeUs
        writeIndex += 1
        lastTimestamp = presentationTimeUs
        hasTimestamp = true
        return true
    }

    func read480Frames() -> [Float] {
        var output = [Float](repeating: 0, count: 480 * 2)
        if !playbackStarted {
            guard writeIndex - readIndex >= targetPackets else { return output }
            playbackStarted = true
            expectedTimestamp = timestamps[readIndex & (capacity - 1)]
        }
        var frame = 0
        while frame < 480 {
            if currentOffsetFrames >= packetFrames {
                guard readIndex < writeIndex else {
                    expectedTimestamp += UInt64(480 - frame) * 1_000_000 / 48_000
                    break
                }
                let slot = readIndex & (capacity - 1)
                let timestamp = timestamps[slot]
                let packetEnd = timestamp + 20_000
                if packetEnd <= expectedTimestamp {
                    readIndex += 1
                    droppedPackets += 1
                    continue
                }
                if timestamp > expectedTimestamp,
                   timestamp - expectedTimestamp > 5_000 {
                    let gapMicros = timestamp - expectedTimestamp
                    let blockMicros = UInt64(480 - frame) * 1_000_000 / 48_000
                    let gap = gapMicros > blockMicros
                        ? 480 - frame
                        : max(1, Int(gapMicros * 48_000 / 1_000_000))
                    frame += gap
                    expectedTimestamp += UInt64(gap) * 1_000_000 / 48_000
                    continue
                }
                readIndex += 1
                currentPacket = packets[slot]
                currentOffsetFrames = timestamp < expectedTimestamp
                    ? min(packetFrames, Int((expectedTimestamp - timestamp) * 48_000 / 1_000_000))
                    : 0
                if currentOffsetFrames >= packetFrames {
                    droppedPackets += 1
                    continue
                }
            }
            let count = min(480 - frame, packetFrames - currentOffsetFrames)
            for index in 0..<count {
                let sourceIndex = (currentOffsetFrames + index) * 2
                let destinationIndex = (frame + index) * 2
                output[destinationIndex] = Float(currentPacket[sourceIndex]) / 32768
                output[destinationIndex + 1] = Float(currentPacket[sourceIndex + 1]) / 32768
            }
            currentOffsetFrames += count
            frame += count
            expectedTimestamp += UInt64(count) * 1_000_000 / 48_000
        }
        return output
    }

    func reset() {
        readIndex = writeIndex
        playbackStarted = false
        expectedTimestamp = 0
        lastTimestamp = 0
        hasTimestamp = false
        currentOffsetFrames = packetFrames
    }
}

struct SharedProgramAudioPacket: Equatable {
    let presentationTimeUs: UInt64
    let stereoPCMFloat32: [Float]
}

final class SharedProgramAudioOutput: ObservableObject {
    @Published private(set) var meter = MasterAudioMeter()
    @Published private(set) var packetsReceived: UInt64 = 0
    @Published private(set) var lastPacket: SharedProgramAudioPacket?
    @Published private(set) var encodedPacketCount: UInt64 = 0
    struct EncodedPacket: Equatable {
        let presentationTimeUs: UInt64
        let data: Data
    }
    private var encodedSubscribers: [(EncodedPacket) -> Void] = []
    private var encoderInputFormat: AVAudioFormat?
    private var encoderOutputFormat: AVAudioFormat?
    private var audioConverter: AVAudioConverter?
    private var pendingEncoderSamples = [Float]()

    private let queue = DispatchQueue(
        label: "com.masterswitcher.shared-program-audio",
        qos: .userInitiated
    )
    private var subscribers: [(SharedProgramAudioPacket) -> Void] = []
    private var nextPresentationTimeUs: UInt64?
    var onSharedAudioSample: ((CMSampleBuffer) -> Void)?

    func subscribe(_ subscriber: @escaping (SharedProgramAudioPacket) -> Void) {
        queue.async { [weak self] in
            self?.subscribers.append(subscriber)
        }
    }

    func subscribeEncoded(_ subscriber: @escaping (EncodedPacket) -> Void) {
        queue.async { [weak self] in
            self?.encodedSubscribers.append(subscriber)
        }
    }

    func publish(_ samples: [Float], presentationTimeUs: UInt64? = nil) {
        queue.async { [weak self] in
            guard let self else { return }
            let now = DispatchTime.now().uptimeNanoseconds / 1_000
            let timestamp = presentationTimeUs ?? self.nextPresentationTimeUs ?? UInt64(now)
            let packet = SharedProgramAudioPacket(
                presentationTimeUs: timestamp,
                stereoPCMFloat32: samples
            )
            self.nextPresentationTimeUs = timestamp + 10_000
            var peak: Float = 0
            var squareSum: Double = 0
            for sample in samples {
                let value = sample
                peak = max(peak, abs(value))
                squareSum += Double(value * value)
            }
            let rms = sqrt(squareSum / Double(max(samples.count, 1)))
            self.packetsReceived &+= 1
            DispatchQueue.main.async {
                self.lastPacket = packet
                self.meter = MasterAudioMeter(peak: peak, rms: Float(rms))
            }
            self.subscribers.forEach { $0(packet) }
            self.publishAudioSample(samples: packet.stereoPCMFloat32,
                                    presentationTimeUs: timestamp)
            self.processAACEncoder(samples: packet.stereoPCMFloat32,
                                   presentationTimeUs: timestamp)
        }
    }

    private func publishAudioSample(samples: [Float], presentationTimeUs: UInt64) {
        guard samples.count == 960, !samples.isEmpty else { return }
        var streamDescription = AudioStreamBasicDescription(
            mSampleRate: 48_000,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsFloat
                | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 8,
            mFramesPerPacket: 1,
            mBytesPerFrame: 8,
            mChannelsPerFrame: 2,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        var formatDescription: CMAudioFormatDescription?
        let formatStatus = CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            asbd: &streamDescription,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &formatDescription
        )
        guard formatStatus == noErr, let formatDescription else { return }

        let byteCount = samples.count * MemoryLayout<Float>.size
        let memory = UnsafeMutableRawPointer.allocate(
            byteCount: byteCount,
            alignment: MemoryLayout<Float>.alignment
        )
        samples.withUnsafeBytes { bytes in
            memory.copyMemory(from: bytes.baseAddress!, byteCount: byteCount)
        }
        var blockBuffer: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: memory,
            blockLength: byteCount,
            blockAllocator: kCFAllocatorMalloc,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: byteCount,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard status == kCMBlockBufferNoErr, let blockBuffer else {
            memory.deallocate()
            return
        }

        var sampleBuffer: CMSampleBuffer?
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 480, timescale: 48_000),
            presentationTimeStamp: CMTime(value: Int64(presentationTimeUs), timescale: 1_000_000),
            decodeTimeStamp: .invalid
        )
        var sampleSizes = [Int](repeating: 8, count: 480)
        status = sampleSizes.withUnsafeMutableBufferPointer { sizePointer in
            CMSampleBufferCreate(
                allocator: kCFAllocatorDefault,
                dataBuffer: blockBuffer,
                dataReady: true,
                makeDataReadyCallback: nil,
                refcon: nil,
                formatDescription: formatDescription,
                sampleCount: 480,
                sampleTimingEntryCount: 1,
                sampleTimingArray: &timing,
                sampleSizeEntryCount: 480,
                sampleSizeArray: sizePointer.baseAddress,
                sampleBufferOut: &sampleBuffer
            )
        }
        guard status == noErr, let sampleBuffer else { return }
        withUnsafeMutableBytes(of: &timing) { _ in }
        onSharedAudioSample?(sampleBuffer)
    }

    private func processAACEncoder(samples: [Float], presentationTimeUs: UInt64) {
        pendingEncoderSamples.append(contentsOf: samples)
        guard pendingEncoderSamples.count >= 1024 * 2 else { return }

        if audioConverter == nil {
            guard let inputFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 48_000,
                channels: 2,
                interleaved: false
            ) else { return }
            let outputSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 128_000
            ]
            guard let compressedFormat = AVAudioFormat(settings: outputSettings) else { return }
            encoderInputFormat = inputFormat
            encoderOutputFormat = compressedFormat
            audioConverter = AVAudioConverter(from: inputFormat, to: compressedFormat)
        }
        guard let converter = audioConverter,
              let inputFormat = encoderInputFormat,
              let outputFormat = encoderOutputFormat,
              let pcmBuffer = AVAudioPCMBuffer(
                pcmFormat: inputFormat,
                frameCapacity: AVAudioFrameCount(1024)
              ) else { return }
        pcmBuffer.frameLength = 1024
        guard let left = pcmBuffer.floatChannelData?[0],
              let right = pcmBuffer.floatChannelData?[1] else { return }
        for frame in 0..<1024 {
            let sourceIndex = frame * 2
            left[frame] = pendingEncoderSamples[sourceIndex]
            right[frame] = pendingEncoderSamples[sourceIndex + 1]
        }
        if pendingEncoderSamples.count > 2048 {
            pendingEncoderSamples.removeFirst(2048)
        } else {
            pendingEncoderSamples.removeFirst(pendingEncoderSamples.count)
        }

        let packet = AVAudioCompressedBuffer(
            format: outputFormat,
            packetCapacity: 1,
            maximumPacketSize: 1_024
        )
        var converterError: NSError?
        var supplied = false
        converter.convert(to: packet, error: &converterError) { _, status in
            guard !supplied else {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return pcmBuffer
        }
        guard converterError == nil,
              packet.byteLength > 0 else { return }
        let data = Data(bytes: packet.data, count: Int(packet.byteLength))
        let encoded = EncodedPacket(
            presentationTimeUs: presentationTimeUs,
            data: data
        )
        encodedPacketCount &+= 1
        let count = encodedPacketCount
        DispatchQueue.main.async {
            self.encodedPacketCount = count
        }
        encodedSubscribers.forEach { $0(encoded) }
    }

    func reset() {
        queue.async { [weak self] in
            self?.nextPresentationTimeUs = nil
            self?.subscribers.removeAll()
            self?.encodedSubscribers.removeAll()
            self?.pendingEncoderSamples.removeAll(keepingCapacity: false)
            self?.audioConverter = nil
        }
    }
}

final class MasterProductionAudio: NSObject, ObservableObject {
    @Published private(set) var status: MasterAudioStatus = .stopped
    @Published private(set) var errorMessage: String?
    @Published private(set) var availableInputs: [AVAudioSessionPortDescription] = []
    @Published private(set) var selectedInputName = "No input"
    @Published private(set) var selectedInputUID: String?
    @Published private(set) var selectedInputFormat = "Format unavailable"
    @Published var preferredInputSampleRate: AudioInputSampleRatePreference = .hz48000 {
        didSet {
            guard oldValue != preferredInputSampleRate else { return }
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
            if status == .running {
                recreateAudioGraphAfterRouteChange()
            }
        }
    }
    @Published private(set) var activeOutputName = "No output"
    @Published private(set) var speakerOutputOverride = false
    @Published private(set) var monitorAudioEnabled = false
    @Published private(set) var channels: [MasterAudioChannel] = []
    @Published private(set) var programMeter = MasterAudioMeter()
    @Published var masterVolume: Float = 1 {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
        }
    }
    @Published var masterMuted = false {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
        }
    }
    @Published var limiterEnabled = true {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
        }
    }
    @Published var noiseReductionEnabled = true {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
            if oldValue != noiseReductionEnabled, status == .running {
                recreateAudioGraphAfterRouteChange()
            }
        }
    }
    @Published var noiseSuppressionMode: AudioNoiseSuppressionMode = .native {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
            if oldValue != noiseSuppressionMode {
                audioQueue.async { [weak self] in
                    self?.rnNoiseFallbackReason = nil
                }
                if status == .running {
                    recreateAudioGraphAfterRouteChange()
                }
            }
        }
    }
    @Published private(set) var noiseSuppressionStatus: AudioNoiseSuppressionStatus = .off
    @Published var eqGainsDb: [Float] = Array(repeating: 0, count: 10) {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
        }
    }
    @Published var noiseGateEnabled = false {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
        }
    }
    @Published var compressorEnabled = false {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
        }
    }
    @Published private(set) var eqPresetNames: [String] = []
    @Published var eqPresetName = "Flat"
    @Published var masterDuckingEnabled = true {
        didSet {
            persistAudioSettings()
            scheduleProcessingSettingsUpdate()
            if status == .interrupted {
                audioQueue.async { [weak self] in
                    guard let self else { return }
                    self.interruptionDuckGain = self.processingState.masterDuckingEnabled ? 0.35 : 1
                }
            }
        }
    }
    @Published private(set) var selectedInputType = "Built-in microphone"
    @Published private(set) var remotePacketDrops: [UUID: UInt64] = [:]
    @Published private(set) var localProcessingDrops: UInt64 = 0

    let sharedProgramOutput = SharedProgramAudioOutput()
    var onAudioAnalysis: ((Float, [Float], [Float]) -> Void)?
    var onProductionAudioCaptureBegan: (() -> Void)?
    var onProductionAudioSamples: (([Float], Double) -> Void)?
    var onProductionAudioCaptureEnded: (() -> Void)?

    private let audioEngine = AVAudioEngine()
    private let mixerNode = AVAudioMixerNode()
    private let monitorPlayer = AVAudioPlayerNode()
    private let monitorFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 48_000,
        channels: 2,
        interleaved: false
    )
    private let audioQueue = DispatchQueue(
        label: "com.masterswitcher.master-production-audio",
        qos: .userInitiated
    )
    private let settingsQueue = DispatchQueue(
        label: "com.masterswitcher.master-production-audio-settings",
        qos: .utility
    )
    private let pendingAudioBlocksLock = NSLock()
    private var pendingAudioBlocks = 0
    private var rnNoiseCaptureDropCount = 0
    private var rnNoiseFallbackRequested = false
    private var rnNoiseActiveForBackpressure = false
    private var totalLocalProcessingDrops: UInt64 = 0
    private var lastLocalDropReportNanoseconds: UInt64 = 0
    private let localEffectsProcessor = AudioEffectsProcessor()
    private var remoteEffectsProcessors: [UUID: AudioEffectsProcessor] = [:]
    private let masterEffectsProcessor = AudioEffectsProcessor()
    private let inputResampler = AudioInputResampler()
    private var rnNoiseProcessor: RNNoiseProcessor?
    private var rnNoiseFallbackReason: String?
    private var processingState = AudioProcessingState()
    private let runningLock = NSLock()
    private var running = false
    private var settingsLoaded = false
    private var rawPresets: [String: [Float]] = [:]
    private var interruptionDuckGain: Float = 1
    private var preferredInputUID: String?
    private var mixerAttached = false
    private var mixerConnected = false
    private var monitorPlayerAttached = false
    private var isMonitorAudioEnabled = false
    private var voiceProcessingEnabled = false
    private var lastInputRouteSignature = ""
    private var routeObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var remoteSynchronizers: [UUID: RemoteAudioSynchronizer] = [:]
    private var reportedRemoteDrops: [UUID: UInt64] = [:]
    private var localChannelID = UUID()
    private let audioSettingsURL: URL

    override init() {
        let documents = FileManager.default.urls(for: .documentDirectory,
                                                 in: .userDomainMask)[0]
        audioSettingsURL = documents.appendingPathComponent(
            "SMStudio/audio-settings.json"
        )
        super.init()
        channels = [
            MasterAudioChannel(id: localChannelID, name: "Local microphone")
        ]
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleRouteChange(notification)
        }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleInterruption(notification)
        }
        loadAudioSettings()
        processingState = AudioProcessingState(
            channels: Dictionary(uniqueKeysWithValues: channels.map { ($0.id, $0) }),
            masterVolume: masterVolume,
            masterMuted: masterMuted,
            limiterEnabled: limiterEnabled,
            noiseGateEnabled: noiseGateEnabled,
            compressorEnabled: compressorEnabled,
            noiseReductionEnabled: noiseReductionEnabled,
            noiseSuppressionMode: noiseSuppressionMode,
            masterDuckingEnabled: masterDuckingEnabled,
            eqGainsDb: eqGainsDb,
            preferredInputUID: preferredInputUID,
            preferredInputSampleRate: preferredInputSampleRate.sampleRate,
            speakerOutputOverride: speakerOutputOverride
        )
    }

    deinit {
        if let routeObserver { NotificationCenter.default.removeObserver(routeObserver) }
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        audioEngine.inputNode.removeTap(onBus: 0)
        monitorPlayer.stop()
        audioEngine.stop()
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    func start() {
        guard !isAudioRunning, status != .requestingPermission else { return }
        status = .requestingPermission
        audioQueue.async { [weak self] in
            self?.rnNoiseFallbackReason = nil
        }
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            guard let self else { return }
            if !granted {
                DispatchQueue.main.async {
                    self.status = .failed
                    self.errorMessage = "Microphone permission was denied."
                }
                return
            }
            self.configureAndStart()
        }
    }

    func stop() {
        setAudioRunning(false)
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.onProductionAudioCaptureEnded?()
            self.audioEngine.inputNode.removeTap(onBus: 0)
            self.monitorPlayer.stop()
            self.audioEngine.stop()
            self.inputResampler.reset()
            self.localEffectsProcessor.reset()
            self.remoteEffectsProcessors.values.forEach { $0.reset() }
            self.remoteEffectsProcessors.removeAll()
            self.masterEffectsProcessor.reset()
            self.rnNoiseProcessor = nil
            self.rnNoiseFallbackReason = nil
            self.setRNNoiseActiveForBackpressure(false)
            let disconnectedIDs = Array(self.remoteSynchronizers.keys)
            for id in disconnectedIDs {
                if var channel = self.processingState.channels[id] {
                    channel.isConnected = false
                    self.processingState.channels[id] = channel
                }
            }
            let disconnectedChannels = disconnectedIDs.compactMap {
                self.processingState.channels[$0]
            }
            self.remoteSynchronizers.values.forEach { $0.reset() }
            self.remoteSynchronizers.removeAll()
            self.reportedRemoteDrops.removeAll()
            DispatchQueue.main.async {
                for channel in disconnectedChannels {
                    if let index = self.channels.firstIndex(where: { $0.id == channel.id }) {
                        self.channels[index] = channel
                    }
                }
                self.persistAudioSettings()
            }
            self.sharedProgramOutput.reset()
            do {
                try AVAudioSession.sharedInstance().setActive(
                    false,
                    options: .notifyOthersOnDeactivation
                )
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to deactivate the audio session: \(error.localizedDescription)"
                }
            }
        }
        DispatchQueue.main.async {
            self.status = .stopped
            self.errorMessage = nil
            self.remotePacketDrops.removeAll()
            self.noiseSuppressionStatus = .off
        }
    }

    func selectInput(uid: String) {
        guard let input = availableInputs.first(where: { $0.uid == uid }) else {
            errorMessage = "The selected audio input is no longer available."
            return
        }
        do {
            try AVAudioSession.sharedInstance().setPreferredInput(input)
            preferredInputUID = uid
            audioQueue.async { [weak self] in
                self?.processingState.preferredInputUID = uid
            }
            selectedInputUID = uid
            selectedInputName = input.portName
            selectedInputType = String(describing: input.portType)
            persistAudioSettings()
        } catch {
            errorMessage = "Unable to select \(input.portName): \(error.localizedDescription)"
        }
    }

    func preferAutomaticInput() {
        preferredInputUID = nil
        audioQueue.async { [weak self] in
            self?.processingState.preferredInputUID = nil
        }
        selectPreferredInput(from: availableInputs, preferredUID: nil)
        persistAudioSettings()
    }

    func setSpeakerOutputOverride(_ enabled: Bool) {
        do {
            if isAudioRunning {
                try AVAudioSession.sharedInstance().overrideOutputAudioPort(
                    enabled ? .speaker : .none
                )
            }
            speakerOutputOverride = enabled
            audioQueue.async { [weak self] in
                self?.processingState.speakerOutputOverride = enabled
            }
            persistAudioSettings()
        } catch {
            errorMessage = "Unable to change the audio output route: \(error.localizedDescription)"
        }
    }

    func setMonitorAudioEnabled(_ enabled: Bool) {
        monitorAudioEnabled = enabled
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.isMonitorAudioEnabled = enabled
            if !enabled {
                self.monitorPlayer.stop()
            } else if self.audioEngine.isRunning && !self.monitorPlayer.isPlaying {
                self.monitorPlayer.play()
            }
        }
    }

    func updateChannel(id: UUID, volume: Float? = nil, gain: Float? = nil,
                       muted: Bool? = nil, solo: Bool? = nil) {
        audioQueue.async { [weak self] in
            guard let self, var channel = self.processingState.channels[id] else { return }
            if let volume { channel.volume = min(max(volume, 0), 2) }
            if let gain { channel.gain = min(max(gain, 0), 8) }
            if let muted { channel.muted = muted }
            if let solo { channel.solo = solo }
            self.processingState.channels[id] = channel
            DispatchQueue.main.async {
                guard let index = self.channels.firstIndex(where: { $0.id == id }) else { return }
                self.channels[index] = channel
                self.persistAudioSettings()
            }
        }
    }

    func updateChannelEffects(id: UUID, effects: AudioChannelEffects) {
        guard effects.isValid,
              let index = channels.firstIndex(where: { $0.id == id }) else {
            errorMessage = "The channel effects settings are invalid."
            return
        }
        channels[index].effects = effects
        persistAudioSettings()
        audioQueue.async { [weak self] in
            guard let self, var channel = self.processingState.channels[id] else { return }
            channel.effects = effects
            self.processingState.channels[id] = channel
        }
    }

    func updateChannelEffects(
        id: UUID,
        update: (inout AudioChannelEffects) -> Void
    ) {
        guard let channel = channels.first(where: { $0.id == id }) else {
            errorMessage = "The audio channel is no longer available."
            return
        }
        var effects = channel.effects
        update(&effects)
        updateChannelEffects(id: id, effects: effects)
    }

    func saveEQPreset(name: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= 80,
              eqGainsDb.count == 10,
              eqGainsDb.allSatisfy({ $0.isFinite && $0 >= -12 && $0 <= 12 }) else {
            errorMessage = "The EQ preset name or gains are invalid."
            return
        }
        rawPresets[cleaned] = eqGainsDb
        saveRawPresets(rawPresets)
        eqPresetName = cleaned
        eqPresetNames = rawPresets.keys.sorted()
        errorMessage = nil
    }

    func loadEQPreset(name: String) {
        guard let gains = rawPresets[name],
              gains.count == 10,
              gains.allSatisfy({ $0.isFinite && (-12...12).contains($0) }) else {
            errorMessage = "The EQ preset could not be loaded."
            return
        }
        eqGainsDb = gains
        eqPresetName = name
        errorMessage = nil
    }

    func deleteEQPreset(name: String) {
        rawPresets.removeValue(forKey: name)
        saveRawPresets(rawPresets)
        eqPresetNames = rawPresets.keys.sorted()
    }

    func offerRemoteAudio(id: UUID, pcm: Data, presentationTimeUs: UInt64) {
        audioQueue.async { [weak self] in
            guard let self else { return }
            let synchronizer = self.remoteSynchronizers[id]
                ?? RemoteAudioSynchronizer()
            let wasConnected = self.processingState.channels[id]?.isConnected ?? false
            if self.remoteSynchronizers[id] == nil {
                self.remoteSynchronizers[id] = synchronizer
            }
            var channel = self.processingState.channels[id] ?? MasterAudioChannel(
                id: id,
                name: "Remote camera \(id.uuidString.prefix(8))",
                isConnected: true
            )
            channel.isConnected = true
            self.processingState.channels[id] = channel
            if !wasConnected {
                DispatchQueue.main.async {
                    if let index = self.channels.firstIndex(where: { $0.id == id }) {
                        self.channels[index] = channel
                    } else {
                        self.channels.append(channel)
                    }
                    self.persistAudioSettings()
                }
            }
            _ = synchronizer.offer(pcm: pcm, presentationTimeUs: presentationTimeUs)
            self.publishRemoteDropCount(id: id, synchronizer: synchronizer)
        }
    }

    func removeRemoteAudio(id: UUID) {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.remoteSynchronizers[id]?.reset()
            self.remoteSynchronizers.removeValue(forKey: id)
            self.reportedRemoteDrops.removeValue(forKey: id)
            self.remoteEffectsProcessors[id]?.reset()
            self.remoteEffectsProcessors.removeValue(forKey: id)
            if var channel = self.processingState.channels[id] {
                channel.isConnected = false
                self.processingState.channels[id] = channel
                DispatchQueue.main.async {
                    if let index = self.channels.firstIndex(where: { $0.id == id }) {
                        self.channels[index] = channel
                        self.persistAudioSettings()
                    }
                    self.remotePacketDrops.removeValue(forKey: id)
                }
            }
        }
    }

    private func configureAndStart() {
        audioQueue.async { [weak self] in
            guard let self else { return }
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(
                    .playAndRecord,
                    mode: .videoChat,
                    options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
                )
                try session.setPreferredSampleRate(
                    self.processingState.preferredInputSampleRate
                )
                try session.setPreferredIOBufferDuration(10 / 1_000)
                try session.setActive(true, options: [])
                if self.processingState.speakerOutputOverride {
                    try session.overrideOutputAudioPort(.speaker)
                }
                self.inputResampler.reset()
                self.localEffectsProcessor.reset()
                self.remoteEffectsProcessors.values.forEach { $0.reset() }
                self.masterEffectsProcessor.reset()
                let inputs = session.availableInputs ?? []
                DispatchQueue.main.async {
                    self.availableInputs = inputs
                }
                self.selectPreferredInput(
                    from: inputs,
                    preferredUID: self.processingState.preferredInputUID
                )

                let input = self.audioEngine.inputNode
                let format = input.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else {
                    if session.currentRoute.inputs.isEmpty {
                        self.setAudioRunning(true)
                        self.rnNoiseProcessor = nil
                        self.setRNNoiseActiveForBackpressure(false)
                        DispatchQueue.main.async {
                            self.status = .waitingForRoute
                            self.noiseSuppressionStatus = .waitingForInput
                            self.errorMessage = nil
                            self.selectedInputName = "No input"
                            self.selectedInputFormat = "Format unavailable"
                            self.activeOutputName = session.currentRoute.outputs
                                .map(\.portName)
                                .joined(separator: ", ")
                        }
                        return
                    }
                    throw NSError(domain: "MasterAudio", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "No microphone input is available."])
                }
                let suppression = try self.configureNoiseSuppression(input)
                if !self.mixerAttached {
                    self.audioEngine.attach(self.mixerNode)
                    self.mixerAttached = true
                }
                self.mixerNode.outputVolume = 0
                self.audioEngine.disconnectNodeOutput(input)
                self.audioEngine.connect(input, to: self.mixerNode, format: format)
                if !self.mixerConnected {
                    self.audioEngine.connect(
                        self.mixerNode,
                        to: self.audioEngine.mainMixerNode,
                        format: nil
                    )
                    self.mixerConnected = true
                }
                if !self.monitorPlayerAttached, let monitorFormat = self.monitorFormat {
                    self.audioEngine.attach(self.monitorPlayer)
                    self.audioEngine.connect(
                        self.monitorPlayer,
                        to: self.audioEngine.mainMixerNode,
                        format: monitorFormat
                    )
                    self.monitorPlayerAttached = true
                }
                input.installTap(onBus: 0, bufferSize: 480, format: format) { [weak self] buffer, time in
                    self?.processLocalMicrophoneBuffer(buffer)
                }
                try self.audioEngine.start()
                if self.isMonitorAudioEnabled, !self.monitorPlayer.isPlaying {
                    self.monitorPlayer.play()
                }
                self.setAudioRunning(true)
                self.interruptionDuckGain = 1
                self.onProductionAudioCaptureBegan?()

                DispatchQueue.main.async {
                    self.availableInputs = session.availableInputs ?? []
                    self.selectedInputName = session.currentRoute.inputs.first?.portName ?? "Built-in microphone"
                    self.activeOutputName = session.currentRoute.outputs
                        .map(\.portName)
                        .joined(separator: ", ")
                    self.lastInputRouteSignature = self.inputRouteSignature(session)
                    self.status = .running
                    self.noiseSuppressionStatus = suppression.status
                    self.errorMessage = suppression.warning
                }
            } catch {
                self.failAudioStart(error)
            }
        }
    }

    private func configureNoiseSuppression(
        _ input: AVAudioInputNode
    ) throws -> (status: AudioNoiseSuppressionStatus, warning: String?) {
        rnNoiseProcessor = nil
        setRNNoiseActiveForBackpressure(false)

        guard processingState.noiseReductionEnabled else {
            let warning = try configureVoiceProcessing(input, enabled: false, force: true)
            return (.off, warning)
        }

        guard processingState.noiseSuppressionMode == .rnnoise else {
            let warning = try configureVoiceProcessing(input, enabled: true, force: true)
            if let warning {
                return (.unavailable(warning), warning)
            }
            return (.nativeEnabled, nil)
        }

        if let rnNoiseFallbackReason {
            return try nativeNoiseSuppressionFallback(
                input,
                reason: rnNoiseFallbackReason
            )
        }

        let processor: RNNoiseProcessor
        do {
            processor = try RNNoiseProcessor()
        } catch {
            return try nativeNoiseSuppressionFallback(
                input,
                reason: "RNNoise could not initialize; using iOS voice processing. \(error.localizedDescription)"
            )
        }
        do {
            _ = try configureVoiceProcessing(input, enabled: false, force: true)
        } catch {
            return try nativeNoiseSuppressionFallback(
                input,
                reason: "iOS voice processing could not be disabled for RNNoise; using iOS voice processing. \(error.localizedDescription)"
            )
        }
        rnNoiseProcessor = processor
        setRNNoiseActiveForBackpressure(true)
        return (.rnnoiseEnabled, nil)
    }

    private func nativeNoiseSuppressionFallback(
        _ input: AVAudioInputNode,
        reason: String
    ) throws -> (status: AudioNoiseSuppressionStatus, warning: String?) {
        rnNoiseFallbackReason = reason
        let warning = try configureVoiceProcessing(input, enabled: true, force: true)
        guard let warning else {
            return (.fallback(reason), reason)
        }
        let detail = "\(reason) Native fallback is unavailable: \(warning)"
        return (.unavailable(detail), detail)
    }

    private func failAudioStart(_ error: Error) {
        setAudioRunning(false)
        onProductionAudioCaptureEnded?()
        audioEngine.inputNode.removeTap(onBus: 0)
        monitorPlayer.stop()
        audioEngine.stop()
        rnNoiseProcessor = nil
        setRNNoiseActiveForBackpressure(false)
        let session = AVAudioSession.sharedInstance()
        let cleanupMessage: String?
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
            cleanupMessage = nil
        } catch {
            cleanupMessage = " Audio-session cleanup also failed: \(error.localizedDescription)"
        }
        DispatchQueue.main.async {
            self.status = .failed
            self.noiseSuppressionStatus = .off
            self.errorMessage = error.localizedDescription + (cleanupMessage ?? "")
        }
    }

    private func processLocalMicrophoneBuffer(_ buffer: AVAudioPCMBuffer) {
        guard isAudioRunning,
              let channelData = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        guard frames > 0, buffer.format.channelCount > 0 else { return }
        pendingAudioBlocksLock.lock()
        guard pendingAudioBlocks < 2 else {
            totalLocalProcessingDrops &+= 1
            if rnNoiseActiveForBackpressure {
                rnNoiseCaptureDropCount += 1
            }
            let shouldFallbackToNative = rnNoiseActiveForBackpressure
                && rnNoiseCaptureDropCount >= 3
                && !rnNoiseFallbackRequested
            if shouldFallbackToNative {
                rnNoiseFallbackRequested = true
            }
            let now = DispatchTime.now().uptimeNanoseconds
            let reportDrops = lastLocalDropReportNanoseconds == 0
                || now - lastLocalDropReportNanoseconds >= 1_000_000_000
            if reportDrops {
                lastLocalDropReportNanoseconds = now
            }
            let droppedCount = totalLocalProcessingDrops
            pendingAudioBlocksLock.unlock()
            if reportDrops {
                DispatchQueue.main.async {
                    self.localProcessingDrops = droppedCount
                }
            }
            if shouldFallbackToNative {
                audioQueue.async { [weak self] in
                    self?.fallBackToNativeNoiseSuppression(
                        reason: "RNNoise could not keep up with live capture; switched to iOS voice processing."
                    )
                }
            }
            return
        }
        pendingAudioBlocks += 1
        pendingAudioBlocksLock.unlock()
        let channelCount = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0, count: frames)
        for frame in 0..<frames {
            var sum: Float = 0
            for channel in 0..<channelCount {
                sum += channelData[channel][frame]
            }
            mono[frame] = sum / Float(max(channelCount, 1))
        }
        let inputSampleRate = buffer.format.sampleRate

        audioQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.pendingAudioBlocksLock.lock()
                self.pendingAudioBlocks -= 1
                self.pendingAudioBlocksLock.unlock()
            }
            guard self.isAudioRunning else { return }
            do {
                let blocks = try self.inputResampler.append(
                    mono,
                    sampleRate: inputSampleRate
                )
                blocks.forEach { self.processLocalAudioBlock($0) }
            } catch {
                self.setAudioRunning(false)
                self.onProductionAudioCaptureEnded?()
                self.audioEngine.inputNode.removeTap(onBus: 0)
                self.monitorPlayer.stop()
                self.audioEngine.stop()
                DispatchQueue.main.async {
                    self.status = .failed
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func processLocalAudioBlock(_ mono: [Float]) {
        guard mono.count == 480 else { return }
        let state = processingState
        var processedMono = mono
        if state.noiseReductionEnabled,
           state.noiseSuppressionMode == .rnnoise,
           rnNoiseFallbackReason == nil,
           let rnNoiseProcessor {
            if !rnNoiseProcessor.process(&processedMono) {
                fallBackToNativeNoiseSuppression(
                    reason: "RNNoise processing failed; switched to iOS voice processing."
                )
            }
        }
        var localProgram = [Float](repeating: 0, count: 480 * 2)
        let soloActive = state.channels.values.contains {
            $0.isConnected && $0.solo && !$0.muted
        }
        let localChannel = state.channels[localChannelID]
        let includeLocal = !soloActive || (localChannel?.solo == true)
        for frame in 0..<480 {
            let local: Float
            if let localChannel, !localChannel.muted, includeLocal {
                local = processedMono[frame] * localChannel.gain * localChannel.volume
            } else {
                local = 0
            }
            localProgram[frame * 2] = local
            localProgram[frame * 2 + 1] = local
        }
        localEffectsProcessor.process(
            &localProgram,
            settings: localChannel?.effects ?? AudioChannelEffects(),
            sampleRate: 48_000
        )

        var program = localProgram
        for (id, synchronizer) in remoteSynchronizers {
            guard let remoteSettings = state.channels[id] else { continue }
            var remote = synchronizer.read480Frames()
            publishRemoteDropCount(id: id, synchronizer: synchronizer)
            let includeRemote = !soloActive || remoteSettings.solo
            for index in remote.indices {
                if !includeRemote || remoteSettings.muted {
                    remote[index] = 0
                } else {
                    remote[index] *= remoteSettings.gain * remoteSettings.volume
                }
            }
            let processor = remoteEffectsProcessors[id] ?? AudioEffectsProcessor()
            remoteEffectsProcessors[id] = processor
            processor.process(
                &remote,
                settings: remoteSettings.effects,
                sampleRate: 48_000
            )
            for index in program.indices {
                program[index] += remote[index]
            }
        }

        var masterEffects = AudioChannelEffects()
        masterEffects.graphicEqGainsDb = state.eqGainsDb
        masterEffects.noiseGateEnabled = state.noiseGateEnabled
        masterEffects.compressorEnabled = state.compressorEnabled
        masterEffectsProcessor.process(
            &program,
            settings: masterEffects,
            sampleRate: 48_000
        )

        let masterGain = state.masterMuted
            ? 0
            : state.masterVolume * interruptionDuckGain
        var peak: Float = 0
        var rmsSum: Double = 0
        for index in program.indices {
            var sample = program[index] * masterGain
            if state.limiterEnabled {
                sample = max(-0.98, min(0.98, sample))
            }
            program[index] = sample
            peak = max(peak, abs(sample))
            rmsSum += Double(sample * sample)
        }
        if isMonitorAudioEnabled {
            enqueueMonitorBuffer(program)
        }
        if let onProductionAudioSamples {
            var monoProgram = [Float](repeating: 0, count: 480)
            for frame in 0..<480 {
                monoProgram[frame] = (program[frame * 2] + program[frame * 2 + 1]) * 0.5
            }
            onProductionAudioSamples(monoProgram, 48_000)
        }
        let meter = MasterAudioMeter(
            peak: peak,
            rms: Float(sqrt(rmsSum / Double(program.count)))
        )
        let waveform = Self.makeWaveform(from: program)
        let frequencyBands = Self.makeFrequencyBands(from: program)
        onAudioAnalysis?(meter.rms, frequencyBands, waveform)
        DispatchQueue.main.async {
            self.programMeter = meter
        }
        sharedProgramOutput.publish(program)
    }

    private func enqueueMonitorBuffer(_ stereoSamples: [Float]) {
        guard let format = monitorFormat,
              stereoSamples.count == 960,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480),
              let left = buffer.floatChannelData?[0],
              let right = buffer.floatChannelData?[1] else { return }
        buffer.frameLength = 480
        for frame in 0..<480 {
            left[frame] = stereoSamples[frame * 2]
            right[frame] = stereoSamples[frame * 2 + 1]
        }
        if !monitorPlayer.isPlaying {
            monitorPlayer.play()
        }
        monitorPlayer.scheduleBuffer(buffer, completionHandler: nil)
    }

    private static func makeWaveform(from stereoSamples: [Float]) -> [Float] {
        let frameCount = stereoSamples.count / 2
        let bucketCount = 64
        return (0..<bucketCount).map { bucket in
            let start = bucket * frameCount / bucketCount
            let end = max(start + 1, (bucket + 1) * frameCount / bucketCount)
            var sum: Float = 0
            for frame in start..<min(end, frameCount) {
                sum += (stereoSamples[frame * 2] + stereoSamples[frame * 2 + 1]) * 0.5
            }
            return sum / Float(max(1, min(end, frameCount) - start))
        }
    }

    private static func makeFrequencyBands(from stereoSamples: [Float]) -> [Float] {
        let centers: [Float] = [60, 120, 250, 500, 1_000, 2_000, 4_000, 8_000, 12_000, 16_000]
        let frameCount = stereoSamples.count / 2
        return centers.map { frequency in
            let coefficient = 2 * cos(2 * Float.pi * frequency / 48_000)
            var previous: Float = 0
            var beforePrevious: Float = 0
            for frame in 0..<frameCount {
                let sample = (stereoSamples[frame * 2] + stereoSamples[frame * 2 + 1]) * 0.5
                let current = sample + coefficient * previous - beforePrevious
                beforePrevious = previous
                previous = current
            }
            let power = max(
                0,
                previous * previous + beforePrevious * beforePrevious
                    - coefficient * previous * beforePrevious
            )
            return min(1, sqrt(power) / Float(max(frameCount, 1)) * 4)
        }
    }

    private func setRNNoiseActiveForBackpressure(_ active: Bool) {
        pendingAudioBlocksLock.lock()
        rnNoiseActiveForBackpressure = active
        rnNoiseCaptureDropCount = 0
        rnNoiseFallbackRequested = false
        pendingAudioBlocksLock.unlock()
    }

    private func fallBackToNativeNoiseSuppression(reason: String) {
        guard processingState.noiseReductionEnabled,
              processingState.noiseSuppressionMode == .rnnoise,
              rnNoiseProcessor != nil else {
            setRNNoiseActiveForBackpressure(false)
            return
        }
        rnNoiseFallbackReason = reason
        rnNoiseProcessor = nil
        setRNNoiseActiveForBackpressure(false)
        DispatchQueue.main.async {
            self.noiseSuppressionStatus = .fallback(reason)
        }
        recreateAudioGraphAfterRouteChange()
    }

    private func loadAudioSettings() {
        guard FileManager.default.fileExists(atPath: audioSettingsURL.path) else {
            eqPresetNames = ["Flat"]
            settingsLoaded = true
            return
        }
        guard let data = try? Data(contentsOf: audioSettingsURL),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            eqPresetNames = ["Flat"]
            eqGainsDb = Array(repeating: 0, count: 10)
            errorMessage = "Saved audio settings could not be read; default settings are active."
            settingsLoaded = true
            return
        }
        if let gains = object["eq"] as? [NSNumber],
           gains.count == 10,
           gains.allSatisfy({ $0.floatValue.isFinite && (-12...12).contains($0.floatValue) }) {
            eqGainsDb = gains.map(\.floatValue)
        }
        if let name = object["eqPresetName"] as? String {
            eqPresetName = name
        }
        noiseGateEnabled = object["noiseGateEnabled"] as? Bool ?? false
        compressorEnabled = object["compressorEnabled"] as? Bool ?? false
        noiseReductionEnabled = object["noiseReductionEnabled"] as? Bool ?? true
        if let storedMode = object["noiseSuppressionMode"] as? String {
            if let mode = AudioNoiseSuppressionMode(rawValue: storedMode) {
                noiseSuppressionMode = mode
            } else {
                errorMessage = "Saved noise suppression mode is invalid; iOS voice processing is selected."
                noiseSuppressionMode = .native
            }
        }
        limiterEnabled = object["limiterEnabled"] as? Bool ?? true
        masterVolume = min(max(
            (object["masterVolume"] as? NSNumber)?.floatValue ?? 1,
            0
        ), 2)
        masterMuted = object["masterMuted"] as? Bool ?? false
        masterDuckingEnabled = object["masterDuckingEnabled"] as? Bool ?? true
        speakerOutputOverride = object["speakerOutputOverride"] as? Bool ?? false
        preferredInputUID = (object["preferredInputUID"] as? String)
            .flatMap { $0.isEmpty ? nil : $0 }
        if let storedRate = object["preferredInputSampleRate"] as? String,
           let preference = AudioInputSampleRatePreference(rawValue: storedRate) {
            preferredInputSampleRate = preference
        } else if object["preferredInputSampleRate"] != nil {
            errorMessage = "Saved audio sample-rate preference is invalid; 48 kHz is selected."
            preferredInputSampleRate = .hz48000
        }
        if let presets = object["presets"] as? [String: [NSNumber]] {
            rawPresets = presets.compactMapValues { values in
                let gains = values.map(\.floatValue)
                return gains.count == 10
                    && gains.allSatisfy({ $0.isFinite && (-12...12).contains($0) })
                    ? gains
                    : nil
            }
            eqPresetNames = ["Flat"] + rawPresets.keys.sorted()
        } else {
            rawPresets = [:]
            eqPresetNames = ["Flat"]
        }
        if let storedChannels = object["channels"] as? [String: [String: Any]] {
            if let local = storedChannels["local"] ?? storedChannels["Local microphone"] {
                applyStoredChannel(local, to: &channels[0])
            }
            for (key, stored) in storedChannels where key.hasPrefix("remote.") {
                let idString = String(key.dropFirst("remote.".count))
                guard let id = UUID(uuidString: idString) else { continue }
                let name = stored["name"] as? String
                    ?? "Remote camera \(id.uuidString.prefix(8))"
                var channel = MasterAudioChannel(
                    id: id,
                    name: name,
                    isConnected: false
                )
                applyStoredChannel(stored, to: &channel)
                channel.isConnected = false
                channels.append(channel)
            }
        }
        settingsLoaded = true
    }

    private func saveRawPresets(_ presets: [String: [Float]]) {
        let encodedPresets = Dictionary(uniqueKeysWithValues:
            presets.map { ($0.key, $0.value.map(NSNumber.init(value:))) })
        var storedChannels: [String: Any] = [:]
        for channel in channels {
            let key = channel.id == localChannelID
                ? "local"
                : "remote.\(channel.id.uuidString)"
            storedChannels[key] = [
                "name": channel.name,
                "volume": channel.volume,
                "gain": channel.gain,
                "muted": channel.muted,
                "solo": channel.solo,
                "effects": encodeEffects(channel.effects)
            ]
        }
        let object: [String: Any] = [
            "eq": eqGainsDb.map(NSNumber.init(value:)),
            "eqPresetName": eqPresetName,
            "presets": encodedPresets,
            "noiseGateEnabled": noiseGateEnabled,
            "compressorEnabled": compressorEnabled,
            "noiseReductionEnabled": noiseReductionEnabled,
            "noiseSuppressionMode": noiseSuppressionMode.rawValue,
            "limiterEnabled": limiterEnabled,
            "masterVolume": masterVolume,
            "masterMuted": masterMuted,
            "masterDuckingEnabled": masterDuckingEnabled,
            "speakerOutputOverride": speakerOutputOverride,
            "preferredInputUID": preferredInputUID ?? "",
            "preferredInputSampleRate": preferredInputSampleRate.rawValue,
            "channels": storedChannels
        ]
        do {
            let data = try JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys]
            )
            settingsQueue.async { [weak self] in
                guard let self else { return }
                do {
                    try FileManager.default.createDirectory(
                        at: self.audioSettingsURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try data.write(to: self.audioSettingsURL, options: .atomic)
                } catch {
                    DispatchQueue.main.async {
                        self.errorMessage = "Unable to save audio settings: \(error.localizedDescription)"
                    }
                }
            }
        } catch {
            errorMessage = "Unable to encode audio settings: \(error.localizedDescription)"
        }
    }

    private func persistAudioSettings() {
        guard settingsLoaded else { return }
        saveRawPresets(rawPresets)
    }

    private var isAudioRunning: Bool {
        runningLock.lock()
        defer { runningLock.unlock() }
        return running
    }

    private func setAudioRunning(_ value: Bool) {
        runningLock.lock()
        running = value
        runningLock.unlock()
    }

    private func scheduleProcessingSettingsUpdate() {
        guard settingsLoaded else { return }
        let masterVolume = self.masterVolume
        let masterMuted = self.masterMuted
        let limiterEnabled = self.limiterEnabled
        let noiseGateEnabled = self.noiseGateEnabled
        let compressorEnabled = self.compressorEnabled
        let noiseReductionEnabled = self.noiseReductionEnabled
        let noiseSuppressionMode = self.noiseSuppressionMode
        let masterDuckingEnabled = self.masterDuckingEnabled
        let eqGainsDb = self.eqGainsDb
        let preferredInputSampleRate = self.preferredInputSampleRate.sampleRate
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.processingState.masterVolume = masterVolume
            self.processingState.masterMuted = masterMuted
            self.processingState.limiterEnabled = limiterEnabled
            self.processingState.noiseGateEnabled = noiseGateEnabled
            self.processingState.compressorEnabled = compressorEnabled
            self.processingState.noiseReductionEnabled = noiseReductionEnabled
            self.processingState.noiseSuppressionMode = noiseSuppressionMode
            self.processingState.masterDuckingEnabled = masterDuckingEnabled
            self.processingState.eqGainsDb = eqGainsDb
            self.processingState.preferredInputSampleRate = preferredInputSampleRate
        }
    }

    private func encodeEffects(_ effects: AudioChannelEffects) -> [String: Any] {
        [
            "bassGainDb": effects.bassGainDb,
            "midGainDb": effects.midGainDb,
            "trebleGainDb": effects.trebleGainDb,
            "graphicEqGainsDb": effects.graphicEqGainsDb,
            "parametricBands": effects.parametricBands.map {
                [
                    "frequencyHz": $0.frequencyHz,
                    "gainDb": $0.gainDb,
                    "q": $0.q
                ]
            },
            "noiseGateEnabled": effects.noiseGateEnabled,
            "gateThresholdDb": effects.gateThresholdDb,
            "gateFloorDb": effects.gateFloorDb,
            "gateAttackMs": effects.gateAttackMs,
            "gateReleaseMs": effects.gateReleaseMs,
            "compressorEnabled": effects.compressorEnabled,
            "compressorThresholdDb": effects.compressorThresholdDb,
            "compressorRatio": effects.compressorRatio,
            "compressorAttackMs": effects.compressorAttackMs,
            "compressorReleaseMs": effects.compressorReleaseMs
        ]
    }

    private func applyStoredChannel(
        _ stored: [String: Any],
        to channel: inout MasterAudioChannel
    ) {
        channel.volume = min(max(
            (stored["volume"] as? NSNumber)?.floatValue ?? 1,
            0
        ), 2)
        channel.gain = min(max(
            (stored["gain"] as? NSNumber)?.floatValue ?? 1,
            0
        ), 8)
        channel.muted = stored["muted"] as? Bool ?? false
        channel.solo = stored["solo"] as? Bool ?? false
        channel.effects = decodeEffects(stored["effects"])
    }

    private func decodeEffects(_ value: Any?) -> AudioChannelEffects {
        guard let values = value as? [String: Any] else { return AudioChannelEffects() }
        var effects = AudioChannelEffects()
        effects.bassGainDb = (values["bassGainDb"] as? NSNumber)?.floatValue ?? 0
        effects.midGainDb = (values["midGainDb"] as? NSNumber)?.floatValue ?? 0
        effects.trebleGainDb = (values["trebleGainDb"] as? NSNumber)?.floatValue ?? 0
        if let gains = values["graphicEqGainsDb"] as? [NSNumber] {
            effects.graphicEqGainsDb = gains.map(\.floatValue)
        }
        if let bands = values["parametricBands"] as? [[String: Any]] {
            effects.parametricBands = bands.map {
                AudioParametricEqBand(
                    frequencyHz: ($0["frequencyHz"] as? NSNumber)?.floatValue ?? 1_000,
                    gainDb: ($0["gainDb"] as? NSNumber)?.floatValue ?? 0,
                    q: ($0["q"] as? NSNumber)?.floatValue ?? 1
                )
            }
        }
        effects.noiseGateEnabled = values["noiseGateEnabled"] as? Bool ?? false
        effects.gateThresholdDb = (values["gateThresholdDb"] as? NSNumber)?.floatValue ?? effects.gateThresholdDb
        effects.gateFloorDb = (values["gateFloorDb"] as? NSNumber)?.floatValue ?? effects.gateFloorDb
        effects.gateAttackMs = (values["gateAttackMs"] as? NSNumber)?.floatValue ?? effects.gateAttackMs
        effects.gateReleaseMs = (values["gateReleaseMs"] as? NSNumber)?.floatValue ?? effects.gateReleaseMs
        effects.compressorEnabled = values["compressorEnabled"] as? Bool ?? false
        effects.compressorThresholdDb = (values["compressorThresholdDb"] as? NSNumber)?.floatValue ?? effects.compressorThresholdDb
        effects.compressorRatio = (values["compressorRatio"] as? NSNumber)?.floatValue ?? effects.compressorRatio
        effects.compressorAttackMs = (values["compressorAttackMs"] as? NSNumber)?.floatValue ?? effects.compressorAttackMs
        effects.compressorReleaseMs = (values["compressorReleaseMs"] as? NSNumber)?.floatValue ?? effects.compressorReleaseMs
        return effects.isValid ? effects : AudioChannelEffects()
    }

    private func handleRouteChange(_ notification: Notification) {
        guard isAudioRunning else { return }
        let session = AVAudioSession.sharedInstance()
        let inputs = session.availableInputs ?? []
        availableInputs = inputs
        let requestedInputUID = selectPreferredInput(
            from: inputs,
            preferredUID: preferredInputUID
        )
        let currentInput = session.currentRoute.inputs.first
        selectedInputName = currentInput?.portName ?? "No input"
        selectedInputUID = currentInput?.uid
        selectedInputFormat = inputFormatDescription(session)
        activeOutputName = session.currentRoute.outputs
            .map(\.portName)
            .joined(separator: ", ")
        let currentSignature = inputRouteSignature(session)
        let inputRouteChanged = currentSignature != lastInputRouteSignature
        lastInputRouteSignature = currentSignature
        if session.currentRoute.inputs.isEmpty {
            status = .waitingForRoute
        } else if status == .waitingForRoute {
            configureAndStart()
            return
        } else if let requestedInputUID, currentInput?.uid != requestedInputUID {
            return
        } else if inputRouteChanged {
            recreateAudioGraphAfterRouteChange()
        }
    }

    private func inputRouteSignature(_ session: AVAudioSession) -> String {
        let inputUID = session.currentRoute.inputs.first?.uid ?? ""
        let format = audioEngine.inputNode.outputFormat(forBus: 0)
        return "\(inputUID)|\(format.sampleRate)|\(format.channelCount)"
    }

    private func inputFormatDescription(_ session: AVAudioSession) -> String {
        let format = audioEngine.inputNode.outputFormat(forBus: 0)
        let sampleRate = format.sampleRate > 0 ? format.sampleRate : session.sampleRate
        let channelCount = format.channelCount > 0
            ? Int(format.channelCount)
            : session.currentRoute.inputs.reduce(0) {
                $0 + Int($1.channels?.count ?? 0)
            }
        return String(
            format: "%.0f Hz, %d channel(s)",
            sampleRate,
            channelCount
        )
    }

    private func publishRemoteDropCount(
        id: UUID,
        synchronizer: RemoteAudioSynchronizer
    ) {
        let count = synchronizer.droppedPackets
        guard reportedRemoteDrops[id] != count else { return }
        reportedRemoteDrops[id] = count
        DispatchQueue.main.async {
            self.remotePacketDrops[id] = count
        }
    }

    private func configureVoiceProcessing(
        _ input: AVAudioInputNode,
        enabled: Bool,
        force: Bool
    ) throws -> String? {
        guard enabled || voiceProcessingEnabled else { return nil }
        guard force || enabled != voiceProcessingEnabled else { return nil }
        if #available(iOS 13.0, *) {
            do {
                try input.setVoiceProcessingEnabled(enabled)
                voiceProcessingEnabled = enabled
                return nil
            } catch {
                guard enabled else { throw error }
                do {
                    try input.setVoiceProcessingEnabled(false)
                    voiceProcessingEnabled = false
                } catch {
                    throw NSError(
                        domain: "MasterAudio",
                        code: 3,
                        userInfo: [
                            NSLocalizedDescriptionKey:
                                "Apple voice processing failed and the unprocessed input could not be restored."
                        ]
                    )
                }
                return "Apple voice processing is unavailable; audio continues without suppression. \(error.localizedDescription)"
            }
        }
        if enabled {
            return "Apple voice processing is unavailable on this iOS version."
        }
        return nil
    }

    @discardableResult
    private func selectPreferredInput(
        from inputs: [AVAudioSessionPortDescription],
        preferredUID: String?
    ) -> String? {
        guard let preferred = preferredUID.flatMap({ uid in
            inputs.first(where: { $0.uid == uid })
        }) ?? inputs.sorted(by: Self.routePriority).first else { return nil }
        do {
            let session = AVAudioSession.sharedInstance()
            let activeUID = session.currentRoute.inputs.first?.uid
            if activeUID != preferred.uid {
                try session.setPreferredInput(preferred)
            }
            DispatchQueue.main.async {
                self.selectedInputName = preferred.portName
                self.selectedInputUID = preferred.uid
                self.selectedInputType = String(describing: preferred.portType)
                self.selectedInputFormat = self.inputFormatDescription(session)
            }
            return preferred.uid
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "Unable to select the preferred microphone route: \(error.localizedDescription)"
            }
            return nil
        }
    }

    private static func routePriority(
        _ left: AVAudioSessionPortDescription,
        _ right: AVAudioSessionPortDescription
    ) -> Bool {
        let priority: [AVAudioSession.Port: Int] = [
            .usbAudio: 0,
            .headsetMic: 1,
            .bluetoothHFP: 2,
            .builtInMic: 3
        ]
        return (priority[left.portType] ?? 100) < (priority[right.portType] ?? 100)
    }

    private func recreateAudioGraphAfterRouteChange() {
        audioQueue.async { [weak self] in
            guard let self, self.isAudioRunning else { return }
            let input = self.audioEngine.inputNode
            input.removeTap(onBus: 0)
            self.audioEngine.stop()
            self.inputResampler.reset()
            self.localEffectsProcessor.reset()
            self.remoteEffectsProcessors.values.forEach { $0.reset() }
            self.masterEffectsProcessor.reset()
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setPreferredSampleRate(
                    self.processingState.preferredInputSampleRate
                )
                try session.setPreferredIOBufferDuration(10 / 1_000)
                try session.setActive(true)
                if self.processingState.speakerOutputOverride {
                    try session.overrideOutputAudioPort(.speaker)
                }
                let format = input.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else {
                    throw NSError(
                        domain: "MasterAudio",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "The selected route has no usable input format."]
                    )
                }
                let suppression = try self.configureNoiseSuppression(input)
                self.audioEngine.disconnectNodeOutput(input)
                self.audioEngine.connect(input, to: self.mixerNode, format: format)
                input.installTap(onBus: 0, bufferSize: 480, format: format) { [weak self] buffer, _ in
                    self?.processLocalMicrophoneBuffer(buffer)
                }
                try self.audioEngine.start()
                DispatchQueue.main.async {
                    self.activeOutputName = session.currentRoute.outputs
                        .map(\.portName)
                        .joined(separator: ", ")
                    self.lastInputRouteSignature = self.inputRouteSignature(session)
                    self.status = .running
                    self.noiseSuppressionStatus = suppression.status
                    self.errorMessage = suppression.warning
                }
            } catch {
                self.failAudioStart(error)
            }
        }
    }

    private func handleInterruption(_ notification: Notification) {
        guard let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: value) else { return }
        if type == .began {
            status = .interrupted
            audioQueue.async { [weak self] in
                guard let self else { return }
                self.setAudioRunning(false)
                self.onProductionAudioCaptureEnded?()
                self.audioEngine.stop()
                self.audioEngine.inputNode.removeTap(onBus: 0)
                self.inputResampler.reset()
                self.interruptionDuckGain = self.processingState.masterDuckingEnabled ? 0.35 : 1
            }
        } else {
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                .contains(.shouldResume)
            guard shouldResume else { return }
            configureAndStart()
        }
    }
}
