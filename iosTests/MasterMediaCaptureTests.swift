import XCTest
@testable import SMStudio

final class MasterMediaCaptureTests: XCTestCase {
    func testClipDurationLimitIsOneHour() {
        XCTAssertEqual(MasterMediaCaptureManager.maxClipDurationSeconds, 60 * 60)
    }

    func testMediaLibraryStartsWithExpectedDirectories() {
        let library = MasterMediaLibrary()
        XCTAssertTrue(FileManager.default.fileExists(atPath: library.rootURL.path))

        let recordings = library.rootURL.appendingPathComponent("Recordings", isDirectory: true)
        let clips = library.rootURL.appendingPathComponent("Clips", isDirectory: true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: recordings.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: clips.path))
    }

    func testMediaItemValidationRejectsMissingFile() {
        let library = MasterMediaLibrary()
        let item = MasterMediaItem(
            id: UUID(),
            kind: .recording,
            url: library.rootURL.appendingPathComponent("missing.mp4"),
            createdAt: Date(),
            fileSizeBytes: 0
        )
        XCTAssertFalse(library.validate(item))
    }

    func testRecordingAndClipPauseState() {
        let manager = MasterMediaCaptureManager()
        manager.setRecordingPaused(true)
        XCTAssertEqual(manager.recordingStatus, .idle)
        manager.setClipPaused(true)
        XCTAssertEqual(manager.clipStatus, .idle)
    }

    func testCaptureManagerStartsIdle() {
        let manager = MasterMediaCaptureManager()
        XCTAssertEqual(manager.recordingStatus, .idle)
        XCTAssertEqual(manager.clipStatus, .idle)
        XCTAssertFalse(manager.isRecording)
        XCTAssertFalse(manager.isClipRecording)
    }

    func testSQLiteCatalogIndexesOrphanedClipAndPersistsRenamedMetadata() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("media-catalog-\(UUID().uuidString)",
                                   isDirectory: true)
        let mediaRoot = root.appendingPathComponent("library", isDirectory: true)
        let clips = mediaRoot.appendingPathComponent("Clips", isDirectory: true)
        let databaseURL = root.appendingPathComponent("media-catalog.sqlite3")
        try FileManager.default.createDirectory(at: clips, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let originalURL = clips.appendingPathComponent("Orphan clip.mp4")
        try Data(repeating: 0x41, count: 512).write(to: originalURL)
        let catalog = MediaCatalogManager(storageURL: databaseURL,
                                          mediaRootURL: mediaRoot)
        let orphan = try XCTUnwrap(catalog.entry(for: originalURL))
        XCTAssertEqual(orphan.kind, .clip)
        XCTAssertTrue(orphan.status == .orphaned || orphan.status == .corrupt)

        let renamedURL = clips.appendingPathComponent("Interview.mp4")
        try FileManager.default.moveItem(at: originalURL, to: renamedURL)
        try catalog.rename(from: originalURL, to: renamedURL,
                          displayName: "Interview")

        let reloaded = MediaCatalogManager(storageURL: databaseURL,
                                           mediaRootURL: mediaRoot)
        let renamed = try XCTUnwrap(reloaded.entry(for: renamedURL))
        XCTAssertEqual(renamed.displayName, "Interview")
        XCTAssertEqual(renamed.urlString, renamedURL.path)
    }

    func testLegacyJsonCatalogMigratesToSQLite() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("media-catalog-migration-\(UUID().uuidString)",
                                   isDirectory: true)
        let mediaRoot = root.appendingPathComponent("library", isDirectory: true)
        let databaseURL = root.appendingPathComponent("media-catalog.sqlite3")
        let legacyURL = root.appendingPathComponent("media-catalog.json")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let legacy = MediaCatalogEntry(
            id: UUID(),
            kind: .clip,
            urlString: root.appendingPathComponent("absent.mp4").path,
            displayName: "Legacy clip",
            recordedAt: Date(timeIntervalSince1970: 1234),
            durationSeconds: 8,
            fileSizeBytes: 512,
            status: .saved
        )
        try JSONEncoder().encode([legacy]).write(to: legacyURL)

        let catalog = MediaCatalogManager(storageURL: databaseURL,
                                          mediaRootURL: mediaRoot)
        let migrated = try XCTUnwrap(catalog.entries.first)
        XCTAssertEqual(migrated.id, legacy.id)
        XCTAssertEqual(migrated.displayName, "Legacy clip")
        XCTAssertEqual(migrated.status, .missing)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: legacyURL.appendingPathExtension("migrated").path
        ))
    }
}
