import Foundation
import BokrdDomain

/// Runtime boundary for executing manga APK extensions.
///
/// v1 implements this via `DexExtensionRuntime` (pure-interpreted Dalvik/DEX VM).
/// A future `arm64-apple-ios` ART/JIT engine can conform to this exact protocol
/// without changing UI, database, or reader code.
public protocol ExtensionRuntime: Sendable {
    var runtimeMode: ExtensionRuntimeMode { get }

    func loadExtension(from apkURL: URL) async throws -> [LoadedMangaSource]
    func popular(sourceId: Int64, page: Int) async throws -> MediaPage
    func latest(sourceId: Int64, page: Int) async throws -> MediaPage
    func search(sourceId: Int64, query: String, page: Int, filters: [SourceFilter]) async throws -> MediaPage
    func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem
    func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter]
    func pages(sourceId: Int64, chapter: Chapter) async throws -> [MangaPage]
}

/// Pluggable slot reserved for a future Husk-style ART/JIT runtime backend.
public struct ArtJitRuntimeStub: ExtensionRuntime {
    public let runtimeMode: ExtensionRuntimeMode = .artEnhancedUnavailable

    public init() {}

    public func loadExtension(from apkURL: URL) async throws -> [LoadedMangaSource] {
        throw ExtensionError.runtimeUnavailable(.artEnhancedUnavailable)
    }

    public func popular(sourceId: Int64, page: Int) async throws -> MediaPage {
        throw ExtensionError.runtimeUnavailable(.artEnhancedUnavailable)
    }

    public func latest(sourceId: Int64, page: Int) async throws -> MediaPage {
        throw ExtensionError.runtimeUnavailable(.artEnhancedUnavailable)
    }

    public func search(sourceId: Int64, query: String, page: Int, filters: [SourceFilter]) async throws -> MediaPage {
        throw ExtensionError.runtimeUnavailable(.artEnhancedUnavailable)
    }

    public func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem {
        throw ExtensionError.runtimeUnavailable(.artEnhancedUnavailable)
    }

    public func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter] {
        throw ExtensionError.runtimeUnavailable(.artEnhancedUnavailable)
    }

    public func pages(sourceId: Int64, chapter: Chapter) async throws -> [MangaPage] {
        throw ExtensionError.runtimeUnavailable(.artEnhancedUnavailable)
    }
}
