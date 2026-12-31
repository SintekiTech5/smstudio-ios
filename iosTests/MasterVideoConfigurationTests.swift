import XCTest
@testable import SMStudio

final class MasterVideoConfigurationTests: XCTestCase {
    func testDefaultMessageMatchesAndroidWireFixture() throws {
        let message = try MasterVideoConfiguration.androidDefault.encodedMessage()
        let expected: [UInt8] = [
            0x41, 0x55, 0x43, 0x4d, 0x04,
            0x01, 0x00, 0x00, 0x00,
            0x80, 0x07, 0x00, 0x00,
            0x38, 0x04, 0x00, 0x00,
            0x1e, 0x00, 0x00, 0x00,
            0x00, 0x09, 0x3d, 0x00,
            0xf1, 0x06, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00
        ]
        XCTAssertEqual(Array(message), expected)
        XCTAssertEqual(message.count, 37)
    }

    func testRejectsInvalidConfiguration() {
        let invalid = MasterVideoConfiguration(
            width: 640,
            height: 480,
            frameRate: 30,
            bitrate: 4_000_000,
            aspectRatio: 4.0 / 3.0,
            configVersion: 1
        )
        XCTAssertThrowsError(try invalid.encodedMessage())
    }
}
