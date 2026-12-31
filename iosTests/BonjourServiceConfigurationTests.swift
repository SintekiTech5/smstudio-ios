import XCTest
@testable import SMStudio

final class BonjourServiceConfigurationTests: XCTestCase {
    func testMasterAdvertisesAndroidCompatibleBonjourService() {
        XCTAssertEqual(BonjourServiceConfiguration.master.name, "SMSTUDIO")
        XCTAssertEqual(BonjourServiceConfiguration.master.type, "_multicam-srt._tcp.")
        XCTAssertEqual(BonjourServiceConfiguration.master.domain, "local.")
        XCTAssertEqual(MasterProductionHub.defaultPort, 9000)
    }
}
