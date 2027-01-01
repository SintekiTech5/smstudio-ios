import AVFoundation
import Combine
import Foundation
import SQLite3

enum MediaCatalogStatus: String, Codable, Equatable {
    case writing
    case validating
    case saved
    case recovered
    case orphaned
    case interrupted
    case missing
    case corrupt
}

struct MediaCatalogEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let kind: MasterMediaCaptureKind
    var urlString: String
    var displayName: String
    var recordedAt: Date
    var durationSeconds: TimeInterval
    var fileSizeBytes: Int64
    var status: MediaCatalogStatus

    var url: URL { URL(fileURLWithPath: urlString) }
}

final class MediaCatalogManager: ObservableObject {
    @Published private(set) var entries: [MediaCatalogEntry] = []
    @Published private(set) var errorMessage: String?

    private let catalogURL: URL
    private let mediaRootURL: URL
    private let lock = NSRecursiveLock()
    private var database: OpaquePointer?
    private var startupReconciliationPending = true
    private let legacyJSONURL: URL
    private static let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(storageURL: URL? = nil, mediaRootURL: URL? = nil) {
        let documents = FileManager.default.urls(for: .documentDirectory,
                                                 in: .userDomainMask)[0]
        let root = documents.appendingPathComponent("SMStudio", isDirectory: true)
        self.mediaRootURL = mediaRootURL
            ?? storageURL?.deletingLastPathComponent()
            ?? root
        catalogURL = storageURL ?? root.appendingPathComponent("media-catalog.sqlite3")
        legacyJSONURL = catalogURL.deletingLastPathComponent()
            .appendingPathComponent("media-catalog.json")
        openDatabase()
        migrateLegacyCatalog()
        refresh()
    }

    deinit {
        if let database {
            sqlite3_close(database)
        }
    }

    func register(_ item: MasterMediaItem, status: MediaCatalogStatus = .saved) {
        lock.lock()
        defer { lock.unlock() }
        let existing = entries.first(where: { $0.urlString == item.url.path })
        let size = fileSize(at: item.url) ?? item.fileSizeBytes
        let entry = MediaCatalogEntry(
            id: existing?.id ?? item.id,
            kind: item.kind,
            urlString: item.url.path,
            displayName: item.displayName,
            recordedAt: item.createdAt,
            durationSeconds: existing?.durationSeconds ?? 0,
            fileSizeBytes: size,
            status: status
        )
        guard save(entry) else { return }
        loadEntries()
    }

    func entry(for url: URL) -> MediaCatalogEntry? {
        entries.first { $0.url.standardizedFileURL == url.standardizedFileURL }
    }

    private func entry(withID id: UUID) -> MediaCatalogEntry? {
        entries.first { $0.id == id }
    }

