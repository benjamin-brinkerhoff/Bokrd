import Foundation
import GRDB
import BokrdDomain

public final class DatabaseManager: @unchecked Sendable {
    public let dbQueue: DatabaseQueue

    public init(dbQueue: DatabaseQueue) throws {
        self.dbQueue = dbQueue
        try Self.migrator.migrate(dbQueue)
    }

    public static func inMemory() throws -> DatabaseManager {
        try DatabaseManager(dbQueue: DatabaseQueue())
    }

    public static func onDisk(url: URL) throws -> DatabaseManager {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return try DatabaseManager(dbQueue: DatabaseQueue(path: url.path))
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_initial") { db in
            try db.create(table: "categories") { t in
                t.primaryKey("id", .text)
                t.column("name", .text).notNull()
                t.column("sortOrder", .integer).notNull().defaults(to: 0)
                t.column("defaultMediaType", .text)
            }

            try db.create(table: "mediaItems") { t in
                t.primaryKey("id", .text)
                t.column("sourceId", .integer).notNull()
                t.column("mediaType", .text).notNull()
                t.column("url", .text).notNull()
                t.column("title", .text).notNull()
                t.column("author", .text)
                t.column("artist", .text)
                t.column("description", .text)
                t.column("genreJson", .text).notNull().defaults(to: "[]")
                t.column("status", .integer).notNull().defaults(to: 0)
                t.column("thumbnailUrl", .text)
                t.column("favorite", .boolean).notNull().defaults(to: false)
                t.column("categoryId", .text)
                t.column("lastReadAt", .datetime)
                t.column("updatedAt", .datetime).notNull()
                t.uniqueKey(["sourceId", "url"])
            }

            try db.create(table: "chapters") { t in
                t.primaryKey("id", .text)
                t.column("mediaItemId", .text).notNull().references("mediaItems", onDelete: .cascade)
                t.column("url", .text).notNull()
                t.column("name", .text).notNull()
                t.column("chapterNumber", .double).notNull().defaults(to: -1)
                t.column("dateUpload", .datetime)
                t.column("scanlator", .text)
                t.column("read", .boolean).notNull().defaults(to: false)
                t.column("bookmark", .boolean).notNull().defaults(to: false)
                t.column("lastPageRead", .integer).notNull().defaults(to: 0)
                t.column("downloaded", .boolean).notNull().defaults(to: false)
                t.uniqueKey(["mediaItemId", "url"])
            }

            try db.create(table: "historyEntries") { t in
                t.primaryKey("id", .text)
                t.column("chapterId", .text).notNull().references("chapters", onDelete: .cascade)
                t.column("mediaItemId", .text).notNull().references("mediaItems", onDelete: .cascade)
                t.column("readAt", .datetime).notNull()
                t.column("durationSeconds", .integer).notNull().defaults(to: 0)
            }

            try db.create(table: "extensionRepos") { t in
                t.primaryKey("id", .text)
                t.column("name", .text).notNull()
                t.column("indexUrl", .text).notNull().unique()
                t.column("kind", .text).notNull()
                t.column("enabled", .boolean).notNull().defaults(to: true)
                t.column("lastSyncedAt", .datetime)
            }

            try db.create(table: "installedExtensions") { t in
                t.primaryKey("id", .text)
                t.column("repoId", .text).notNull()
                t.column("kind", .text).notNull()
                t.column("packageName", .text).notNull().unique()
                t.column("name", .text).notNull()
                t.column("lang", .text).notNull()
                t.column("versionName", .text).notNull()
                t.column("versionCode", .integer).notNull()
                t.column("nsfw", .boolean).notNull().defaults(to: false)
                t.column("signatureSha256", .text)
                t.column("localPath", .text).notNull()
                t.column("enabled", .boolean).notNull().defaults(to: true)
                t.column("trusted", .boolean).notNull().defaults(to: false)
            }
        }

        return migrator
    }
}
