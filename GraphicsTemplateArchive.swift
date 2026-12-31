import Foundation
import CryptoKit
import ImageIO
import UniformTypeIdentifiers
import ZIPFoundation

struct GraphicsImageAsset: Identifiable, Equatable {
    let relativePath: String
    let url: URL

    var id: String { relativePath }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

final class GraphicsTemplateAssetStore {
    private let directoryURL: URL
    private let fileManager = FileManager.default

    init(directoryURL: URL) {
        self.directoryURL = directoryURL
    }

    func importImage(from url: URL) throws -> GraphicsImageAsset {
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        return try importImage(data: data, expectedExtension: url.pathExtension)
    }

    func importImage(data: Data, expectedExtension: String? = nil) throws -> GraphicsImageAsset {
        guard !data.isEmpty, data.count <= Self.maximumImageBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let typeIdentifier = CGImageSourceGetType(source) as String?,
              let imageType = UTType(typeIdentifier),
              imageType.conforms(to: .image),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let heightValue = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, heightValue > 0, width <= Self.maximumImageDimension,
              heightValue <= Self.maximumImageDimension,
              width * heightValue <= Self.maximumImagePixels else {
            throw Self.archiveError("The image is invalid or exceeds supported size limits.")
        }

        let extensionName = extensionForImageType(typeIdentifier)
        if let expectedExtension {
            let normalized = expectedExtension.lowercased() == "jpeg"
                ? "jpg"
                : expectedExtension.lowercased()
            guard normalized == extensionName else {
                throw Self.archiveError("The image file extension does not match its contents.")
            }
        }
        guard Self.allowedExtensions.contains(extensionName) else {
            throw Self.archiveError("Only PNG, JPEG, and WebP template images are supported.")
        }

        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        let digest = SHA256.hash(data: data)
            .map { String(format: "%02x", $0) }
            .joined()
        let fileName = "\(digest).\(extensionName)"
        let destination = directoryURL.appendingPathComponent(fileName)
        if !fileManager.fileExists(atPath: destination.path) {
            let existingAssets = assets()
            guard existingAssets.count < Self.maximumBackupAssets else {
                throw Self.archiveError("The image library is limited to 128 assets.")
            }
            let existingBytes = try existingAssets.reduce(0) { total, asset in
                let size = try asset.url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard total <= Self.maximumBackupAssetBytes - size else {
                    throw Self.archiveError("The image library exceeds the 64 MiB storage limit.")
                }
                return total + size
            }
            guard existingBytes <= Self.maximumBackupAssetBytes - data.count else {
                throw Self.archiveError("The image library exceeds the 64 MiB storage limit.")
            }
            try data.write(to: destination, options: .atomic)
        }
        return GraphicsImageAsset(
            relativePath: "watermarks/\(fileName)",
            url: destination
        )
    }

    func resolve(_ relativePath: String) throws -> URL {
        let fileName = try validatedFileName(relativePath)
        let url = directoryURL.appendingPathComponent(fileName, isDirectory: false)
        let root = directoryURL.standardizedFileURL.resolvingSymlinksInPath()
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        guard resolved.deletingLastPathComponent() == root,
              fileManager.fileExists(atPath: resolved.path) else {
            throw Self.archiveError("A template image asset is missing or invalid.")
        }
        return resolved
    }

    func assets() -> [GraphicsImageAsset] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil
        ) else { return [] }
        return urls.filter {
            Self.allowedExtensions.contains($0.pathExtension.lowercased())
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map {
                GraphicsImageAsset(relativePath: "watermarks/\($0.lastPathComponent)", url: $0)
            }
    }

    func removeUnused(referencedPaths: Set<String>) throws {
        let referencedURLs = try Set(referencedPaths.map(resolve).map(\.standardizedFileURL))
        guard fileManager.fileExists(atPath: directoryURL.path) else { return }
        for asset in try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil
        ) where !referencedURLs.contains(asset.standardizedFileURL) {
            try fileManager.removeItem(at: asset)
        }
    }

    func fileName(for relativePath: String) throws -> String {
        try validatedFileName(relativePath)
    }

    private func validatedFileName(_ relativePath: String) throws -> String {
        guard relativePath.hasPrefix("watermarks/") else {
            throw Self.archiveError("The template image reference is invalid.")
        }
        let fileName = String(relativePath.dropFirst("watermarks/".count))
        let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        guard !fileName.isEmpty, fileName.unicodeScalars.allSatisfy(allowedCharacters.contains),
              !fileName.contains("/"), !fileName.contains("\\"),
              fileName != ".", fileName != "..",
              Self.allowedExtensions.contains(URL(fileURLWithPath: fileName).pathExtension.lowercased())
        else {
            throw Self.archiveError("The template image reference is invalid.")
        }
        return fileName
    }

    private func extensionForImageType(_ identifier: String) -> String {
        guard let preferred = UTType(identifier)?.preferredFilenameExtension?.lowercased() else {
            return ""
        }
        return preferred == "jpeg" ? "jpg" : preferred
    }

    static func archiveError(_ message: String) -> NSError {
        NSError(
            domain: "GraphicsTemplateArchive",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }

    static let maximumImageBytes = 16 * 1024 * 1024
    static let maximumImageDimension = 8_192
    static let maximumImagePixels = 16_000_000
    static let maximumBackupAssets = 128
    static let maximumBackupAssetBytes = 64 * 1024 * 1024
    static let maximumManifestBytes = 8 * 1024 * 1024
    static let maximumBackupArchiveBytes = 80 * 1024 * 1024
    private static let allowedExtensions: Set<String> = ["png", "jpg", "webp"]
}

