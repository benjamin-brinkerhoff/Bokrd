import Foundation
import BokrdExtensionAPI

public struct MangaRepoSource: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var lang: String
    public var id: String
    public var baseUrl: String

    public init(name: String, lang: String, id: String, baseUrl: String) {
        self.name = name
        self.lang = lang
        self.id = id
        self.baseUrl = baseUrl
    }
}

public struct MangaRepoEntry: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var pkg: String
    public var apk: String
    public var lang: String
    public var code: Int
    public var version: String
    public var nsfw: Int
    public var sources: [MangaRepoSource]
    public var apkDownloadUrl: URL?
    public var jarDownloadUrl: URL?
    public var iconUrl: URL?

    public var isNsfw: Bool { nsfw != 0 }

    public init(
        name: String,
        pkg: String,
        apk: String,
        lang: String,
        code: Int,
        version: String,
        nsfw: Int = 0,
        sources: [MangaRepoSource] = [],
        apkDownloadUrl: URL? = nil,
        jarDownloadUrl: URL? = nil,
        iconUrl: URL? = nil
    ) {
        self.name = name
        self.pkg = pkg
        self.apk = apk
        self.lang = lang
        self.code = code
        self.version = version
        self.nsfw = nsfw
        self.sources = sources
        self.apkDownloadUrl = apkDownloadUrl
        self.jarDownloadUrl = jarDownloadUrl
        self.iconUrl = iconUrl
    }

    enum CodingKeys: String, CodingKey {
        case name, pkg, apk, lang, code, version, nsfw, sources
    }
}

public enum MangaRepoDecoder {
    /// Decodes legacy `index.min.json`, proto3-JSON `index.json`, or gzip/raw protobuf `index.pb`.
    public static func decode(data: Data, repoBaseURL: URL) throws -> [MangaRepoEntry] {
        let base = repoBaseURL.lastPathComponent.contains(".")
            ? repoBaseURL.deletingLastPathComponent()
            : repoBaseURL

        // 1. Try modern protobuf / proto3-JSON NetworkExtensionStore (index.pb / index.pb.gz / index.json)
        if let store = ProtoStoreDecoder.decode(data) {
            return store.extensions.map { ext in
                let firstSource = ext.sources.first
                let apkURL = resolveURL(ext.resources.apkUrl, base: base, defaultFolder: "apk")
                let jarURL = ext.resources.jarUrl.flatMap { resolveURL($0, base: base, defaultFolder: "jar") }
                let iconURL = resolveURL(ext.resources.iconUrl, base: base, defaultFolder: "icon")
                return MangaRepoEntry(
                    name: ext.name,
                    pkg: ext.packageName,
                    apk: ext.resources.apkUrl,
                    lang: firstSource?.language ?? "all",
                    code: Int(ext.versionCode),
                    version: ext.versionName,
                    nsfw: ext.contentWarning >= 2 ? 1 : 0,
                    sources: ext.sources.map {
                        MangaRepoSource(name: $0.name, lang: $0.language, id: String($0.id), baseUrl: $0.homeUrl)
                    },
                    apkDownloadUrl: apkURL,
                    jarDownloadUrl: jarURL,
                    iconUrl: iconURL
                )
            }
        }

        // 2. Fallback to legacy Mihon / Keiyoushi JSON array (`index.min.json`)
        let raw = ProtoStoreDecoder.gunzipIfNeeded(data)
        let decoder = JSONDecoder()
        let entries: [MangaRepoEntry]
        do {
            entries = try decoder.decode([MangaRepoEntry].self, from: raw)
        } catch {
            throw ExtensionError.parseError("Invalid manga repo index (expected index.pb, index.json, or index.min.json): \(error.localizedDescription)")
        }

        return entries.map { entry in
            var copy = entry
            copy.apkDownloadUrl = resolveURL(entry.apk, base: base, defaultFolder: "apk")
            return copy
        }
    }

    private static func resolveURL(_ raw: String, base: URL, defaultFolder: String) -> URL? {
        guard !raw.isEmpty else { return nil }
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            return URL(string: raw)
        }
        if raw.contains("/") {
            return base.appendingPathComponent(raw)
        }
        return base.appendingPathComponent(defaultFolder).appendingPathComponent(raw)
    }
}
