import Foundation
import BokrdDomain
#if canImport(zlib)
import zlib
#endif

public struct TachibkImportSummary: Equatable, Sendable {
    public var mangaCount: Int = 0
    public var novelCount: Int = 0
    public var chapterCount: Int = 0
    public var categoryCount: Int = 0
    public var historyCount: Int = 0
    public var repoCount: Int = 0
    public var achievementCount: Int = 0
    public var importedUsername: String?
    public var importedTotalXP: Int = 0
    public var unlockedThemes: [String] = []
    public var unlockedAchievementIds: [String] = []

    public var descriptionText: String {
        var parts = [
            "\(mangaCount) manga",
            "\(novelCount) novels",
            "\(chapterCount) chapters",
            "\(categoryCount) categories",
            "\(historyCount) history",
            "\(repoCount) repos"
        ]
        if achievementCount > 0 {
            parts.append("\(achievementCount) achievements")
        }
        if !unlockedThemes.isEmpty {
            parts.append("\(unlockedThemes.count) themes")
        }
        return "Imported " + parts.joined(separator: ", ") + "."
    }
}

/// Pure-Swift decoder for Tadami / Mihon / Aniyomi `.tachibk` (`.proto.gz`) backup files.
/// Note: `.tachibk` files are standard gzip-compressed protobuf (not encrypted).
public enum TachibkBackupDecoder {
    public static func gunzipIfNeeded(_ data: Data) -> Data {
        guard data.count >= 2, data[data.startIndex] == 0x1f, data[data.startIndex + 1] == 0x8b else {
            return data
        }
        #if canImport(zlib)
        var stream = z_stream()
        var status = inflateInit2_(&stream, 16 + MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { return data }
        defer { inflateEnd(&stream) }

        var output = Data()
        let chunkSize = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let ok: Bool = data.withUnsafeBytes { rawPtr in
            guard let baseAddress = rawPtr.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: baseAddress)
            stream.avail_in = uInt(data.count)
            repeat {
                let wrote: Int = buffer.withUnsafeMutableBytes { outPtr in
                    stream.next_out = outPtr.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    status = inflate(&stream, Z_NO_FLUSH)
                    return chunkSize - Int(stream.avail_out)
                }
                if wrote > 0 { output.append(buffer, count: wrote) }
            } while status == Z_OK
            return status == Z_STREAM_END
        }
        return ok ? output : data
        #else
        return data
        #endif
    }

