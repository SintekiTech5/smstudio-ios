import XCTest
@testable import SMStudio

final class SRTMediaProtocolTests: XCTestCase {
    func testLegacyVideoHeaderFixture() throws {
        var message = Data()
        message.appendLittleEndian(UInt32(0x4d434155))
        message.append(1)
        message.appendLittleEndian(UInt32(1920))
        message.appendLittleEndian(UInt32(1080))
        message.appendLittleEndian(UInt64(123456))
        message.append(Data([0, 0, 0, 1, 0x65]))

        let video = try SRTMediaProtocol.parseVideo(message)

        XCTAssertEqual(video?.width, 1920)
        XCTAssertEqual(video?.height, 1080)
        XCTAssertEqual(video?.presentationTimeUs, 123456)
        XCTAssertEqual(video?.rotationDegrees, nil)
        XCTAssertEqual(Array(video?.accessUnit ?? Data()), [0, 0, 0, 1, 0x65])
    }

    func testDeviceOrientationVideoHeaderFixture() throws {
        var message = Data()
        message.appendLittleEndian(UInt32(0x4d434155))
        message.append(7)
        message.append(0)
        message.append(1)
        message.append(3)
        message.appendLittleEndian(UInt32(720))
        message.appendLittleEndian(UInt32(1280))
        message.appendLittleEndian(UInt64(987654))
        message.append(Data([0, 0, 0, 1, 0x65]))

        let video = try SRTMediaProtocol.parseVideo(message)

        XCTAssertEqual(video?.width, 720)
        XCTAssertEqual(video?.height, 1280)
        XCTAssertEqual(video?.rotationDegrees, 0)
        XCTAssertEqual(video?.isPortrait, true)
        XCTAssertEqual(video?.deviceOrientationDegrees, 270)
    }

    func testFragmentReassembly() throws {
        let payload = Data(repeating: 0x5a, count: SRTMediaReassembler.fragmentPayloadBytes + 37)
        let first = makeFragment(sequence: 9, index: 0, count: 2, total: payload.count, bytes: payload.prefix(SRTMediaReassembler.fragmentPayloadBytes))
        let second = makeFragment(sequence: 9, index: 1, count: 2, total: payload.count, bytes: payload.suffix(payload.count - SRTMediaReassembler.fragmentPayloadBytes))
        let reassembler = SRTMediaReassembler()

        XCTAssertNil(try reassembler.accept(first))
        let result = try reassembler.accept(second)

        XCTAssertEqual(result, payload)
    }

    func testMalformedFragmentIsRejected() {
        let reassembler = SRTMediaReassembler()
        let malformed = makeFragment(sequence: 1, index: 0, count: 2, total: 10_000, bytes: Data(repeating: 0, count: 20))
        XCTAssertThrowsError(try reassembler.accept(malformed))
    }

    func testRemoteDeviceIDAndAudioControlMessages() throws {
        var identity = Data()
        identity.appendLittleEndian(UInt32(0x4d434155))
        identity.append(6)
        identity.append(7)
        identity.append(contentsOf: Array("node-01".utf8))
        XCTAssertEqual(SRTMediaProtocol.parseRemoteDeviceID(identity), "node-01")

        var audio = Data()
        audio.appendLittleEndian(UInt32(0x4d434155))
        audio.append(2)
        audio.appendLittleEndian(UInt64(100))
        audio.append(Data(repeating: 0, count: 3840))
        XCTAssertNil(try SRTMediaProtocol.parseVideo(audio))
    }

    func testSourceSelectionAndDisconnectionFallback() {
        let manager = RemoteCameraSourceManager()
        let first = UUID()
        let second = UUID()

        manager.connectionOpened(first)
        manager.connectionOpened(second)
        let openedExpectation = expectation(description: "sources open")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            openedExpectation.fulfill()
        }
        wait(for: [openedExpectation], timeout: 1)

        XCTAssertEqual(manager.sources.count, 2)
        XCTAssertEqual(manager.selectedSourceID, first)
        let fallbackExpectation = expectation(description: "selected source falls back")
        manager.connectionClosed(first)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            XCTAssertEqual(manager.selectedSourceID, second)
            fallbackExpectation.fulfill()
        }
        wait(for: [fallbackExpectation], timeout: 1)
    }

    private func makeFragment(sequence: UInt32, index: UInt16, count: UInt16, total: Int, bytes: Data) -> Data {
        var packet = Data()
        packet.appendLittleEndian(UInt32(0x4d434146))
        packet.appendLittleEndian(sequence)
        packet.appendLittleEndian(index)
        packet.appendLittleEndian(count)
        packet.appendLittleEndian(UInt32(total))
        packet.append(bytes)
        return packet
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
