import XCTest
@testable import SMStudio

final class MasterProductionAudioTests: XCTestCase {
    func testRemoteAudioPacketFixture() throws {
        var message = Data()
        message.appendLittleEndian(UInt32(0x4d434155))
        message.append(2)
        message.appendLittleEndian(UInt64(123456))
        message.append(Data(repeating: 0, count: 3840))

        let audio = try SRTMediaProtocol.parseRemoteAudio(message)

        XCTAssertEqual(audio?.presentationTimeUs, 123456)
        XCTAssertEqual(audio?.pcm.count, 3840)
    }

    func testInvalidRemoteAudioPacketSizeIsRejected() {
        var message = Data()
        message.appendLittleEndian(UInt32(0x4d434155))
        message.append(2)
        message.appendLittleEndian(UInt64(123456))
        message.append(Data(repeating: 0, count: 100))

        XCTAssertThrowsError(try SRTMediaProtocol.parseRemoteAudio(message))
    }

    func testRemoteAudioSynchronizerUsesBoundedCapacityAndTimestampOrder() {
        let synchronizer = RemoteAudioSynchronizer()
        let pcm = Data(count: 3840)

        XCTAssertTrue(synchronizer.offer(pcm: pcm, presentationTimeUs: 1_000_000))
        XCTAssertTrue(synchronizer.offer(pcm: pcm, presentationTimeUs: 1_020_000))
        XCTAssertFalse(synchronizer.offer(pcm: pcm, presentationTimeUs: 1_020_000))

        let block = synchronizer.read480Frames()
        XCTAssertEqual(block.count, 960)
    }

    func testRemoteAudioSynchronizerDropsPacketsThatArriveAfterTheirPlaybackWindow() {
        let synchronizer = RemoteAudioSynchronizer()
        let pcm = Data(count: 3840)
        XCTAssertTrue(synchronizer.offer(pcm: pcm, presentationTimeUs: 1_000_000))
        XCTAssertTrue(synchronizer.offer(pcm: pcm, presentationTimeUs: 1_020_000))

        for _ in 0..<4 {
            _ = synchronizer.read480Frames()
        }
        _ = synchronizer.read480Frames()
        _ = synchronizer.read480Frames()

        XCTAssertTrue(synchronizer.offer(pcm: pcm, presentationTimeUs: 1_040_000))
        _ = synchronizer.read480Frames()

        XCTAssertEqual(synchronizer.droppedPackets, 1)
    }

    func testChannelEqualizerUsesBandFrequencyAndGain() {
        let frameCount = 4_800
        var flatSamples = [Float](repeating: 0, count: frameCount * 2)
        for frame in 0..<frameCount {
            let sample = sin(2 * Float.pi * 1_000 * Float(frame) / 48_000) * 0.1
            flatSamples[frame * 2] = sample
            flatSamples[frame * 2 + 1] = sample
        }
        var boostedSamples = flatSamples
        var settings = AudioChannelEffects()
        settings.graphicEqGainsDb[5] = 12

        AudioEffectsProcessor().process(&flatSamples, settings: AudioChannelEffects(), sampleRate: 48_000)
        AudioEffectsProcessor().process(&boostedSamples, settings: settings, sampleRate: 48_000)

        let flatRMS = rms(flatSamples)
        let boostedRMS = rms(boostedSamples)
        XCTAssertGreaterThan(boostedRMS, flatRMS * 1.5)
    }

    func testCompressorAppliesConfiguredRatioAndAttack() {
        var samples = [Float](repeating: 0.8, count: 4_800 * 2)
        var settings = AudioChannelEffects()
        settings.compressorEnabled = true
        settings.compressorThresholdDb = -18
        settings.compressorRatio = 4
        settings.compressorAttackMs = 0.1

        AudioEffectsProcessor().process(&samples, settings: settings, sampleRate: 48_000)

        XCTAssertLessThan(samples.suffix(960).map { abs($0) }.max() ?? 1, 0.4)
    }

    func testChannelEffectsRejectUnsafeDSPRanges() {
        var settings = AudioChannelEffects()
        XCTAssertTrue(settings.isValid)

        settings.compressorRatio = 0

        XCTAssertFalse(settings.isValid)
    }

    func testMicrophoneInputIsResampledInto48KilohertzBlocks() throws {
        let resampler = AudioInputResampler()
        var blocks = [[Float]]()
        for _ in 0..<12 {
            blocks += try resampler.append(
                [Float](repeating: 0.25, count: 441),
                sampleRate: 44_100
            )
        }

        XCTAssertGreaterThanOrEqual(blocks.count, 11)
        XCTAssertTrue(blocks.allSatisfy { $0.count == 480 })
        XCTAssertTrue(blocks.flatMap { $0 }.allSatisfy { abs($0 - 0.25) < 0.0001 })
    }

    func testRNNoiseProcessesA48KilohertzMonoFrame() throws {
        let processor = try RNNoiseProcessor()
        var samples = (0..<480).map { frame in
            let speech = sin(2 * Float.pi * 220 * Float(frame) / 48_000) * 0.25
            let noise = Float((frame * 1_103_515_245 + 12_345) & 0x7fff) / 131_070 - 0.125
            return speech + noise
        }

        XCTAssertTrue(processor.process(&samples))
        XCTAssertEqual(samples.count, 480)
        XCTAssertTrue(samples.allSatisfy { $0.isFinite && abs($0) <= 1 })

        var invalidFrame = [Float](repeating: 0, count: 479)
        XCTAssertFalse(processor.process(&invalidFrame))
    }

    func testChannelControlsAcceptSafeRanges() {
        let audio = MasterProductionAudio()
        let channel = audio.channels[0]

        audio.updateChannel(
            id: channel.id,
            volume: 8,
            gain: 9,
            muted: true,
            solo: true
        )

        let channelUpdate = expectation(description: "channel update")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            channelUpdate.fulfill()
        }
        wait(for: [channelUpdate], timeout: 1)

        XCTAssertEqual(audio.channels[0].volume, 2)
        XCTAssertEqual(audio.channels[0].gain, 8)
        XCTAssertTrue(audio.channels[0].muted)
        XCTAssertTrue(audio.channels[0].solo)
    }

    func testSharedProgramOutputPublishesBoundedStereoPacket() {
        let output = SharedProgramAudioOutput()
        let packetExpectation = expectation(description: "shared audio packet")
        var received: SharedProgramAudioPacket?
        output.subscribe { packet in
            received = packet
            packetExpectation.fulfill()
        }

        output.publish([Float](repeating: 0.25, count: 960))

        wait(for: [packetExpectation], timeout: 1)
        XCTAssertEqual(received?.stereoPCMFloat32.count, 960)
        XCTAssertGreaterThan(output.packetsReceived, 0)
    }

    private func rms(_ samples: [Float]) -> Float {
        let squareSum = samples.reduce(0.0) { $0 + Double($1 * $1) }
        return Float(sqrt(squareSum / Double(max(samples.count, 1))))
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
