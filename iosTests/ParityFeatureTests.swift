import XCTest
@testable import SMStudio

final class ParityFeatureTests: XCTestCase {
    func testAudioPresetValidation() {
        let audio = MasterProductionAudio()
        audio.saveEQPreset(name: "")
        XCTAssertNotNil(audio.errorMessage)
    }

    func testCameraPresetPersistenceAndBounds() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("camera-presets-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let manager = CameraPresetManager(storageURL: url)
        let deviceID = "back-camera-2x"
        let preset = CameraPreset(
            name: "Interview",
            position: .back,
            zoom: 2,
            exposureCompensation: 0,
            whiteBalanceKelvin: 5600,
            iso: 400,
            shutterDenominator: 60,
            deviceID: deviceID
        )
        manager.save(preset)
        XCTAssertTrue(manager.presets.contains(preset))
        XCTAssertEqual(manager.presets(forDeviceID: deviceID), [preset])
        XCTAssertTrue(manager.presets(forDeviceID: "front-camera").isEmpty)
        XCTAssertEqual(CameraPresetManager(storageURL: url).presets, [preset])
        manager.save(
            CameraPreset(name: " ", position: .back, zoom: 1,
                         exposureCompensation: 0, whiteBalanceKelvin: 5600,
                         iso: 100, shutterDenominator: 60, deviceID: deviceID)
        )
        XCTAssertNotNil(manager.errorMessage)
        XCTAssertEqual(manager.presets, [preset])
        manager.delete(preset)
        XCTAssertFalse(manager.presets.contains(preset))
    }

    func testMediaCatalogMissingStatus() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("media-catalog-missing-\(UUID().uuidString)",
                                   isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let catalog = MediaCatalogManager(
            storageURL: root.appendingPathComponent("media-catalog.sqlite3"),
            mediaRootURL: root.appendingPathComponent("library", isDirectory: true)
        )
        let item = MasterMediaItem(
            id: UUID(),
            kind: .recording,
            url: FileManager.default.temporaryDirectory.appendingPathComponent("missing.mp4"),
            createdAt: Date(),
            fileSizeBytes: 0
        )
        catalog.register(item)
        catalog.refresh()
        XCTAssertTrue(catalog.entries.contains { $0.status == .missing })
    }

    func testProductionSettingsClamping() {
        let settings = ProductionSettingsManager()
        settings.preferences.resolutionWidth = 320
        settings.preferences.resolutionHeight = 180
        settings.preferences.frameRate = 100
        settings.preferences.autopilotIntervalSeconds = 1
        settings.save()
        XCTAssertEqual(settings.preferences.resolutionWidth, 1280)
        XCTAssertEqual(settings.preferences.resolutionHeight, 720)
        XCTAssertEqual(settings.preferences.frameRate, 30)
        XCTAssertEqual(settings.preferences.autopilotIntervalSeconds, 5)
    }

    func testProductionSettingsDecodeUsesDefaultsForMissingKeys() throws {
        let data = Data(#"{"frameRate":24}"#.utf8)
        let migrated = try JSONDecoder().decode(ProductionPreferences.self, from: data)
        XCTAssertEqual(migrated.frameRate, 24)
        XCTAssertEqual(migrated.resolutionWidth, ProductionPreferences.defaults.resolutionWidth)
        XCTAssertEqual(migrated.autopilotIntervalSeconds,
                       ProductionPreferences.defaults.autopilotIntervalSeconds)
    }
}