    func refresh() {
        lock.lock()
        defer { lock.unlock() }
        guard database != nil else { return }
        do {
            try FileManager.default.createDirectory(
                at: mediaRootURL.appendingPathComponent("Recordings", isDirectory: true),
                withIntermediateDirectories: true
            )
            try FileManager.default.createDirectory(
                at: mediaRootURL.appendingPathComponent("Clips", isDirectory: true),
                withIntermediateDirectories: true
            )
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        var knownPaths = Set<String>()
        let oldEntries = readEntries()
        for var entry in oldEntries {
            knownPaths.insert(entry.url.standardizedFileURL.path)
            let wasInterruptedWrite = startupReconciliationPending && entry.status == .writing
            if wasInterruptedWrite {
                entry.status = .interrupted
            }
            if !FileManager.default.fileExists(atPath: entry.url.path) {
                if !wasInterruptedWrite {
                    entry.status = .missing
                }
                entry.fileSizeBytes = 0
            } else if let size = fileSize(at: entry.url) {
                entry.fileSizeBytes = size
                if size < 100 {
                    entry.status = .corrupt
                } else if entry.status == .missing {
                    entry.status = .orphaned
                }
            }
            _ = save(entry)
        }
        startupReconciliationPending = false

        for (directoryName, kind) in [("Recordings", MasterMediaCaptureKind.recording),
                                      ("Clips", .clip)] {
            let directory = mediaRootURL.appendingPathComponent(directoryName,
                                                                 isDirectory: true)
            do {
                let urls = try FileManager.default.contentsOfDirectory(
                    at: directory,
                    includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
                    options: [.skipsHiddenFiles]
                )
                for url in urls where url.pathExtension.lowercased() == "mp4" {
                    guard knownPaths.insert(url.standardizedFileURL.path).inserted else {
                        continue
                    }
                    let values = try? url.resourceValues(forKeys: [.creationDateKey,
                                                                    .fileSizeKey])
                    let size = Int64(values?.fileSize ?? 0)
                    let orphan = MediaCatalogEntry(
                        id: UUID(),
                        kind: kind,
                        urlString: url.path,
                        displayName: url.deletingPathExtension().lastPathComponent,
                        recordedAt: values?.creationDate ?? Date(timeIntervalSince1970: 0),
                        durationSeconds: 0,
                        fileSizeBytes: size,
                        status: size < 100 ? .corrupt : .orphaned
                    )
                    _ = save(orphan)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        loadEntries()
        validatePlayableEntries()
    }

    func recover(_ entry: MediaCatalogEntry) {
        guard entry.status == .orphaned || entry.status == .interrupted else { return }
        let url = entry.url
        let entryID = entry.id
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let duration = Self.duration(for: url)
            DispatchQueue.main.async {
                guard let self,
                      let current = self.entry(withID: entryID) else { return }
                guard current.url.standardizedFileURL == url.standardizedFileURL else {
                    self.recover(current)
                    return
                }
                var updated = current
                updated.durationSeconds = duration
                updated.fileSizeBytes = self.fileSize(at: current.url) ?? 0
                updated.status = duration > 0 && updated.fileSizeBytes >= 100
                    ? .recovered
                    : .corrupt
                self.update(updated)
            }
        }
    }

    func rename(from oldURL: URL, to newURL: URL, displayName: String) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let current = readEntries().first(where: {
            $0.url.standardizedFileURL == oldURL.standardizedFileURL
        }) else {
            throw NSError(domain: "MediaCatalog", code: 3,
                          userInfo: [NSLocalizedDescriptionKey:
                            "Media metadata could not be found for rename."])
        }
        var updated = current
        updated.urlString = newURL.path
        updated.displayName = displayName
        updated.fileSizeBytes = fileSize(at: newURL) ?? current.fileSizeBytes
        guard replace(existingID: current.id, with: updated) else {
            throw NSError(domain: "MediaCatalog", code: 2,
                          userInfo: [NSLocalizedDescriptionKey:
                            errorMessage ?? "Unable to update clip metadata."])
        }
        loadEntries()
        validatePlayableEntries()
    }

    func markFinalized(at url: URL) {
        lock.lock()
        guard var entry = readEntries().first(where: {
            $0.url.standardizedFileURL == url.standardizedFileURL
        }) else {
            errorMessage = "The finalized media file is missing from the catalog."
            lock.unlock()
            return
        }
        let size = fileSize(at: url) ?? 0
        entry.fileSizeBytes = size
        entry.status = size >= 100 ? .validating : .corrupt
        if !save(entry) {
            errorMessage = "Unable to save finalized media metadata."
        }
        loadEntries()
        let entryID = entry.id
        lock.unlock()
        guard size >= 100 else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let duration = Self.duration(for: url)
            DispatchQueue.main.async {
                guard let self, var current = self.entry(withID: entryID) else { return }
                guard current.url.standardizedFileURL == url.standardizedFileURL else { return }
                current.durationSeconds = duration
                current.status = duration > 0 ? .saved : .corrupt
                self.update(current)
            }
        }
    }

    func markFailed(at url: URL) {
        lock.lock()
        defer { lock.unlock() }
        guard var entry = readEntries().first(where: {
            $0.url.standardizedFileURL == url.standardizedFileURL
        }) else { return }
        entry.fileSizeBytes = fileSize(at: url) ?? 0
        entry.status = entry.fileSizeBytes >= 100 ? .interrupted : .corrupt
        _ = save(entry)
        loadEntries()
    }

    func delete(_ entry: MediaCatalogEntry) {
        lock.lock()
        defer { lock.unlock() }
        guard let database else { return }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database,
                                 "DELETE FROM media_catalog WHERE id = ?",
                                 -1, &statement, nil) == SQLITE_OK else {
            setDatabaseError()
            return
        }
        defer { sqlite3_finalize(statement) }
        bind(entry.id.uuidString, to: 1, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            setDatabaseError()
            return
        }
        loadEntries()
    }

