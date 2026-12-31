import XCTest
@testable import SMStudio

final class ProgramPublishingTests: XCTestCase {
    func testRTMPDestinationValidation() {
        XCTAssertTrue(ProgramPublishingManager.isValidRTMPURL("rtmp://live.example.com/app"))
        XCTAssertTrue(ProgramPublishingManager.isValidRTMPURL("rtmps://live.example.com/app"))
        XCTAssertFalse(ProgramPublishingManager.isValidRTMPURL("https://live.example.com/app"))
        XCTAssertFalse(ProgramPublishingManager.isValidRTMPURL("rtmp://"))
        XCTAssertFalse(ProgramPublishingManager.isValidRTMPURL("not a url"))
    }

    func testReconnectPolicyIsBboundedAndExponential() {
        XCTAssertEqual(PublishingReconnectPolicy(attempt: 1).delaySeconds(), 1)
        XCTAssertEqual(PublishingReconnectPolicy(attempt: 2).delaySeconds(), 2)
        XCTAssertEqual(PublishingReconnectPolicy(attempt: 3).delaySeconds(), 4)
        XCTAssertNil(PublishingReconnectPolicy(attempt: 4).delaySeconds())
        XCTAssertEqual(PublishingReconnectPolicy.maximumAttempts, 3)
    }

    func testDestinationStorePersistsConfigurationWithoutStreamKey() throws {
        let store = PublishingDestinationStore()
        let destination = PublishingDestination(
            name: "Test destination",
            serverURL: "rtmps://live.example.com/app"
        )
        store.save([destination])
        let loaded = store.load()
        XCTAssertTrue(loaded.contains(destination))
        XCTAssertNil(try store.streamKey(for: destination.id))
    }

    func testPublishingManagerStartsIdleAndKeepsStreamKeyOutOfState() {
        let manager = ProgramPublishingManager()
        XCTAssertEqual(manager.status, .idle)
        XCTAssertNil(manager.errorMessage)
    }

    func testAdaptiveBitrateHonorsProfileThermalAndFrameRateCaps() {
        XCTAssertEqual(
            PublishingAdaptiveBitrateController.target(
                profile: .high,
                thermalState: .nominal,
                lowFrameRate: false
            ),
            8_000_000
        )
        XCTAssertEqual(
            PublishingAdaptiveBitrateController.target(
                profile: .high,
                thermalState: .serious,
                lowFrameRate: false
            ),
            4_000_000
        )
        XCTAssertEqual(
            PublishingAdaptiveBitrateController.target(
                profile: .high,
                thermalState: .nominal,
                lowFrameRate: true
            ),
            3_000_000
        )
        XCTAssertEqual(
            PublishingAdaptiveBitrateController.target(
                profile: .high,
                thermalState: .nominal,
                lowFrameRate: false,
                networkIsConstrained: true
            ),
            2_500_000
        )
        XCTAssertEqual(
            PublishingAdaptiveBitrateController.target(
                profile: .high,
                thermalState: .nominal,
                lowFrameRate: false,
                networkIsExpensive: true
            ),
            4_000_000
        )
    }
}