enum GraphicsTemplateArchive {
    private static let manifestPath = "manifest.json"
    private static let assetPrefix = "assets/"
    private static let backupArchiveFormat = "smstudio-template-backup"
    private static let shareArchiveFormat = "smstudio-template-share"

    static func write(
        templates: [GraphicsTemplate],
        format: String,
        assetStore: GraphicsTemplateAssetStore,
        to destinationURL: URL
    ) throws {
        let references = Set(templates.flatMap { $0.elements.compactMap(\.imageFile) })
        guard references.count <= GraphicsTemplateAssetStore.maximumBackupAssets else {
            throw GraphicsTemplateAssetStore.archiveError("The template archive contains too many image assets.")
        }
        let assetURLs = try references.sorted().map { reference in
            (try assetStore.fileName(for: reference), try assetStore.resolve(reference))
        }
        let totalBytes = try assetURLs.reduce(0) { total, item in
            let values = try item.1.resourceValues(forKeys: [.fileSizeKey])
            let size = values.fileSize ?? 0
            guard size <= GraphicsTemplateAssetStore.maximumImageBytes,
                  total <= GraphicsTemplateAssetStore.maximumBackupAssetBytes - size else {
                throw GraphicsTemplateAssetStore.archiveError("Template images exceed the 64 MiB archive limit.")
            }
            return total + size
        }
        guard totalBytes <= GraphicsTemplateAssetStore.maximumBackupAssetBytes else {
            throw GraphicsTemplateAssetStore.archiveError("Template images exceed the 64 MiB archive limit.")
        }

        let templateData = try JSONEncoder().encode(templates)
        let templateObjects = try JSONSerialization.jsonObject(with: templateData)
        let manifestData = try JSONSerialization.data(
            withJSONObject: [
                "format": format,
                "version": 1,
                "templates": templateObjects
            ],
            options: [.sortedKeys]
        )
        guard manifestData.count <= GraphicsTemplateAssetStore.maximumManifestBytes else {
            throw GraphicsTemplateAssetStore.archiveError("The template manifest is too large.")
        }

        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let manifestURL = temporaryDirectory.appendingPathComponent("manifest.json")
        try manifestData.write(to: manifestURL, options: .atomic)
        let archiveURL = temporaryDirectory.appendingPathComponent("archive.zip")
        let archive = try Archive(url: archiveURL, accessMode: .create)
        try archive.addEntry(
            with: manifestPath,
            fileURL: manifestURL,
            compressionMethod: .deflate
        )
        for (fileName, assetURL) in assetURLs {
            try archive.addEntry(
                with: assetPrefix + fileName,
                fileURL: assetURL,
                compressionMethod: .deflate
            )
        }

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.copyItem(at: archiveURL, to: destinationURL)
    }