    public static func decode(data: Data) throws -> (payload: BokrdBackupPayload, summary: TachibkImportSummary) {
        let raw = gunzipIfNeeded(data)
        var reader = BackupProtoReader(bytes: [UInt8](raw))

        var categories: [BokrdDomain.Category] = []
        var items: [MediaItem] = []
        var chapters: [Chapter] = []
        var history: [HistoryEntry] = []
        var repos: [ExtensionRepo] = []
        var summary = TachibkImportSummary()

        var rawMangaCatMap: [Int: String] = [:]
        var rawNovelCatMap: [Int: String] = [:]

        var tempManga: [(item: MediaItem, catIndices: [Int], chs: [Chapter], hist: [HistoryEntry])] = []
        var tempNovel: [(item: MediaItem, catIndices: [Int], chs: [Chapter], hist: [HistoryEntry])] = []

        while let (field, wire) = reader.readTag() {
            switch (field, wire) {
            case (1, 2): // backupManga
                if let sub = reader.readBytes(), let parsed = parseBackupMedia(sub, isNovel: false) {
                    tempManga.append(parsed)
                }
            case (2, 2): // backupCategories (manga)
                if let sub = reader.readBytes(), let cat = parseCategory(sub, mediaType: .manga) {
                    rawMangaCatMap[cat.order] = cat.domain.id
                    categories.append(cat.domain)
                }
            case (5, 2): // backupNovel
                if let sub = reader.readBytes(), let parsed = parseBackupMedia(sub, isNovel: true) {
                    tempNovel.append(parsed)
                }
            case (6, 2): // backupNovelCategories
                if let sub = reader.readBytes(), let cat = parseCategory(sub, mediaType: .novel) {
                    rawNovelCatMap[cat.order] = cat.domain.id
                    categories.append(cat.domain)
                }
            case (108, 2): // backupMangaExtensionRepo
                if let sub = reader.readBytes(), let repo = parseRepo(sub, kind: .mangaApk) {
                    repos.append(repo)
                }
            case (110, 2): // backupNovelExtensionRepo
                if let sub = reader.readBytes(), let repo = parseRepo(sub, kind: .novelJs) {
                    repos.append(repo)
                }
            case (600, 2): // backupAchievements
                if let sub = reader.readBytes(), let ach = parseAchievement(sub) {
                    if ach.isUnlocked {
                        summary.unlockedAchievementIds.append(ach.id)
                    }
                    summary.achievementCount += 1
                }
            case (601, 2): // backupUserProfile
                if let sub = reader.readBytes() {
                    let profile = parseUserProfile(sub)
                    if let name = profile.username, !name.isEmpty { summary.importedUsername = name }
                    summary.importedTotalXP = max(summary.importedTotalXP, profile.totalXP)
                    summary.unlockedThemes.append(contentsOf: profile.unlockedThemes)
                }
            case (651, 2): // backupMangaExtensionStore
                if let sub = reader.readBytes(), let repo = parseExtensionStoreRepo(sub, kind: .mangaApk) {
                    repos.append(repo)
                }
            case (652, 2): // backupNovelExtensionStore
                if let sub = reader.readBytes(), let repo = parseExtensionStoreRepo(sub, kind: .novelJs) {
                    repos.append(repo)
                }
            default:
                if !reader.skip(wireType: wire) { break }
            }
        }

        for entry in tempManga {
            var item = entry.item
            if let firstCat = entry.catIndices.first, let catId = rawMangaCatMap[firstCat] {
                item.categoryId = catId
            }
            items.append(item)
            chapters.append(contentsOf: entry.chs)
            history.append(contentsOf: entry.hist)
            summary.mangaCount += 1
            summary.chapterCount += entry.chs.count
            summary.historyCount += entry.hist.count
        }

        for entry in tempNovel {
            var item = entry.item
            if let firstCat = entry.catIndices.first, let catId = rawNovelCatMap[firstCat] {
                item.categoryId = catId
            }
            items.append(item)
            chapters.append(contentsOf: entry.chs)
            history.append(contentsOf: entry.hist)
            summary.novelCount += 1
            summary.chapterCount += entry.chs.count
            summary.historyCount += entry.hist.count
        }

        summary.categoryCount = categories.count
        summary.repoCount = repos.count

        let payload = BokrdBackupPayload(
            categories: categories,
            mediaItems: items,
            chapters: chapters,
            history: history,
            repos: repos
        )
        return (payload, summary)
    }

