import Foundation
import GRDB
import BokrdDomain

// MARK: - GRDB Record Adapters

struct CategoryRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "categories"
    var id: String
    var name: String
    var sortOrder: Int
    var defaultMediaType: String?

    init(from domain: Category) {
        self.id = domain.id
        self.name = domain.name
        self.sortOrder = domain.sortOrder
        self.defaultMediaType = domain.defaultMediaType?.rawValue
    }

    func toDomain() -> Category {
        Category(
            id: id,
            name: name,
            sortOrder: sortOrder,
            defaultMediaType: defaultMediaType.flatMap(MediaType.init(rawValue:))
        )
    }
}

struct MediaItemRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "mediaItems"
    var id: String
    var sourceId: Int64
    var mediaType: String
    var url: String
    var title: String
    var author: String?
    var artist: String?
    var description: String?
    var genreJson: String
    var status: Int
    var thumbnailUrl: String?
    var favorite: Bool
    var categoryId: String?
    var lastReadAt: Date?
    var updatedAt: Date

    init(from domain: MediaItem) {
        self.id = domain.id
        self.sourceId = domain.sourceId
        self.mediaType = domain.mediaType.rawValue
        self.url = domain.url
        self.title = domain.title
        self.author = domain.author
        self.artist = domain.artist
        self.description = domain.description
        self.genreJson = (try? String(data: JSONEncoder().encode(domain.genre), encoding: .utf8)) ?? "[]"
        self.status = domain.status.rawValue
        self.thumbnailUrl = domain.thumbnailUrl
        self.favorite = domain.favorite
        self.categoryId = domain.categoryId
        self.lastReadAt = domain.lastReadAt
        self.updatedAt = domain.updatedAt
    }

    func toDomain() -> MediaItem {
        let genres = (try? JSONDecoder().decode([String].self, from: Data(genreJson.utf8))) ?? []
        return MediaItem(
            id: id,
            sourceId: sourceId,
            mediaType: MediaType(rawValue: mediaType) ?? .manga,
            url: url,
            title: title,
            author: author,
            artist: artist,
            description: description,
            genre: genres,
            status: MediaStatus(rawValue: status) ?? .unknown,
            thumbnailUrl: thumbnailUrl,
            favorite: favorite,
            categoryId: categoryId,
            lastReadAt: lastReadAt,
            updatedAt: updatedAt
        )
    }
}

struct ChapterRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "chapters"
    var id: String
    var mediaItemId: String
    var url: String
    var name: String
    var chapterNumber: Double
    var dateUpload: Date?
    var scanlator: String?
    var read: Bool
    var bookmark: Bool
    var lastPageRead: Int
    var downloaded: Bool

    init(from domain: Chapter) {
        self.id = domain.id
        self.mediaItemId = domain.mediaItemId
        self.url = domain.url
        self.name = domain.name
        self.chapterNumber = domain.chapterNumber
        self.dateUpload = domain.dateUpload
        self.scanlator = domain.scanlator
        self.read = domain.read
        self.bookmark = domain.bookmark
        self.lastPageRead = domain.lastPageRead
        self.downloaded = domain.downloaded
    }

    func toDomain() -> Chapter {
        Chapter(
            id: id,
            mediaItemId: mediaItemId,
            url: url,
            name: name,
            chapterNumber: chapterNumber,
            dateUpload: dateUpload,
            scanlator: scanlator,
            read: read,
            bookmark: bookmark,
            lastPageRead: lastPageRead,
            downloaded: downloaded
        )
    }
}

struct HistoryRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "historyEntries"
    var id: String
    var chapterId: String
    var mediaItemId: String
    var readAt: Date
    var durationSeconds: Int

    init(from domain: HistoryEntry) {
        self.id = domain.id
        self.chapterId = domain.chapterId
        self.mediaItemId = domain.mediaItemId
        self.readAt = domain.readAt
        self.durationSeconds = domain.durationSeconds
    }

    func toDomain() -> HistoryEntry {
        HistoryEntry(id: id, chapterId: chapterId, mediaItemId: mediaItemId, readAt: readAt, durationSeconds: durationSeconds)
    }
}