    private func openDatabase() {
        do {
            try FileManager.default.createDirectory(
                at: catalogURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        guard sqlite3_open_v2(catalogURL.path, &database,
                              SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
                              nil) == SQLITE_OK else {
            setDatabaseError()
            return
        }
        let schema = """
        CREATE TABLE IF NOT EXISTS media_catalog (
            id TEXT PRIMARY KEY NOT NULL,
            kind TEXT NOT NULL,
            url TEXT NOT NULL UNIQUE,
            display_name TEXT NOT NULL,
            recorded_at REAL NOT NULL,
            duration REAL NOT NULL,
            file_size INTEGER NOT NULL,
            status TEXT NOT NULL
        )
        """
        guard sqlite3_exec(database, schema, nil, nil, nil) == SQLITE_OK else {
            setDatabaseError()
            return
        }
    }

    private func migrateLegacyCatalog() {
        guard FileManager.default.fileExists(atPath: legacyJSONURL.path) else { return }
        guard database != nil else { return }
        let oldEntries: [MediaCatalogEntry]
        do {
            let data = try Data(contentsOf: legacyJSONURL)
            oldEntries = try JSONDecoder().decode([MediaCatalogEntry].self, from: data)
        } catch {
            errorMessage = "Unable to migrate the existing media catalog: \(error.localizedDescription)"
            return
        }
        lock.lock()
        defer { lock.unlock() }
        for entry in oldEntries {
            guard save(entry) else { return }
        }
        do {
            let migratedURL = legacyJSONURL.appendingPathExtension("migrated")
            if !FileManager.default.fileExists(atPath: migratedURL.path) {
                try FileManager.default.moveItem(at: legacyJSONURL, to: migratedURL)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save(_ entry: MediaCatalogEntry) -> Bool {
        guard let database else { return false }
        let sql = """
        INSERT INTO media_catalog
            (id, kind, url, display_name, recorded_at, duration, file_size, status)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(url) DO UPDATE SET
            kind = excluded.kind,
            display_name = excluded.display_name,
            recorded_at = excluded.recorded_at,
            duration = excluded.duration,
            file_size = excluded.file_size,
            status = excluded.status
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            setDatabaseError()
            return false
        }
        defer { sqlite3_finalize(statement) }
        bind(entry.id.uuidString, to: 1, in: statement)
        bind(entry.kind.rawValue, to: 2, in: statement)
        bind(entry.urlString, to: 3, in: statement)
        bind(entry.displayName, to: 4, in: statement)
        sqlite3_bind_double(statement, 5, entry.recordedAt.timeIntervalSince1970)
        sqlite3_bind_double(statement, 6, entry.durationSeconds)
        sqlite3_bind_int64(statement, 7, entry.fileSizeBytes)
        bind(entry.status.rawValue, to: 8, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            setDatabaseError()
            return false
        }
        return true
    }

    private func replace(existingID id: UUID, with entry: MediaCatalogEntry) -> Bool {
        guard let database else { return false }
        let sql = """
        UPDATE media_catalog SET
            kind = ?,
            url = ?,
            display_name = ?,
            recorded_at = ?,
            duration = ?,
            file_size = ?,
            status = ?
        WHERE id = ?
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            setDatabaseError()
            return false
        }
        defer { sqlite3_finalize(statement) }
        bind(entry.kind.rawValue, to: 1, in: statement)
        bind(entry.urlString, to: 2, in: statement)
        bind(entry.displayName, to: 3, in: statement)
        sqlite3_bind_double(statement, 4, entry.recordedAt.timeIntervalSince1970)
        sqlite3_bind_double(statement, 5, entry.durationSeconds)
        sqlite3_bind_int64(statement, 6, entry.fileSizeBytes)
        bind(entry.status.rawValue, to: 7, in: statement)
        bind(id.uuidString, to: 8, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            setDatabaseError()
            return false
        }
        return sqlite3_changes(database) == 1
    }

    private func readEntries() -> [MediaCatalogEntry] {
        guard let database else { return [] }
        let sql = """
        SELECT id, kind, url, display_name, recorded_at, duration, file_size, status
        FROM media_catalog ORDER BY recorded_at DESC
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            setDatabaseError()
            return []
        }
        defer { sqlite3_finalize(statement) }
        var result: [MediaCatalogEntry] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = text(at: 0, in: statement).flatMap(UUID.init(uuidString:)),
                  let kindRaw = text(at: 1, in: statement),
                  let kind = MasterMediaCaptureKind(rawValue: kindRaw),
                  let url = text(at: 2, in: statement),
                  let name = text(at: 3, in: statement),
                  let statusRaw = text(at: 7, in: statement),
                  let status = MediaCatalogStatus(rawValue: statusRaw) else {
                continue
            }
            result.append(MediaCatalogEntry(
                id: id,
                kind: kind,
                urlString: url,
                displayName: name,
                recordedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 4)),
                durationSeconds: sqlite3_column_double(statement, 5),
                fileSizeBytes: sqlite3_column_int64(statement, 6),
                status: status
            ))
        }
        return result
    }

    private func loadEntries() {
        entries = readEntries()
    }

    private func update(_ entry: MediaCatalogEntry) {
        lock.lock()
        defer { lock.unlock() }
        guard save(entry) else { return }
        loadEntries()
    }

    private func validatePlayableEntries() {
        let candidates = entries.filter {
            ($0.status == .validating || $0.status == .saved || $0.status == .orphaned
                || $0.status == .interrupted || $0.status == .recovered)
                && $0.durationSeconds <= 0
                && $0.fileSizeBytes >= 100
        }
        for entry in candidates {
            let url = entry.url
            let entryID = entry.id
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let duration = Self.duration(for: url)
                DispatchQueue.main.async {
                    guard let self, var current = self.entry(withID: entryID) else { return }
                    guard current.url.standardizedFileURL == url.standardizedFileURL else { return }
                    current.durationSeconds = duration
                    if duration <= 0
                        && (current.status == .saved || current.status == .recovered
                            || current.status == .validating) {
                        current.status = .corrupt
                    } else if duration > 0 && current.status == .validating {
                        current.status = .saved
                    }
                    self.update(current)
                }
            }
        }
    }

    private func bind(_ value: String, to index: Int32, in statement: OpaquePointer?) {
        sqlite3_bind_text(statement, index, value, -1, Self.sqliteTransient)
    }

    private func text(at index: Int32, in statement: OpaquePointer?) -> String? {
        guard let value = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: value)
    }

    private func fileSize(at url: URL) -> Int64? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
    }

    private func setDatabaseError() {
        if let database {
            errorMessage = String(cString: sqlite3_errmsg(database))
        } else {
            errorMessage = "Unable to access the media catalog."
        }
    }

    private static func duration(for url: URL) -> TimeInterval {
        let semaphore = DispatchSemaphore(value: 0)
        let asset = AVURLAsset(url: url)
        var duration: TimeInterval = 0
        asset.loadValuesAsynchronously(forKeys: ["duration"]) {
            var error: NSError?
            if asset.statusOfValue(forKey: "duration", error: &error) == .loaded {
                let seconds = CMTimeGetSeconds(asset.duration)
                if seconds.isFinite, seconds > 0 {
                    duration = seconds
                }
            }
            semaphore.signal()
        }
        guard semaphore.wait(timeout: .now() + 5) == .success else { return 0 }
        return duration
    }
}
