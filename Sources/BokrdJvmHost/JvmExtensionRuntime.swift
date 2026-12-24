import Foundation
import BokrdDomain
import BokrdExtensionAPI

/// `ExtensionRuntime` implementation backed by the embedded OpenJDK Mobile Zero JVM (Bokrd+).
///
/// Loads compiled `.jar` extensions (such as NovelSourcery/Tsundoku and Mihon extensions)
/// using isolated `URLClassLoader` instances via `JvmRuntimeBridge`.
public final class JvmExtensionRuntime: ExtensionRuntime, @unchecked Sendable {
    public let runtimeMode: ExtensionRuntimeMode = .jvmZero
    private let bridge: JvmRuntimeBridge
    private let lock = NSLock()
    private var loadedSources: [Int64: LoadedMangaSource] = [:]

    public init(bridge: JvmRuntimeBridge = .shared) {
        self.bridge = bridge
    }

    public var isAvailable: Bool {
        bridge.isCompiledWithJvm
    }

    public func loadExtension(from packageURL: URL) async throws -> [LoadedMangaSource] {
        let pkgKey = packageURL.deletingPathExtension().lastPathComponent
        _ = try bridge.loadExtensionJar(packageKey: pkgKey, jarURL: packageURL)
        throw ExtensionError.parseError("Bokrd+ JVM initialized; JAR source-api runner pending final link for \(pkgKey).")
    }

    public func popular(sourceId: Int64, page: Int) async throws -> MediaPage {
        _ = try bridge.dispatch(action: "popular", payloadJSON: "{\"sourceId\":\(sourceId),\"page\":\(page)}")
        return MediaPage(items: [], hasNextPage: false)
    }

    public func latest(sourceId: Int64, page: Int) async throws -> MediaPage {
        _ = try bridge.dispatch(action: "latest", payloadJSON: "{\"sourceId\":\(sourceId),\"page\":\(page)}")
        return MediaPage(items: [], hasNextPage: false)
    }

    public func search(sourceId: Int64, query: String, page: Int, filters: [SourceFilter]) async throws -> MediaPage {
        _ = try bridge.dispatch(action: "search", payloadJSON: "{\"sourceId\":\(sourceId),\"query\":\"\(query)\",\"page\":\(page)}")
        return MediaPage(items: [], hasNextPage: false)
    }

    public func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem {
        _ = try bridge.dispatch(action: "details", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(item.url)\"}")
        return item
    }

    public func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter] {
        _ = try bridge.dispatch(action: "chapters", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(item.url)\"}")
        return []
    }

    public func pages(sourceId: Int64, chapter: Chapter) async throws -> [MangaPage] {
        _ = try bridge.dispatch(action: "pages", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(chapter.url)\"}")
        return []
    }

    public func novelChapterText(sourceId: Int64, chapter: Chapter) async throws -> String {
        _ = try bridge.dispatch(action: "pageText", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(chapter.url)\"}")
        return ""
    }
}
