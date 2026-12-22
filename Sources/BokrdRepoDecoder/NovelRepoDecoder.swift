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

    public init(
        id: String,
        name: String,
        site: String,
        lang: String,
        version: String,
        url: String,
        iconUrl: String? = nil,
        resolvedPluginUrl: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.site = site
        self.lang = lang
        self.version = version
        self.url = url
        self.iconUrl = iconUrl
        self.resolvedPluginUrl = resolvedPluginUrl
    }

    enum CodingKeys: String, CodingKey {
        case id, name, site, lang, version, url, iconUrl
    }
}

public enum NovelRepoDecoder {
    /// Decodes an LNReader v3 `plugins.min.json` index (either a flat array or a dictionary grouped by language).
    public static func decode(data: Data, repoBaseURL: URL) throws -> [NovelRepoEntry] {
        let decoder = JSONDecoder()
        let rawEntries: [NovelRepoEntry]
        if let array = try? decoder.decode([NovelRepoEntry].self, from: data) {
            rawEntries = array
        } else if let grouped = try? decoder.decode([String: [NovelRepoEntry]].self, from: data) {
            rawEntries = grouped.keys.sorted().flatMap { grouped[$0] ?? [] }
        } else {
            throw ExtensionError.parseError("Invalid LNReader v3 plugins.min.json payload")
        }

        let base = repoBaseURL.lastPathComponent.hasSuffix(".json")
            ? repoBaseURL.deletingLastPathComponent()
            : repoBaseURL

        return rawEntries.map { entry in
            var copy = entry
            if entry.url.hasPrefix("http://") || entry.url.hasPrefix("https://") {
                copy.resolvedPluginUrl = URL(string: entry.url)
            } else {
                copy.resolvedPluginUrl = base.appendingPathComponent(entry.url)
            }
            return copy
        }
    }
}
