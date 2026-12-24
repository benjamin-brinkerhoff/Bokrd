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

    public func runtimeInfoJSON() throws -> String {
        try bridge.runtimeInfo()
    }

    public func loadExtension(from packageURL: URL) async throws -> [LoadedMangaSource] {
        let pkgKey = packageURL.deletingPathExtension().lastPathComponent
        let raw = try bridge.loadExtensionJar(packageKey: pkgKey, jarURL: packageURL)

        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw ExtensionError.parseError("Unexpected JVM loadExtensionJar response for \(pkgKey): \(raw)")
        }

        guard (json["ok"] as? Bool) == true else {
            let err = json["error"] as? String ?? "Unknown JVM error"
            throw ExtensionError.parseError("JVM failed to load \(pkgKey): \(err)")
        }

        let rawSources = json["sources"] as? [[String: Any]] ?? []
        var parsed: [LoadedMangaSource] = []
        for entry in rawSources {
            let id = (entry["id"] as? NSNumber)?.int64Value ?? Int64(pkgKey.hashValue)
            let name = entry["name"] as? String ?? pkgKey
            let lang = entry["lang"] as? String ?? "all"
            let baseUrl = entry["baseUrl"] as? String ?? ""
            let supportsLatest = entry["supportsLatest"] as? Bool ?? false
            let className = entry["className"] as? String ?? pkgKey
            let src = LoadedMangaSource(
                id: id,
                name: name,
                lang: lang,
                baseUrl: baseUrl,
                supportsLatest: supportsLatest,
                isNsfw: false,
                className: className
            )
            parsed.append(src)
        }

        if !parsed.isEmpty {
            lock.withLock {
                for src in parsed {
                    loadedSources[src.id] = src
                }
            }
            return parsed
        }

        let scanned = (json["scannedClasses"] as? NSNumber)?.intValue ?? 0
        let warnings = (json["warnings"] as? [String]) ?? []
        let warnText = warnings.isEmpty ? "" : " Warnings: \(warnings.joined(separator: "; "))"
        throw ExtensionError.parseError(
            "Bokrd+ JVM loaded \(pkgKey) (\(scanned) classes scanned), but no Tachiyomi/Mihon sources could be instantiated yet.\(warnText)"
        )
    }

    public func popular(sourceId: Int64, page: Int) async throws -> MediaPage {
        let raw = try bridge.dispatch(action: "popular", payloadJSON: "{\"sourceId\":\(sourceId),\"page\":\(page)}")
        try throwIfError(raw, fallback: "popular")
        return MediaPage(items: [], hasNextPage: false)
    }

    public func latest(sourceId: Int64, page: Int) async throws -> MediaPage {
        let raw = try bridge.dispatch(action: "latest", payloadJSON: "{\"sourceId\":\(sourceId),\"page\":\(page)}")
        try throwIfError(raw, fallback: "latest")
        return MediaPage(items: [], hasNextPage: false)
    }

    public func search(sourceId: Int64, query: String, page: Int, filters: [SourceFilter]) async throws -> MediaPage {
        let escaped = escapeJSON(query)
        let raw = try bridge.dispatch(action: "search", payloadJSON: "{\"sourceId\":\(sourceId),\"query\":\"\(escaped)\",\"page\":\(page)}")
        try throwIfError(raw, fallback: "search")
        return MediaPage(items: [], hasNextPage: false)
    }

    public func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem {
        let escaped = escapeJSON(item.url)
        let raw = try bridge.dispatch(action: "details", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(escaped)\"}")
        try throwIfError(raw, fallback: "details")
        return item
    }

    public func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter] {
        let escaped = escapeJSON(item.url)
        let raw = try bridge.dispatch(action: "chapters", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(escaped)\"}")
        try throwIfError(raw, fallback: "chapters")
        return []
    }

    public func pages(sourceId: Int64, chapter: Chapter) async throws -> [MangaPage] {
        let escaped = escapeJSON(chapter.url)
        let raw = try bridge.dispatch(action: "pages", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(escaped)\"}")
        try throwIfError(raw, fallback: "pages")
        return []
    }

    public func novelChapterText(sourceId: Int64, chapter: Chapter) async throws -> String {
        let escaped = escapeJSON(chapter.url)
        let raw = try bridge.dispatch(action: "pageText", payloadJSON: "{\"sourceId\":\(sourceId),\"url\":\"\(escaped)\"}")
        try throwIfError(raw, fallback: "pageText")
        return ""
    }

    private func throwIfError(_ raw: String, fallback: String) throws {
        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw ExtensionError.parseError("JVM \(fallback) returned invalid JSON: \(raw)")
        }
        if (json["ok"] as? Bool) != true {
            throw ExtensionError.parseError(json["error"] as? String ?? "JVM \(fallback) failed")
        }
    }

    private func escapeJSON(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }
}