    private static func parseAchievement(_ bytes: [UInt8]) -> (id: String, isUnlocked: Bool)? {
        var r = BackupProtoReader(bytes: bytes)
        var id = ""
        var unlocked = false
        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (1, 2): id = r.readString() ?? ""
            case (16, 0): unlocked = (r.readVarint() ?? 0) != 0
            default: if !r.skip(wireType: wire) { break }
            }
        }
        return id.isEmpty ? nil : (id, unlocked)
    }

    private static func parseUserProfile(_ bytes: [UInt8]) -> (username: String?, totalXP: Int, unlockedThemes: [String]) {
        var r = BackupProtoReader(bytes: bytes)
        var username: String?
        var totalXP = 0
        var themes: [String] = []
        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (2, 2): username = r.readString()
            case (6, 0): totalXP = Int(r.readVarint() ?? 0)
            case (9, 2): if let t = r.readString(), !t.isEmpty { themes.append(t) }
            default: if !r.skip(wireType: wire) { break }
            }
        }
        return (username, totalXP, themes)
    }

    private static func parseExtensionStoreRepo(_ bytes: [UInt8], kind: RepoKind) -> ExtensionRepo? {
        var r = BackupProtoReader(bytes: bytes)
        var indexUrl = ""
        var name = ""
        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (1, 2): indexUrl = r.readString() ?? ""
            case (2, 2): name = r.readString() ?? ""
            default: if !r.skip(wireType: wire) { break }
            }
        }
        guard !indexUrl.isEmpty else { return nil }
        return ExtensionRepo(
            id: "tadami-store-\(kind.rawValue)-\(indexUrl.hashValue)",
            name: name.isEmpty ? "Imported Store" : name,
            indexUrl: indexUrl,
            kind: kind
        )
    }

    private static func parseCategory(_ bytes: [UInt8], mediaType: MediaType) -> (order: Int, domain: BokrdDomain.Category)? {
        var r = BackupProtoReader(bytes: bytes)
        var name = ""
        var order = 0
        var idVal: Int64 = 0
        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (1, 2): name = r.readString() ?? ""
            case (2, 0): order = Int(r.readVarint() ?? 0)
            case (3, 0): idVal = Int64(bitPattern: r.readVarint() ?? 0)
            default: if !r.skip(wireType: wire) { break }
            }
        }
        guard !name.isEmpty else { return nil }
        let catId = idVal != 0 ? "tadami-\(mediaType.rawValue)-\(idVal)" : "tadami-\(mediaType.rawValue)-order-\(order)"
        return (order, BokrdDomain.Category(id: catId, name: name, sortOrder: order, defaultMediaType: mediaType))
    }

    private static func parseRepo(_ bytes: [UInt8], kind: RepoKind) -> ExtensionRepo? {
        var r = BackupProtoReader(bytes: bytes)
        var baseUrl = ""
        var name = ""
        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (1, 2): baseUrl = r.readString() ?? ""
            case (2, 2): name = r.readString() ?? ""
            default: if !r.skip(wireType: wire) { break }
            }
        }
        guard !baseUrl.isEmpty else { return nil }
        let indexUrl = baseUrl.hasSuffix(".json") || baseUrl.hasSuffix(".pb") || baseUrl.hasSuffix(".gz")
            ? baseUrl
            : baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/index.min.json"
        return ExtensionRepo(id: "tadami-repo-\(kind.rawValue)-\(baseUrl.hashValue)", name: name.isEmpty ? "Imported Repo" : name, indexUrl: indexUrl, kind: kind)
    }

    private static func parseBackupMedia(_ bytes: [UInt8], isNovel: Bool) -> (item: MediaItem, catIndices: [Int], chs: [Chapter], hist: [HistoryEntry])? {
        var r = BackupProtoReader(bytes: bytes)
        var sourceId: Int64 = 0
        var url = ""
        var title = ""
        var artist: String?
        var author: String?
        var desc: String?
        var genres: [String] = []
        var status = 0
        var thumb: String?
        var favorite = true
        var catIndices: [Int] = []
        var rawChapters: [(url: String, name: String, scanlator: String?, read: Bool, bookmark: Bool, lastPage: Int, dateUpload: Date?, num: Double)] = []
        var rawHistory: [(url: String, lastRead: Date, durationSec: Int)] = []

        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (1, 0): sourceId = Int64(bitPattern: r.readVarint() ?? 0)
            case (2, 2): url = r.readString() ?? ""
            case (3, 2): title = r.readString() ?? ""
            case (4, 2):
                let v = r.readString()
                if isNovel { author = v } else { artist = v }
            case (5, 2):
                let v = r.readString()
                if isNovel { desc = v } else { author = v }
            case (6, 2):
                let v = r.readString() ?? ""
                if isNovel { genres.append(v) } else { desc = v }
            case (7, 2) where !isNovel:
                if let g = r.readString() { genres.append(g) }
            case (7, 0) where isNovel:
                status = Int(r.readVarint() ?? 0)
            case (8, 0) where !isNovel:
                status = Int(r.readVarint() ?? 0)
            case (8, 2) where isNovel:
                thumb = r.readString()
            case (9, 2) where !isNovel:
                thumb = r.readString()
            case (16, 2):
                if let sub = r.readBytes(), let ch = parseChapter(sub) {
                    rawChapters.append(ch)
                }
            case (17, 0):
                catIndices.append(Int(r.readVarint() ?? 0))
            case (100, 0):
                favorite = (r.readVarint() ?? 1) != 0
            case (104, 2):
                if let sub = r.readBytes(), let h = parseHistory(sub) {
                    rawHistory.append(h)
                }
            default:
                if !r.skip(wireType: wire) { break }
            }
        }

        guard !title.isEmpty || !url.isEmpty else { return nil }
        let itemId = "\(isNovel ? "n" : "m")-\(sourceId)-\(url.hashValue)"
        let item = MediaItem(
            id: itemId,
            sourceId: sourceId,
            mediaType: isNovel ? .novel : .manga,
            url: url,
            title: title.isEmpty ? url : title,
            author: author,
            artist: artist,
            description: desc,
            genre: genres,
            status: MediaStatus(rawValue: status) ?? .unknown,
            thumbnailUrl: thumb,
            favorite: favorite,
            lastReadAt: rawHistory.map(\.lastRead).max(),
            updatedAt: Date()
        )

        var chByUrl: [String: String] = [:]
        let chapters: [Chapter] = rawChapters.map { ch in
            let chId = "\(itemId)::\(ch.url)"
            chByUrl[ch.url] = chId
            return Chapter(
                id: chId,
                mediaItemId: itemId,
                url: ch.url,
                name: ch.name,
                chapterNumber: ch.num,
                dateUpload: ch.dateUpload,
                scanlator: ch.scanlator,
                read: ch.read,
                bookmark: ch.bookmark,
                lastPageRead: ch.lastPage,
                downloaded: false
            )
        }

        let history: [HistoryEntry] = rawHistory.compactMap { h in
            guard let chId = chByUrl[h.url] else { return nil }
            return HistoryEntry(id: "h-\(chId)-\(Int(h.lastRead.timeIntervalSince1970))", chapterId: chId, mediaItemId: itemId, readAt: h.lastRead, durationSeconds: h.durationSec)
        }

        return (item, catIndices, chapters, history)
    }

    private static func parseChapter(_ bytes: [UInt8]) -> (url: String, name: String, scanlator: String?, read: Bool, bookmark: Bool, lastPage: Int, dateUpload: Date?, num: Double)? {
        var r = BackupProtoReader(bytes: bytes)
        var url = ""
        var name = ""
        var scanlator: String?
        var read = false
        var bookmark = false
        var lastPage = 0
        var dateUploadMs: Int64 = 0
        var num: Double = -1

        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (1, 2): url = r.readString() ?? ""
            case (2, 2): name = r.readString() ?? ""
            case (3, 2): scanlator = r.readString()
            case (4, 0): read = (r.readVarint() ?? 0) != 0
            case (5, 0): bookmark = (r.readVarint() ?? 0) != 0
            case (6, 0): lastPage = Int(r.readVarint() ?? 0)
            case (8, 0): dateUploadMs = Int64(bitPattern: r.readVarint() ?? 0)
            case (9, 5):
                if let fBits = r.readFixed32() {
                    num = Double(Float(bitPattern: fBits))
                }
            default: if !r.skip(wireType: wire) { break }
            }
        }
        guard !url.isEmpty else { return nil }
        let date = dateUploadMs > 0 ? Date(timeIntervalSince1970: Double(dateUploadMs) / 1000.0) : nil
        return (url, name.isEmpty ? url : name, scanlator, read, bookmark, lastPage, date, num)
    }

    private static func parseHistory(_ bytes: [UInt8]) -> (url: String, lastRead: Date, durationSec: Int)? {
        var r = BackupProtoReader(bytes: bytes)
        var url = ""
        var lastReadMs: Int64 = 0
        var durationMs: Int64 = 0
        while let (field, wire) = r.readTag() {
            switch (field, wire) {
            case (1, 2): url = r.readString() ?? ""
            case (2, 0): lastReadMs = Int64(bitPattern: r.readVarint() ?? 0)
            case (3, 0): durationMs = Int64(bitPattern: r.readVarint() ?? 0)
            default: if !r.skip(wireType: wire) { break }
            }
        }
        guard !url.isEmpty else { return nil }
        let date = lastReadMs > 0 ? Date(timeIntervalSince1970: Double(lastReadMs) / 1000.0) : Date()
        return (url, date, max(0, Int(durationMs / 1000)))
    }
}