struct ExtensionRepoRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "extensionRepos"
    var id: String
    var name: String
    var indexUrl: String
    var kind: String
    var enabled: Bool
    var lastSyncedAt: Date?

    init(from domain: ExtensionRepo) {
        self.id = domain.id
        self.name = domain.name
        self.indexUrl = domain.indexUrl
        self.kind = domain.kind.rawValue
        self.enabled = domain.enabled
        self.lastSyncedAt = domain.lastSyncedAt
    }

    func toDomain() -> ExtensionRepo {
        ExtensionRepo(
            id: id,
            name: name,
            indexUrl: indexUrl,
            kind: RepoKind(rawValue: kind) ?? .mangaApk,
            enabled: enabled,
            lastSyncedAt: lastSyncedAt
        )
    }
}

struct InstalledExtensionRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "installedExtensions"
    var id: String
    var repoId: String
    var kind: String
    var packageName: String
    var name: String
    var lang: String
    var versionName: String
    var versionCode: Int
    var nsfw: Bool
    var signatureSha256: String?
    var localPath: String
    var enabled: Bool
    var trusted: Bool

    init(from domain: InstalledExtension) {
        self.id = domain.id
        self.repoId = domain.repoId
        self.kind = domain.kind.rawValue
        self.packageName = domain.packageName
        self.name = domain.name
        self.lang = domain.lang
        self.versionName = domain.versionName
        self.versionCode = domain.versionCode
        self.nsfw = domain.nsfw
        self.signatureSha256 = domain.signatureSha256
        self.localPath = domain.localPath
        self.enabled = domain.enabled
        self.trusted = domain.trusted
    }

    func toDomain() -> InstalledExtension {
        InstalledExtension(
            id: id,
            repoId: repoId,
            kind: RepoKind(rawValue: kind) ?? .mangaApk,
            packageName: packageName,
            name: name,
            lang: lang,
            versionName: versionName,
            versionCode: versionCode,
            nsfw: nsfw,
            signatureSha256: signatureSha256,
            localPath: localPath,
            enabled: enabled,
            trusted: trusted
        )
    }
}

// MARK: - Repositories

public final class LibraryRepository: Sendable {
    private let db: DatabaseManager

    public init(db: DatabaseManager) {
        self.db = db
    }

    public func upsertMediaItem(_ item: MediaItem) throws {
        try db.dbQueue.write { conn in
            try MediaItemRecord(from: item).save(conn)
        }
    }

    public func fetchLibrary(mediaType: MediaType? = nil) throws -> [MediaItem] {
        try db.dbQueue.read { conn in
            var request = MediaItemRecord.filter(Column("favorite") == true)
            if let mediaType {
                request = request.filter(Column("mediaType") == mediaType.rawValue)
            }
            return try request.order(Column("title").asc).fetchAll(conn).map { $0.toDomain() }
        }
    }

    public func fetchRecentlyRead(limit: Int = 20) throws -> [MediaItem] {
        try db.dbQueue.read { conn in
            try MediaItemRecord
                .filter(Column("lastReadAt") != nil)
                .order(Column("lastReadAt").desc)
                .limit(limit)
                .fetchAll(conn)
                .map { $0.toDomain() }
        }
    }

    public func fetchMediaItem(id: String) throws -> MediaItem? {
        try db.dbQueue.read { conn in
            try MediaItemRecord.fetchOne(conn, key: id)?.toDomain()
        }
    }

    public func setFavorite(id: String, favorite: Bool) throws {
        try db.dbQueue.write { conn in
            if var record = try MediaItemRecord.fetchOne(conn, key: id) {
                record.favorite = favorite
                record.updatedAt = Date()
                try record.update(conn)
            }
        }
    }

    public func upsertChapters(_ chapters: [Chapter]) throws {
        try db.dbQueue.write { conn in
            for chapter in chapters {
                try ChapterRecord(from: chapter).save(conn)
            }
        }
    }

    public func fetchChapters(mediaItemId: String) throws -> [Chapter] {
        try db.dbQueue.read { conn in
            try ChapterRecord
                .filter(Column("mediaItemId") == mediaItemId)
                .order(Column("chapterNumber").desc)
                .fetchAll(conn)
                .map { $0.toDomain() }
        }
    }