    static func read(
        from url: URL,
        expectedFormat: String,
        assetStore: GraphicsTemplateAssetStore
    ) throws -> [GraphicsTemplate] {
        try validateArchiveSize(url)
        let archive = try Archive(url: url, accessMode: .read)
        let entries = Array(archive)
        guard entries.count <= 1 + GraphicsTemplateAssetStore.maximumBackupAssets,
              entries.first?.path == manifestPath,
              entries.filter({ $0.path == manifestPath }).count == 1,
              let manifestEntry = entries.first(where: { $0.path == manifestPath }),
              manifestEntry.type == .file,
              manifestEntry.uncompressedSize <= UInt64(GraphicsTemplateAssetStore.maximumManifestBytes) else {
            throw GraphicsTemplateAssetStore.archiveError("The template archive manifest is missing or too large.")
        }
        let manifest = try extract(manifestEntry, from: archive,
                                   maximumBytes: GraphicsTemplateAssetStore.maximumManifestBytes)
        let object = try JSONSerialization.jsonObject(with: manifest) as? [String: Any]
        guard let object,
              object["format"] as? String == expectedFormat,
              object["version"] as? Int == 1,
              let templateObjects = object["templates"] else {
            throw GraphicsTemplateAssetStore.archiveError("The template archive format or version is unsupported.")
        }
        let templatesData = try JSONSerialization.data(withJSONObject: templateObjects)
        let templates = try JSONDecoder().decode([GraphicsTemplate].self, from: templatesData)
        guard templates.count <= GraphicsTemplateManager.maximumTemplates else {
            throw GraphicsTemplateAssetStore.archiveError("The archive contains too many templates.")
        }
        try templates.forEach(GraphicsTemplateManager.validate)

        let references = Set(templates.flatMap { $0.elements.compactMap(\.imageFile) })
        guard references.count <= GraphicsTemplateAssetStore.maximumBackupAssets else {
            throw GraphicsTemplateAssetStore.archiveError("The archive contains too many image assets.")
        }
        let expectedFiles = try Dictionary(uniqueKeysWithValues: references.map {
            (try assetStore.fileName(for: $0), $0)
        })
        var importedAssets: [String: String] = [:]
        var seenArchiveNames = Set<String>()
        var totalAssetBytes = 0
        for entry in entries where entry.path != manifestPath {
            guard entry.type == .file,
                  entry.path.hasPrefix(assetPrefix) else {
                throw GraphicsTemplateAssetStore.archiveError("The archive contains an unexpected entry.")
            }
            let fileName = String(entry.path.dropFirst(assetPrefix.count))
            guard !fileName.contains("/"), !fileName.contains("\\"),
                  !fileName.isEmpty, seenArchiveNames.insert(fileName).inserted,
                  let reference = expectedFiles[fileName],
                  importedAssets[reference] == nil,
                  entry.uncompressedSize <= UInt64(GraphicsTemplateAssetStore.maximumImageBytes) else {
                throw GraphicsTemplateAssetStore.archiveError("The archive contains an invalid or duplicate image.")
            }
            let remainingLimit = GraphicsTemplateAssetStore.maximumBackupAssetBytes - totalAssetBytes
            let data = try extract(
                entry,
                from: archive,
                maximumBytes: min(GraphicsTemplateAssetStore.maximumImageBytes, remainingLimit)
            )
            totalAssetBytes += data.count
            let imported = try assetStore.importImage(
                data: data,
                expectedExtension: URL(fileURLWithPath: fileName).pathExtension
            )
            importedAssets[reference] = imported.relativePath
        }
        guard Set(importedAssets.keys) == references else {
            throw GraphicsTemplateAssetStore.archiveError("The archive is missing a referenced image.")
        }
        return templates.map { template in
            var imported = template
            imported.elements = template.elements.map { element in
                guard let reference = element.imageFile else { return element }
                var copy = element
                copy.imageFile = importedAssets[reference]
                return copy
            }
            return imported
        }
    }

    static func isZIPArchive(_ data: Data) -> Bool {
        data.starts(with: [0x50, 0x4b, 0x03, 0x04])
            || data.starts(with: [0x50, 0x4b, 0x05, 0x06])
            || data.starts(with: [0x50, 0x4b, 0x07, 0x08])
    }

    static func archiveFormat(at url: URL) throws -> String {
        try validateArchiveSize(url)
        let archive = try Archive(url: url, accessMode: .read)
        guard let entry = archive.first,
              entry.path == manifestPath,
              entry.type == .file,
              entry.uncompressedSize <= UInt64(GraphicsTemplateAssetStore.maximumManifestBytes) else {
            throw GraphicsTemplateAssetStore.archiveError("The template archive manifest is missing or too large.")
        }
        let data = try extract(
            entry,
            from: archive,
            maximumBytes: GraphicsTemplateAssetStore.maximumManifestBytes
        )
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["version"] as? Int == 1,
              let format = object["format"] as? String,
              format == backupArchiveFormat || format == shareArchiveFormat else {
            throw GraphicsTemplateAssetStore.archiveError("The template archive format or version is unsupported.")
        }
        return format
    }

    private static func validateArchiveSize(_ url: URL) throws {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= GraphicsTemplateAssetStore.maximumBackupArchiveBytes else {
            throw GraphicsTemplateAssetStore.archiveError("The template ZIP exceeds the 80 MiB archive limit.")
        }
    }

    private static func extract(
        _ entry: Entry,
        from archive: Archive,
        maximumBytes: Int
    ) throws -> Data {
        var data = Data()
        try archive.extract(entry, bufferSize: 16 * 1024) { chunk in
            guard chunk.count <= maximumBytes - data.count else {
                throw GraphicsTemplateAssetStore.archiveError("A ZIP entry exceeds its permitted size.")
            }
            data.append(chunk)
        }
        return data
    }

    static let backupFormat = backupArchiveFormat
    static let shareFormat = shareArchiveFormat
}
