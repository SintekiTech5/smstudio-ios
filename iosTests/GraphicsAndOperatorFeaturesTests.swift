import XCTest
@testable import SMStudio
import ZIPFoundation

final class GraphicsAndOperatorFeaturesTests: XCTestCase {
    func testBuiltInTemplateCatalogIsAvailable() {
        XCTAssertGreaterThanOrEqual(GraphicsTemplateManager.builtInTemplates.count, 3)
        XCTAssertTrue(GraphicsTemplateManager.builtInTemplates.contains {
            $0.id == "builtin:lower-third"
        })
    }

    func testGraphicsLiveLimits() {
        let manager = GraphicsTemplateManager()
        let template = GraphicsTemplate(
            title: "Test",
            elements: (0..<65).map { index in
                GraphicsElement(text: "Element \(index)")
            }
        )
        manager.activate(template)
        XCTAssertNil(manager.activeTemplates.first)
        XCTAssertNotNil(manager.errorMessage)
    }

    func testTemplateExportImportRoundTrip() throws {
        let manager = GraphicsTemplateManager()
        let template = GraphicsTemplate(title: "Round trip", elements: [
            GraphicsElement(type: "text", text: "Hello")
        ])
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        try manager.exportTemplate(template, to: url)
        try manager.importTemplate(from: url)

        XCTAssertTrue(manager.library.contains { $0.title == "Round trip" })
    }

    func testAndroidZIPBackupRoundTripsTemplateAndImageAsset() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-root-\(UUID().uuidString)", isDirectory: true)
        let restoreRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-restore-\(UUID().uuidString)", isDirectory: true)
        let imageURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-image-\(UUID().uuidString).png")
        let archiveURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-backup-\(UUID().uuidString).zip")
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: restoreRoot)
            try? FileManager.default.removeItem(at: imageURL)
            try? FileManager.default.removeItem(at: archiveURL)
        }

        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { context in
            UIColor.systemBlue.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        try XCTUnwrap(image.pngData()).write(to: imageURL)

        let manager = GraphicsTemplateManager(storageRoot: root)
        let asset = try manager.importImage(from: imageURL)
        manager.create(title: "Logo", elements: [
            GraphicsElement(type: "watermark", imageFile: asset.relativePath)
        ])
        try manager.exportBackup(to: archiveURL)

        let archiveData = try Data(contentsOf: archiveURL)
        XCTAssertTrue(archiveData.starts(with: [0x50, 0x4b]))
        let archive = try Archive(url: archiveURL, accessMode: .read)
        let manifestEntry = try XCTUnwrap(archive.first(where: { $0.path == "manifest.json" }))
        XCTAssertEqual(manifestEntry.path, "manifest.json")
        var manifestData = Data()
        try archive.extract(manifestEntry) { manifestData.append($0) }
        let manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        )
        XCTAssertEqual(manifest["format"] as? String, "smstudio-template-backup")
        XCTAssertEqual(manifest["version"] as? Int, 1)

        let restoredManager = GraphicsTemplateManager(storageRoot: restoreRoot)
        try restoredManager.restoreBackup(from: archiveURL)
        let restored = try XCTUnwrap(restoredManager.library.first { $0.title == "Logo" })
        let restoredPath = try XCTUnwrap(restored.elements.first?.imageFile)
        XCTAssertNotNil(restoredManager.imageURL(for: restoredPath))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: try XCTUnwrap(restoredManager.imageURL(for: restoredPath)).path
        ))
    }

    func testAndroidShareArchiveManifestAndSignedColorImport() throws {
        let manifestURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-android-manifest-\(UUID().uuidString).json")
        let archiveURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-android-share-\(UUID().uuidString).zip")
        let storageRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-android-import-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: manifestURL)
            try? FileManager.default.removeItem(at: archiveURL)
            try? FileManager.default.removeItem(at: storageRoot)
        }
        let manifest: [String: Any] = [
            "format": "smstudio-template-share",
            "version": 1,
            "templates": [[
                "id": "android-template",
                "title": "Android import",
                "category": "broadcast-overlays",
                "kind": "overlay",
                "behavior": "ticker",
                "behaviorValue": "",
                "transitionType": -1,
                "layoutPreset": "",
                "canvasWidth": 1920,
                "canvasHeight": 1080,
                "playbackDurationSeconds": 0,
                "looping": false,
                "elements": [[
                    "type": "text",
                    "x": 0.1,
                    "y": 0.8,
                    "width": 0.8,
                    "height": 0.1,
                    "text": "Breaking news",
                    "color": -1,
                    "textSize": 48,
                    "animateIn": "fade",
                    "animateOut": "fade",
                    "effectTimeSeconds": 0.5,
                    "animationRepeatCount": 1,
                    "visible": true,
                    "locked": false,
                    "opacity": 1,
                    "animationDelaySeconds": 0,
                    "animationDirection": "auto",
                    "animationEasing": "ease-in-out",
                    "animationLooping": false,
                    "animationSpeed": 1,
                    "continuousAnimation": "none",
                    "layerName": "",
                    "rotationDegrees": 0,
                    "fontFamily": "sans-serif",
                    "fontBold": true,
                    "gradientOrientation": "horizontal",
                    "shapeStyle": "rounded",
                    "repeatIntervalMinutes": 0,
                    "repeatDisplaySeconds": 15
                ]]
            ]]
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest)
        try data.write(to: manifestURL)
        let archive = try Archive(url: archiveURL, accessMode: .create)
        try archive.addEntry(with: "manifest.json", fileURL: manifestURL, compressionMethod: .deflate)

        let manager = GraphicsTemplateManager(storageRoot: storageRoot)
        try manager.importTemplate(from: archiveURL)
        let imported = try XCTUnwrap(manager.library.first { $0.title == "Android import" })
        XCTAssertEqual(imported.behavior, "ticker")
        XCTAssertEqual(imported.elements.first?.colorHex, 0xffff_ffff)
        XCTAssertEqual(imported.elements.first?.text, "Breaking news")
    }

    func testTemplateFavoritesPersistInLocalLibrary() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-favorites-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let manager = GraphicsTemplateManager(storageRoot: root)
        manager.create(title: "Favorite", elements: [GraphicsElement(text: "Hello")])
        let template = try XCTUnwrap(manager.library.first { $0.title == "Favorite" })
        manager.setFavorite(template, isFavorite: true)

        let reloaded = GraphicsTemplateManager(storageRoot: root)
        let reloadedTemplate = try XCTUnwrap(reloaded.library.first { $0.title == "Favorite" })
        XCTAssertTrue(reloaded.isFavorite(reloadedTemplate))
    }

    func testInvalidTemplateImportIsRejected() throws {
        let manager = GraphicsTemplateManager()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("invalid-template-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("{}".utf8).write(to: url)

        XCTAssertThrowsError(try manager.importTemplate(from: url))
    }

    func testKJVLookupFixture() throws {
        let repository = KjvBibleRepository()
        let result = try repository.lookup("John 3:16")
        XCTAssertTrue(result.canonicalReference.contains("John"))
        XCTAssertFalse(result.text.isEmpty)
    }

    func testSpokenKJVLookupFindsReferenceInsideTranscript() throws {
        let repository = KjvBibleRepository()
        let result = try repository.lookupSpokenReference("Please show John 3:16 now")
        XCTAssertEqual(result.canonicalReference, "John 3:16")
        XCTAssertFalse(result.text.isEmpty)
    }

    func testInvalidKJVReferenceIsRejected() {
        let repository = KjvBibleRepository()
        XCTAssertThrowsError(try repository.lookup("not a bible reference"))
    }
}
