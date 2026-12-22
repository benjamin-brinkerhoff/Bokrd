import Foundation
import BokrdDomain

public struct BokrdBackupPayload: Codable, Sendable {
    public var schemaVersion: Int
    public var exportedAt: Date
    public var categories: [BokrdDomain.Category]
    public var mediaItems: [MediaItem]
    public var chapters: [Chapter]
    public var history: [HistoryEntry]
    public var repos: [ExtensionRepo]

    public init(
        schemaVersion: Int = 1,
        exportedAt: Date = Date(),
        categories: [BokrdDomain.Category],
        mediaItems: [MediaItem],
        chapters: [Chapter],
        history: [HistoryEntry],
        repos: [ExtensionRepo]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.categories = categories
        self.mediaItems = mediaItems
        self.chapters = chapters
        self.history = history
        self.repos = repos
    }
}

public final class BackupService: Sendable {
    private let library: LibraryRepository
    private let extensions: ExtensionRepository

    public init(library: LibraryRepository, extensions: ExtensionRepository) {
        self.library = library
        self.extensions = extensions
    }

    public func exportJSON() throws -> Data {
        let items = try library.fetchLibrary()
        let itemIds = Set(items.map(\.id))
        let chapters = try items.flatMap { try library.fetchChapters(mediaItemId: $0.id) }
        let chapterIds = Set(chapters.map(\.id))
        let history = try library.fetchHistory(limit: 1000).filter {
            itemIds.contains($0.mediaItemId) && chapterIds.contains($0.chapterId)
        }
        let payload = BokrdBackupPayload(
            categories: try library.fetchCategories(),
            mediaItems: items,
            chapters: chapters,
            history: history,
            repos: try extensions.fetchRepos()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    public func importJSON(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(BokrdBackupPayload.self, from: data)
        try apply(payload: payload)
    }

    public func importTachibk(_ data: Data) throws -> TachibkImportSummary {
        let (payload, summary) = try TachibkBackupDecoder.decode(data: data)
        try apply(payload: payload)
        return summary
    }

    private func apply(payload: BokrdBackupPayload) throws {
        for category in payload.categories {
            try library.upsertCategory(category)
        }
        for item in payload.mediaItems {
            try library.upsertMediaItem(item)
        }
        try library.upsertChapters(payload.chapters)
        for entry in payload.history {
            try library.recordHistory(entry)
        }
        for repo in payload.repos {
            try extensions.upsertRepo(repo)
        }
    }
}
