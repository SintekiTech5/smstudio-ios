import XCTest
@testable import SMStudio

final class TwinParityTests: XCTestCase {
    func testLayoutPresetsCoverAndroidCoreLayouts() {
        XCTAssertEqual(Set(ProgramLayoutPreset.allCases), Set([
            .full, .sideBySide, .pictureInPicture, .splitTopBottom, .custom
        ]))
    }

    func testInstantReplayHasBoundedFrameWindow() {
        let pipeline = ProgramCompositionPipeline()
        pipeline.startInstantReplay(seconds: 10)
        XCTAssertFalse(pipeline.instantReplayActive)
        pipeline.stopInstantReplay()
    }

    func testLocalWhisperValidatorRejectsInvalidModel() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("invalid-\(UUID().uuidString).bin")
        try? Data("invalid".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertFalse(LocalWhisperManager.validate(url))
    }

    func testLocalWhisperValidatorAcceptsGGMLHeader() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("valid-\(UUID().uuidString).bin")
        try? Data([0x6c, 0x6d, 0x67, 0x67]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(LocalWhisperManager.validate(url))
    }

    func testMediaRenameRejectsInvalidName() {
        let manager = MasterMediaCaptureManager()
        let item = MasterMediaItem(
            id: UUID(),
            kind: .recording,
            url: FileManager.default.temporaryDirectory.appendingPathComponent("clip.mp4"),
            createdAt: Date(),
            fileSizeBytes: 100
        )
        manager.rename(item, displayName: "")
        XCTAssertNotNil(manager.errorMessage)
    }
}