    public func updateChapterProgress(chapterId: String, lastPageRead: Int, read: Bool) throws {
        try db.dbQueue.write { conn in
            if var chapter = try ChapterRecord.fetchOne(conn, key: chapterId) {
                chapter.lastPageRead = lastPageRead
                chapter.read = read
                try chapter.update(conn)
                if var item = try MediaItemRecord.fetchOne(conn, key: chapter.mediaItemId) {
                    item.lastReadAt = Date()
                    item.updatedAt = Date()
                    try item.update(conn)
                }
            }
        }
    }

    public func fetchRecentUpdates(limit: Int = 50) throws -> [Chapter] {
        try db.dbQueue.read { conn in
            try ChapterRecord
                .order(Column("dateUpload").desc)
                .limit(limit)
                .fetchAll(conn)
                .map { $0.toDomain() }
        }
    }

    public func upsertCategory(_ category: Category) throws {
        try db.dbQueue.write { conn in
            try CategoryRecord(from: category).save(conn)
        }
    }

    public func fetchCategories() throws -> [Category] {
        try db.dbQueue.read { conn in
            try CategoryRecord.order(Column("sortOrder").asc).fetchAll(conn).map { $0.toDomain() }
        }
    }

    public func deleteCategory(id: String) throws {
        try db.dbQueue.write { conn in
            _ = try CategoryRecord.deleteOne(conn, key: id)
        }
    }

    public func recordHistory(_ entry: HistoryEntry) throws {
        try db.dbQueue.write { conn in
            try HistoryRecord(from: entry).save(conn)
        }
    }

    public func fetchHistory(limit: Int = 100) throws -> [HistoryEntry] {
        try db.dbQueue.read { conn in
            try HistoryRecord.order(Column("readAt").desc).limit(limit).fetchAll(conn).map { $0.toDomain() }
        }
    }
}

public final class ExtensionRepository: Sendable {
    private let db: DatabaseManager

    public init(db: DatabaseManager) {
        self.db = db
    }

    public func upsertRepo(_ repo: ExtensionRepo) throws {
        try db.dbQueue.write { conn in
            try ExtensionRepoRecord(from: repo).save(conn)
        }
    }

    public func fetchRepos(kind: RepoKind? = nil) throws -> [ExtensionRepo] {
        try db.dbQueue.read { conn in
            var request = ExtensionRepoRecord.all()
            if let kind {
                request = request.filter(Column("kind") == kind.rawValue)
            }
            return try request.order(Column("name").asc).fetchAll(conn).map { $0.toDomain() }
        }
    }

    public func deleteRepo(id: String) throws {
        try db.dbQueue.write { conn in
            _ = try ExtensionRepoRecord.deleteOne(conn, key: id)
        }
    }

    /// Inserts or updates an installed extension.
    /// If an existing extension's `signatureSha256` changes on update, `trusted` is reset to `false`.
    public func upsertExtension(_ ext: InstalledExtension) throws -> InstalledExtension {
        try db.dbQueue.write { conn in
            var updated = ext
            if let existing = try InstalledExtensionRecord
                .filter(Column("packageName") == ext.packageName)
                .fetchOne(conn)
            {
                updated.id = existing.id
                if let oldSig = existing.signatureSha256,
                   let newSig = ext.signatureSha256,
                   oldSig != newSig
                {
                    updated.trusted = false
                } else {
                    updated.trusted = existing.trusted && ext.trusted
                }
            }
            try InstalledExtensionRecord(from: updated).save(conn)
            return updated
        }
    }

    public func setExtensionTrusted(packageName: String, trusted: Bool) throws {
        try db.dbQueue.write { conn in
            if var record = try InstalledExtensionRecord
                .filter(Column("packageName") == packageName)
                .fetchOne(conn)
            {
                record.trusted = trusted
                try record.update(conn)
            }
        }
    }

    public func fetchInstalledExtensions(kind: RepoKind? = nil) throws -> [InstalledExtension] {
        try db.dbQueue.read { conn in
            var request = InstalledExtensionRecord.all()
            if let kind {
                request = request.filter(Column("kind") == kind.rawValue)
            }
            return try request.order(Column("name").asc).fetchAll(conn).map { $0.toDomain() }
        }
    }

    public func deleteExtension(packageName: String) throws {
        try db.dbQueue.write { conn in
            _ = try InstalledExtensionRecord
                .filter(Column("packageName") == packageName)
                .deleteAll(conn)
        }
    }
}
