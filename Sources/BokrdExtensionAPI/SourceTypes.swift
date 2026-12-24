import Foundation
import BokrdDomain

public enum ExtensionRuntimeMode: String, Codable, CaseIterable, Sendable {
    case standardInterpreter
    case jvmZero
    case artEnhancedUnavailable

    public var displayName: String {
        switch self {
        case .standardInterpreter: return "Standard (No-JIT Interpreter)"
        case .jvmZero: return "Bokrd+ (Embedded OpenJDK Zero JVM)"
        case .artEnhancedUnavailable: return "Enhanced (ART/JIT — Coming Soon)"
        }
    }
}

public struct LoadedMangaSource: Identifiable, Equatable, Hashable, Sendable {
    public var id: Int64
    public var name: String
    public var lang: String
    public var baseUrl: String
    public var supportsLatest: Bool
    public var isNsfw: Bool
    public var className: String

    public init(
        id: Int64,
        name: String,
        lang: String,
        baseUrl: String,
        supportsLatest: Bool = false,
        isNsfw: Bool = false,
        className: String = ""
    ) {
        self.id = id
        self.name = name
        self.lang = lang
        self.baseUrl = baseUrl
        self.supportsLatest = supportsLatest
        self.isNsfw = isNsfw
        self.className = className
    }
}

public struct LoadedNovelSource: Identifiable, Equatable, Hashable, Sendable {
    public var id: Int64
    public var pluginId: String
    public var name: String
    public var lang: String
    public var siteUrl: String
    public var iconUrl: String?
    public var version: String

    public init(
        id: Int64,
        pluginId: String,
        name: String,
        lang: String,
        siteUrl: String,
        iconUrl: String? = nil,
        version: String = "1.0.0"
    ) {
        self.id = id
        self.pluginId = pluginId
        self.name = name
        self.lang = lang
        self.siteUrl = siteUrl
        self.iconUrl = iconUrl
        self.version = version
    }
}

public struct MediaPage: Equatable, Sendable {
    public var items: [MediaItem]
    public var hasNextPage: Bool

    public init(items: [MediaItem], hasNextPage: Bool) {
        self.items = items
        self.hasNextPage = hasNextPage
    }
}

public enum SourceFilter: Equatable, Sendable {
    case text(name: String, value: String)
    case checkbox(name: String, state: Bool)
    case select(name: String, options: [String], selectedIndex: Int)
    case triState(name: String, state: Int)
    case sort(name: String, options: [String], selectedIndex: Int, ascending: Bool)
    case group(name: String, filters: [SourceFilter])
}
