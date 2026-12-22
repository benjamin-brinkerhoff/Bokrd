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
        apkDownloadUrl: URL? = nil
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
    }

    enum CodingKeys: String, CodingKey {
        case name, pkg, apk, lang, code, version, nsfw, sources
    }
}

public enum MangaRepoDecoder {
    /// Decodes a Mihon / Keiyoushi / Tadami `index.min.json` payload and resolves APK download URLs.
    public static func decode(data: Data, repoBaseURL: URL) throws -> [MangaRepoEntry] {
        let decoder = JSONDecoder()
        let entries: [MangaRepoEntry]
        do {
            entries = try decoder.decode([MangaRepoEntry].self, from: data)
        } catch {
            throw ExtensionError.parseError("Invalid manga repo index.min.json: \(error.localizedDescription)")
        }

        let base = repoBaseURL.lastPathComponent.hasSuffix(".json")
            ? repoBaseURL.deletingLastPathComponent()
            : repoBaseURL

        return entries.map { entry in
            var copy = entry
            if entry.apk.hasPrefix("http://") || entry.apk.hasPrefix("https://") {
                copy.apkDownloadUrl = URL(string: entry.apk)
            } else {
                copy.apkDownloadUrl = base.appendingPathComponent("apk").appendingPathComponent(entry.apk)
            }
            return copy
        }
    }
}
