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
        let json = try decodeObject(raw, fallback: "loadExtensionJar(\(pkgKey))")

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
            "Bokrd+ JVM loaded \(pkgKey) (\(scanned) classes scanned), but no Tachiyomi/Mihon sources could be instantiated.\(warnText)"
        )
    }

    public func popular(sourceId: Int64, page: Int) async throws -> MediaPage {
        let raw = try bridge.dispatch(action: "popular", payloadJSON: "{\"sourceId\":\(sourceId),\"page\":\(page)}")
        return try decodeMediaPage(raw, sourceId: sourceId, fallback: "popular")
    }

    public func latest(sourceId: Int64, page: Int) async throws -> MediaPage {
        let raw = try bridge.dispatch(action: "latest", payloadJSON: "{\"sourceId\":\(sourceId),\"page\":\(page)}")
        return try decodeMediaPage(raw, sourceId: sourceId, fallback: "latest")
    }

    public func search(sourceId: Int64, query: String, page: Int, filters: [SourceFilter]) async throws -> MediaPage {
        let escaped = escapeJSON(query)
        let raw = try bridge.dispatch(action: "search", payloadJSON: "{\"sourceId\":\(sourceId),\"query\":\"\(escaped)\",\"page\":\(page)}")
        return try decodeMediaPage(raw, sourceId: sourceId, fallback: "search")
    }

    public func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem {
        let payload = "{\"sourceId\":\(sourceId),\"url\":\"\(escapeJSON(item.url))\",\"title\":\"\(escapeJSON(item.title))\"}"
        let raw = try bridge.dispatch(action: "details", payloadJSON: payload)
        let json = try decodeObject(raw, fallback: "details")
        guard let d = json["item"] as? [String: Any] else { return item }
        var updated = item
        if let t = d["title"] as? String, !t.isEmpty { updated.title = t }
        if let thumb = d["thumbnailUrl"] as? String, !thumb.isEmpty { updated.thumbnailUrl = thumb }
        if let author = d["author"] as? String, !author.isEmpty { updated.author = author }
        if let artist = d["artist"] as? String, !artist.isEmpty { updated.artist = artist }
        if let desc = d["description"] as? String, !desc.isEmpty { updated.description = desc }
        if let genre = d["genre"] as? String, !genre.isEmpty {
            updated.genres = genre.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        return updated
    }

    public func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter] {
        let payload = "{\"sourceId\":\(sourceId),\"url\":\"\(escapeJSON(item.url))\",\"title\":\"\(escapeJSON(item.title))\"}"
        let raw = try bridge.dispatch(action: "chapters", payloadJSON: payload)
        let json = try decodeObject(raw, fallback: "chapters")
        let rawChapters = json["chapters"] as? [[String: Any]] ?? []
        let mapped: [Chapter] = rawChapters.enumerated().map { idx, ch in
            let url = ch["url"] as? String ?? ""
            let name = ch["name"] as? String ?? "Chapter \(idx + 1)"
            let num = (ch["chapterNumber"] as? NSNumber)?.doubleValue ?? -1
            let scanlator = ch["scanlator"] as? String
            return Chapter(
                id: "\(item.id)::\(url)",
                mediaItemId: item.id,
                url: url,
                name: name,
                chapterNumber: num,
                scanlator: (scanlator?.isEmpty == true) ? nil : scanlator
            )
        }
        return mapped.sorted { a, b in
            if a.chapterNumber >= 0 && b.chapterNumber >= 0 && a.chapterNumber != b.chapterNumber {
                return a.chapterNumber < b.chapterNumber
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    public func pages(sourceId: Int64, chapter: Chapter) async throws -> [MangaPage] {
        let payload = "{\"sourceId\":\(sourceId),\"url\":\"\(escapeJSON(chapter.url))\",\"name\":\"\(escapeJSON(chapter.name))\"}"
        let raw = try bridge.dispatch(action: "pages", payloadJSON: payload)
        let json = try decodeObject(raw, fallback: "pages")
        let rawPages = json["pages"] as? [[String: Any]] ?? []
        return rawPages.enumerated().map { idx, p in
            let pIndex = (p["index"] as? NSNumber)?.intValue ?? idx
            let url = p["url"] as? String ?? ""
            let imageUrl = p["imageUrl"] as? String
            return MangaPage(
                index: pIndex,
                url: url,
                imageUrl: (imageUrl?.isEmpty == true) ? nil : imageUrl
            )
        }
    }

    public func novelChapterText(sourceId: Int64, chapter: Chapter) async throws -> String {
        let payload = "{\"sourceId\":\(sourceId),\"url\":\"\(escapeJSON(chapter.url))\",\"name\":\"\(escapeJSON(chapter.name))\"}"
        let raw = try bridge.dispatch(action: "pageText", payloadJSON: payload)
        let json = try decodeObject(raw, fallback: "pageText")
        return json["text"] as? String ?? ""
    }

    private func decodeMediaPage(_ raw: String, sourceId: Int64, fallback: String) throws -> MediaPage {
        let json = try decodeObject(raw, fallback: fallback)
        let hasNext = (json["hasNextPage"] as? Bool) ?? false
        let rawItems = json["items"] as? [[String: Any]] ?? []
        let items: [MediaItem] = rawItems.map { d in
            let url = d["url"] as? String ?? ""
            let title = d["title"] as? String ?? ""
            let thumb = d["thumbnailUrl"] as? String
            let author = d["author"] as? String
            let artist = d["artist"] as? String
            let desc = d["description"] as? String
            let genre = d["genre"] as? String ?? ""
            return MediaItem(
                id: "\(sourceId)::\(url)",
                sourceId: sourceId,
                mediaType: .manga,
                url: url,
                title: title,
                author: (author?.isEmpty == true) ? nil : author,
                artist: (artist?.isEmpty == true) ? nil : artist,
                description: (desc?.isEmpty == true) ? nil : desc,
                genres: genre.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
                thumbnailUrl: (thumb?.isEmpty == true) ? nil : thumb
            )
        }
        return MediaPage(items: items, hasNextPage: hasNext)
    }

    private func decodeObject(_ raw: String, fallback: String) throws -> [String: Any] {
        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw ExtensionError.parseError("JVM \(fallback) returned invalid JSON: \(raw)")
        }
        if (json["ok"] as? Bool) != true {
            throw ExtensionError.parseError(json["error"] as? String ?? "JVM \(fallback) failed")
        }
        return json
    }

    private func escapeJSON(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }
}
