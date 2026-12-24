import Foundation
import BokrdExtensionAPI

public struct NovelRepoEntry: Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var site: String
    public var lang: String
    public var version: String
    public var url: String
    public var iconUrl: String?
    public var resolvedPluginUrl: URL?
    public var resolvedJarUrl: URL?

    public init(
        id: String,
        name: String,
        site: String,
        lang: String,
        version: String,
        url: String,
        iconUrl: String? = nil,
        resolvedPluginUrl: URL? = nil,
        resolvedJarUrl: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.site = site
        self.lang = lang
        self.version = version
        self.url = url
        self.iconUrl = iconUrl
        self.resolvedPluginUrl = resolvedPluginUrl
        self.resolvedJarUrl = resolvedJarUrl
    }

    enum CodingKeys: String, CodingKey {
        case id, name, site, lang, version, url, iconUrl
    }
}

public enum NovelRepoDecoder {
    /// Decodes LNReader v3 `plugins.min.json` (array or lang-grouped dict) AND
    /// modern protobuf / proto3-JSON store indexes (`index.pb`, `index.pb.gz`, `index.json` like NovelSourcery).
    public static func decode(data: Data, repoBaseURL: URL) throws -> [NovelRepoEntry] {
        let base = repoBaseURL.lastPathComponent.contains(".")
            ? repoBaseURL.deletingLastPathComponent()
            : repoBaseURL

        // 1. Modern protobuf / proto3-JSON NetworkExtensionStore (e.g. novelsourcery index.pb)
        if let store = ProtoStoreDecoder.decode(data) {
            return store.extensions.map { ext in
                let firstSource = ext.sources.first
                let targetUrl = (!ext.resources.apkUrl.isEmpty ? ext.resources.apkUrl : (ext.resources.jarUrl ?? ""))
                let resolved = resolveURL(targetUrl, base: base)
                let resolvedJar = ext.resources.jarUrl.flatMap { resolveURL($0, base: base) }
                let resolvedIcon = resolveURL(ext.resources.iconUrl, base: base)?.absoluteString
                return NovelRepoEntry(
                    id: ext.packageName,
                    name: ext.name,
                    site: firstSource?.homeUrl ?? "",
                    lang: firstSource?.language ?? "all",
                    version: ext.versionName,
                    url: targetUrl,
                    iconUrl: resolvedIcon,
                    resolvedPluginUrl: resolved,
                    resolvedJarUrl: resolvedJar
                )
            }
        }

        // 2. LNReader v3 JSON array or language-grouped dictionary
        let raw = ProtoStoreDecoder.gunzipIfNeeded(data)
        let decoder = JSONDecoder()
        let rawEntries: [NovelRepoEntry]
        if let array = try? decoder.decode([NovelRepoEntry].self, from: raw) {
            rawEntries = array
        } else if let grouped = try? decoder.decode([String: [NovelRepoEntry]].self, from: raw) {
            rawEntries = grouped.keys.sorted().flatMap { grouped[$0] ?? [] }
        } else {
            throw ExtensionError.parseError("Invalid novel repo index (expected index.pb, index.json, or plugins.min.json)")
        }

        return rawEntries.map { entry in
            var copy = entry
            copy.resolvedPluginUrl = resolveURL(entry.url, base: base)
            return copy
        }
    }

    private static func resolveURL(_ raw: String, base: URL) -> URL? {
        guard !raw.isEmpty else { return nil }
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            return URL(string: raw)
        }
        return base.appendingPathComponent(raw)
    }
}
