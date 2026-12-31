import XCTest
@testable import SMStudio

final class PairingCodeManagerTests: XCTestCase {
    func testPairingCodeGenerationAndSessionLifecycle() throws {
        var candidates = ["123456", "123456", "654321"]
        let manager = PairingCodeManager {
            candidates.removeFirst()
        }

        let first = try manager.beginSession()
        XCTAssertEqual(first.code, "123456")
        XCTAssertTrue(PairingCodeManager.isValid(first.code))
        XCTAssertTrue(manager.validates("123456"))
        XCTAssertEqual(try manager.beginSession(), first)

        manager.endSession()
        XCTAssertFalse(manager.validates("123456"))
        let next = try manager.beginSession()
        XCTAssertEqual(next.code, "654321")
    }

    func testPairingCodeValidationAcceptsOnlySixAsciiDigits() {
        XCTAssertTrue(PairingCodeManager.isValid("000000"))
        XCTAssertFalse(PairingCodeManager.isValid("12345"))
        XCTAssertFalse(PairingCodeManager.isValid("1234567"))
        XCTAssertFalse(PairingCodeManager.isValid("１２３４５６"))
        XCTAssertFalse(PairingCodeManager.isValid("12 456"))
    }

    func testPassphraseMatchesAndroidSha256Fixture() throws {
        XCTAssertEqual(
            try PairingCodeManager.passphrase(for: "123456"),
            "260e766f3a21903eb06282e54199ed39bb40879f3599804b7903f3bb564de407"
        )
    }

    func testInvalidPairingCodeCannotProducePassphrase() {
        XCTAssertThrowsError(try PairingCodeManager.passphrase(for: "12345"))
    }

    func testEndingSessionExpiresPairingValidation() throws {
        let manager = PairingCodeManager { "123456" }
        let session = try manager.beginSession()
        XCTAssertTrue(manager.validates(session.code))

        manager.endSession()

        XCTAssertFalse(manager.validates(session.code))
        XCTAssertNil(manager.currentSession)
    }

    func testGeneratedCodesRemainValidAndDifferentAcrossRestarts() throws {
        let manager = PairingCodeManager()
        let first = try manager.beginSession()
        manager.endSession()
        let second = try manager.beginSession()

        XCTAssertTrue(PairingCodeManager.isValid(first.code))
        XCTAssertTrue(PairingCodeManager.isValid(second.code))
        XCTAssertNotEqual(first.code, second.code)
    }
}
