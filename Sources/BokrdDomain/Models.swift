import Foundation

public enum MediaType: String, Codable, CaseIterable, Sendable {
    case manga
    case novel
}

public enum MediaStatus: Int, Codable, CaseIterable, Sendable {
    case unknown = 0
    case ongoing = 1
    case completed = 2
    case licensed = 3
    case publishingFinished = 4
    case cancelled = 5
    case onHiatus = 6

    public var displayName: String {
        switch self {
        case .unknown: return "Unknown"
        case .ongoing: return "Ongoing"
        case .completed: return "Completed"
        case .licensed: return "Licensed"
        case .publishingFinished: return "Publishing Finished"
        case .cancelled: return "Cancelled"
        case .onHiatus: return "On Hiatus"
        }
    }
}

public enum RepoKind: String, Codable, CaseIterable, Sendable {
    case mangaApk
    case novelJs

    public var mediaType: MediaType {
        switch self {
        case .mangaApk: return .manga
        case .novelJs: return .novel
        }
    }
}

public struct MediaItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var sourceId: Int64
    public var mediaType: MediaType
    public var url: String
    public var title: String
    public var author: String?
    public var artist: String?
    public var description: String?
    public var genre: [String]
    public var status: MediaStatus
    public var thumbnailUrl: String?
    public var favorite: Bool
    public var categoryId: String?
    public var lastReadAt: Date?
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        sourceId: Int64,
        mediaType: MediaType,
        url: String,
        title: String,
        author: String? = nil,
        artist: String? = nil,
        description: String? = nil,
        genre: [String] = [],
        status: MediaStatus = .unknown,
        thumbnailUrl: String? = nil,
        favorite: Bool = false,
        categoryId: String? = nil,
        lastReadAt: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.sourceId = sourceId
        self.mediaType = mediaType
        self.url = url
        self.title = title
        self.author = author
        self.artist = artist
        self.description = description
        self.genre = genre
        self.status = status
        self.thumbnailUrl = thumbnailUrl
        self.favorite = favorite
        self.categoryId = categoryId
        self.lastReadAt = lastReadAt
        self.updatedAt = updatedAt
    }
}

public struct Chapter: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var mediaItemId: String
    public var url: String
    public var name: String
    public var chapterNumber: Double
    public var dateUpload: Date?
    public var scanlator: String?
    public var read: Bool
    public var bookmark: Bool
    /// Page index for manga, or scroll progress percentage (0..100) for novels.
    public var lastPageRead: Int
    public var downloaded: Bool

    public init(
        id: String = UUID().uuidString,
        mediaItemId: String,
        url: String,
        name: String,
        chapterNumber: Double = -1,
        dateUpload: Date? = nil,
        scanlator: String? = nil,
        read: Bool = false,
        bookmark: Bool = false,
        lastPageRead: Int = 0,
        downloaded: Bool = false
    ) {
        self.id = id
        self.mediaItemId = mediaItemId
        self.url = url
        self.name = name
        self.chapterNumber = chapterNumber
        self.dateUpload = dateUpload
        self.scanlator = scanlator
        self.read = read
        self.bookmark = bookmark
        self.lastPageRead = lastPageRead
        self.downloaded = downloaded
    }
}

public struct MangaPage: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: Int { index }
    public var index: Int
    public var url: String
    public var imageUrl: String?
    public var headers: [String: String]

    public init(index: Int, url: String, imageUrl: String? = nil, headers: [String: String] = [:]) {
        self.index = index
        self.url = url
        self.imageUrl = imageUrl
        self.headers = headers
    }
}

public struct Category: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var sortOrder: Int
    public var defaultMediaType: MediaType?

    public init(
        id: String = UUID().uuidString,
        name: String,
        sortOrder: Int = 0,
        defaultMediaType: MediaType? = nil
    ) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
        self.defaultMediaType = defaultMediaType
    }
}

public struct ExtensionRepo: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var indexUrl: String
    public var kind: RepoKind
    public var enabled: Bool
    public var lastSyncedAt: Date?

    public init(
        id: String = UUID().uuidString,
        name: String,
        indexUrl: String,
        kind: RepoKind,
        enabled: Bool = true,
        lastSyncedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.indexUrl = indexUrl
        self.kind = kind
        self.enabled = enabled
        self.lastSyncedAt = lastSyncedAt
    }
}

public struct InstalledExtension: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var repoId: String
    public var kind: RepoKind
    public var packageName: String
    public var name: String
    public var lang: String
    public var versionName: String
    public var versionCode: Int
    public var nsfw: Bool
    public var signatureSha256: String?
    public var localPath: String
    public var enabled: Bool
    public var trusted: Bool

    public init(
        id: String = UUID().uuidString,
        repoId: String,
        kind: RepoKind,
        packageName: String,
        name: String,
        lang: String,
        versionName: String,
        versionCode: Int,
        nsfw: Bool = false,
        signatureSha256: String? = nil,
        localPath: String,
        enabled: Bool = true,
        trusted: Bool = false
    ) {
        self.id = id
        self.repoId = repoId
        self.kind = kind
        self.packageName = packageName
        self.name = name
        self.lang = lang
        self.versionName = versionName
        self.versionCode = versionCode
        self.nsfw = nsfw
        self.signatureSha256 = signatureSha256
        self.localPath = localPath
        self.enabled = enabled
        self.trusted = trusted
    }
}

public struct HistoryEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var chapterId: String
    public var mediaItemId: String
    public var readAt: Date
    public var durationSeconds: Int

    public init(
        id: String = UUID().uuidString,
        chapterId: String,
        mediaItemId: String,
        readAt: Date = Date(),
        durationSeconds: Int = 0
    ) {
        self.id = id
        self.chapterId = chapterId
        self.mediaItemId = mediaItemId
        self.readAt = readAt
        self.durationSeconds = durationSeconds
    }
}

public struct DownloadTask: Identifiable, Codable, Equatable, Sendable {
    public enum State: String, Codable, Sendable {
        case queued
        case downloading
        case completed
        case failed
    }

    public var id: String
    public var mediaItemId: String
    public var chapterId: String
    public var chapterName: String
    public var mediaTitle: String
    public var state: State
    public var progress: Double
    public var errorMessage: String?

    public init(
        id: String = UUID().uuidString,
        mediaItemId: String,
        chapterId: String,
        chapterName: String,
        mediaTitle: String,
        state: State = .queued,
        progress: Double = 0,
        errorMessage: String? = nil
    ) {
        self.id = id
        self.mediaItemId = mediaItemId
        self.chapterId = chapterId
        self.chapterName = chapterName
        self.mediaTitle = mediaTitle
        self.state = state
        self.progress = progress
        self.errorMessage = errorMessage
    }
}