private struct BackupProtoReader {
    let bytes: [UInt8]
    var index: Int = 0

    mutating func readVarint() -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count {
            let b = bytes[index]
            index += 1
            result |= UInt64(b & 0x7f) << shift
            if (b & 0x80) == 0 { return result }
            shift += 7
            if shift >= 70 { return nil }
        }
        return nil
    }

    mutating func readFixed32() -> UInt32? {
        guard 4 <= bytes.count - index else { return nil }
        let val = UInt32(bytes[index])
            | (UInt32(bytes[index + 1]) << 8)
            | (UInt32(bytes[index + 2]) << 16)
            | (UInt32(bytes[index + 3]) << 24)
        index += 4
        return val
    }

    mutating func readTag() -> (Int, Int)? {
        guard index < bytes.count, let raw = readVarint() else { return nil }
        let field = Int(raw >> 3)
        let wire = Int(raw & 0x07)
        guard field > 0 else { return nil }
        return (field, wire)
    }

    mutating func readBytes() -> [UInt8]? {
        guard let len = readVarint() else { return nil }
        let count = Int(len)
        guard count >= 0, count <= bytes.count - index else { return nil }
        let slice = Array(bytes[index..<(index + count)])
        index += count
        return slice
    }

    mutating func readString() -> String? {
        guard let raw = readBytes() else { return nil }
        return String(decoding: raw, as: UTF8.self)
    }

    mutating func skip(wireType: Int) -> Bool {
        switch wireType {
        case 0: return readVarint() != nil
        case 1:
            guard 8 <= bytes.count - index else { return false }
            index += 8
            return true
        case 2: return readBytes() != nil
        case 5: return readFixed32() != nil
        default: return false
        }
    }
}
