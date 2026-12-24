#if canImport(SwiftUI)
import Foundation
import SwiftUI
import BokrdDomain
import BokrdData
import BokrdExtensionAPI
import BokrdRepoDecoder
import BokrdAndroidShims
import BokrdNovelJS
import BokrdJvmHost

public struct CloudflareChallengeRequest: Identifiable, Sendable {
    public let id = UUID()
    public let url: URL
    public let sourceId: Int64
}

@MainActor
public final class AppContainer: ObservableObject {
    public let database: DatabaseManager
    public let libraryRepository: LibraryRepository
    public let extensionRepository: ExtensionRepository
    public let backupService: BackupService

    public let dexRuntime: DexExtensionRuntime
    #if BOKRD_PLUS_JVM
    public let jvmRuntime: JvmExtensionRuntime
    #endif
    public let artStubRuntime = ArtJitRuntimeStub()
    public let novelRuntime: NovelJSRuntime

    @Published public var preferences: AuroraPreferences {
        didSet { savePreferences() }
    }
    @Published public var readerDisplayName: String = "Reader" {
        didSet { UserDefaults.standard.set(readerDisplayName, forKey: "bokrd.reader.displayName") }
    }
    @Published public var libraryItems: [MediaItem] = []
    @Published public var recentlyRead: [MediaItem] = []
    @Published public var recentUpdates: [Chapter] = []
    @Published public var categories: [BokrdDomain.Category] = []
    @Published public var repos: [ExtensionRepo] = []
    @Published public var installedExtensions: [InstalledExtension] = []
    @Published public var loadedMangaSources: [LoadedMangaSource] = []
    @Published public var loadedNovelSources: [LoadedNovelSource] = []
    @Published public var availableMangaEntries: [MangaRepoEntry] = []
    @Published public var availableNovelEntries: [NovelRepoEntry] = []
    @Published public var history: [HistoryEntry] = []
    @Published public var downloads: [DownloadTask] = []
    @Published public var downloadsPaused: Bool = false
    @Published public var downloadedOnly: Bool = false
    @Published public var treasuryItems: [TreasuryItem] = [] {
        didSet { saveTreasury() }
    }

    @Published public var activeErrorMessage: String?
    @Published public var activeStatusMessage: String?
    @Published public var diagnosticLogs: [String] = []
    @Published public var isSyncingRepo: Bool = false
    @Published public var installingPackage: String?
    @Published public var incognitoMode: Bool = false
    @Published public var eInkMode: Bool = false
    @Published public var unlockedIds: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "bokrd.unlockables") ?? []) {
        didSet { UserDefaults.standard.set(Array(unlockedIds), forKey: "bokrd.unlockables") }
    }
    @Published public var equippedThemeId: String = UserDefaults.standard.string(forKey: "bokrd.theme.equipped") ?? "theme_midnight_aurora" {
        didSet { UserDefaults.standard.set(equippedThemeId, forKey: "bokrd.theme.equipped") }
    }
    @Published public var cloudflareChallenge: CloudflareChallengeRequest?
    @Published public var pendingTrustExtension: InstalledExtension?

    public func isUnlockableUnlocked(_ id: String) -> Bool {
        unlockedIds.contains(id)
    }

    public func grantUnlockable(_ id: String, title: String, note: String) {
        if unlockedIds.insert(id).inserted {
            addTreasuryNote(kind: .badge, title: title, body: note, sourceTitle: "Secret Unlockable")
            activeStatusMessage = "Unlocked '\(title)' in your Treasury!"
        }
    }

    public var activeMangaRuntime: any ExtensionRuntime {
        #if BOKRD_PLUS_JVM
        return preferences.preferEnhancedArtRuntime ? artStubRuntime : jvmRuntime
        #else
        return preferences.preferEnhancedArtRuntime ? artStubRuntime : dexRuntime
        #endif
    }

    public func runtime(for packageURL: URL) -> any ExtensionRuntime {
        #if BOKRD_PLUS_JVM
        if packageURL.pathExtension.lowercased() == "jar" {
            return jvmRuntime
        }
        #endif
        return dexRuntime
    }

    public func fetchNovelChapterText(sourceId: Int64, chapter: Chapter, localPath: String) async throws -> String {
        #if BOKRD_PLUS_JVM
        if localPath.lowercased().hasSuffix(".jar") {
            return try await jvmRuntime.novelChapterText(sourceId: sourceId, chapter: chapter)
        }
        #endif
        return try await dexRuntime.novelChapterText(sourceId: sourceId, chapter: chapter)
    }

    public init(database: DatabaseManager? = nil) {
        let resolvedDB: DatabaseManager
        if let database {
            resolvedDB = database
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let dbURL = support.appendingPathComponent("Bokrd/bokrd.sqlite")
            resolvedDB = (try? DatabaseManager.onDisk(url: dbURL)) ?? (try! DatabaseManager.inMemory())
        }
        self.database = resolvedDB
        self.libraryRepository = LibraryRepository(db: resolvedDB)
        self.extensionRepository = ExtensionRepository(db: resolvedDB)
        self.backupService = BackupService(library: libraryRepository, extensions: extensionRepository)
        self.dexRuntime = DexExtensionRuntime()
        #if BOKRD_PLUS_JVM
        self.jvmRuntime = JvmExtensionRuntime()
        #endif
        self.novelRuntime = NovelJSRuntime()

        if let data = UserDefaults.standard.data(forKey: "bokrd.aurora.preferences"),
           let decoded = try? JSONDecoder().decode(AuroraPreferences.self, from: data)
        {
            self.preferences = decoded
        } else {
            self.preferences = AuroraPreferences()
        }

        if let savedName = UserDefaults.standard.string(forKey: "bokrd.reader.displayName"), !savedName.isEmpty {
            self.readerDisplayName = savedName
        }

        if let tData = UserDefaults.standard.data(forKey: "bokrd.treasury.items"),
           let decodedTreasury = try? JSONDecoder().decode([TreasuryItem].self, from: tData)
        {
            self.treasuryItems = decodedTreasury
        }

        reloadAll()
        restorePersistedSources()
    }

    public func reloadAll() {
        libraryItems = (try? libraryRepository.fetchLibrary()) ?? []
        recentlyRead = (try? libraryRepository.fetchRecentlyRead()) ?? []
        recentUpdates = (try? libraryRepository.fetchRecentUpdates()) ?? []
        categories = (try? libraryRepository.fetchCategories()) ?? []
        repos = (try? extensionRepository.fetchRepos()) ?? []
        installedExtensions = (try? extensionRepository.fetchInstalledExtensions()) ?? []
        history = (try? libraryRepository.fetchHistory()) ?? []
    }

    // MARK: - Repos & Extensions

    public func addRepo(name: String, indexUrl: String, kind: RepoKind) {
        let trimmed = indexUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, URL(string: trimmed) != nil else {
            activeErrorMessage = "Please enter a valid repository URL."
            return
        }
        let repo = ExtensionRepo(name: name.isEmpty ? "Custom Repo" : name, indexUrl: trimmed, kind: kind)
        do {
            try extensionRepository.upsertRepo(repo)
            reloadAll()
            Task { await syncRepo(repo) }
        } catch {
            activeErrorMessage = error.localizedDescription
        }
    }

    public func deleteRepo(_ repo: ExtensionRepo) {
        do {
            try extensionRepository.deleteRepo(id: repo.id)
            reloadAll()
        } catch {
            activeErrorMessage = error.localizedDescription
        }
    }

    public func syncRepo(_ repo: ExtensionRepo) async {
        guard let url = URL(string: repo.indexUrl) else { return }
        isSyncingRepo = true
        defer { isSyncingRepo = false }

        do {
            var (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw ExtensionError.networkError(http.statusCode, "Failed to fetch repository index")
            }

            // Follow extensionListUrl if the store index delegates to a separate list file
            if let store = ProtoStoreDecoder.decode(data),
               store.extensions.isEmpty,
               let listUrlStr = store.extensionListUrl,
               let listURL = URL(string: listUrlStr)
            {
                let (listData, _) = try await URLSession.shared.data(from: listURL)
                data = listData
            }

            let effectiveBase = (response.url ?? url)
            switch repo.kind {
            case .mangaApk:
                let entries = try MangaRepoDecoder.decode(data: data, repoBaseURL: effectiveBase)
                var merged = Dictionary(uniqueKeysWithValues: availableMangaEntries.map { ($0.pkg, $0) })
                for e in entries { merged[e.pkg] = e }
                availableMangaEntries = merged.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                activeStatusMessage = "Synced \(entries.count) manga extensions from \(repo.name)."
            case .novelJs:
                let entries = try NovelRepoDecoder.decode(data: data, repoBaseURL: effectiveBase)
                var merged = Dictionary(uniqueKeysWithValues: availableNovelEntries.map { ($0.id, $0) })
                for e in entries { merged[e.id] = e }
                availableNovelEntries = merged.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                activeStatusMessage = "Synced \(entries.count) novel extensions from \(repo.name)."
            }

            var updated = repo
            updated.lastSyncedAt = Date()
            try extensionRepository.upsertRepo(updated)
            reloadAll()
        } catch {
            handleError(error)
        }
    }

    public func installMangaExtension(_ entry: MangaRepoEntry) async {
        #if BOKRD_PLUS_JVM
        let downloadURL = entry.jarDownloadUrl ?? entry.apkDownloadUrl
        let fileExt = (entry.jarDownloadUrl != nil) ? "jar" : "apk"
        #else
        let downloadURL = entry.apkDownloadUrl
        let fileExt = "apk"
        #endif
        guard let url = downloadURL else {
            activeErrorMessage = "No download URL available for \(entry.name)."
            return
        }
        installingPackage = entry.pkg
        defer { installingPackage = nil }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw ExtensionError.networkError(http.statusCode, "Download failed for \(entry.name)")
            }

            let localURL = extensionsDirectory().appendingPathComponent("\(entry.pkg).\(fileExt)")
            try data.write(to: localURL, options: .atomic)

            let ext = InstalledExtension(
                repoId: repos.first(where: { $0.kind == .mangaApk })?.id ?? "manual",
                kind: .mangaApk,
                packageName: entry.pkg,
                name: entry.name,
                lang: entry.lang,
                versionName: entry.version,
                versionCode: entry.code,
                nsfw: entry.isNsfw,
                localPath: localURL.path,
                enabled: true,
                trusted: false
            )
            let saved = try extensionRepository.upsertExtension(ext)

            // Register source descriptors from the repo index so Browse stays usable
            for src in entry.sources {
                let srcId = Int64(src.id) ?? SourceID.manga(name: src.name, lang: src.lang, versionId: 1)
                let loaded = LoadedMangaSource(
                    id: srcId,
                    name: src.name,
                    lang: src.lang,
                    baseUrl: src.baseUrl,
                    supportsLatest: true,
                    isNsfw: entry.isNsfw,
                    className: entry.pkg
                )
                if !loadedMangaSources.contains(where: { $0.id == loaded.id }) {
                    loadedMangaSources.append(loaded)
                }
            }

            persistSources()
            pendingTrustExtension = saved
            reloadAll()
        } catch {
            logDiagnostic("Install manga [\(entry.name)]: \(error.localizedDescription)")
            handleError(error)
        }
    }

    public func installNovelPlugin(_ entry: NovelRepoEntry) async {
        #if BOKRD_PLUS_JVM
        let downloadURL = entry.resolvedJarUrl ?? entry.resolvedPluginUrl
        #else
        let downloadURL = entry.resolvedPluginUrl
        #endif
        guard let url = downloadURL else {
            activeErrorMessage = "No download URL available for \(entry.name)."
            return
        }
        installingPackage = entry.id
        defer { installingPackage = nil }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw ExtensionError.networkError(http.statusCode, "Download failed for \(entry.name)")
            }

            let extName = url.pathExtension.isEmpty ? "js" : url.pathExtension
            let localURL = extensionsDirectory().appendingPathComponent("\(entry.id).\(extName)")
            try data.write(to: localURL, options: .atomic)

            let ext = InstalledExtension(
                repoId: repos.first(where: { $0.kind == .novelJs })?.id ?? "manual",
                kind: .novelJs,
                packageName: entry.id,
                name: entry.name,
                lang: entry.lang,
                versionName: entry.version,
                versionCode: 1,
                nsfw: false,
                localPath: localURL.path,
                enabled: true,
                trusted: extName.lowercased() == "js"
            )
            let saved = try extensionRepository.upsertExtension(ext)

            let sourceId = SourceID.novel(pluginId: entry.id, lang: entry.lang)
            let loaded = LoadedNovelSource(
                id: sourceId,
                pluginId: entry.id,
                name: entry.name,
                lang: entry.lang,
                siteUrl: entry.site,
                iconUrl: entry.iconUrl,
                version: entry.version
            )
            if extName.lowercased() == "js" {
                _ = try? await novelRuntime.loadPlugin(from: localURL, metadata: loaded)
            } else if extName.lowercased() == "jar" {
                savedLogInfo("Saved novel JAR extension \(entry.name) — trusting & loading via Bokrd+ JVM runtime.")
            } else if extName.lowercased() == "apk" {
                // NovelSourcery (index.pb) ships Android APKs; queue for DEX runtime trust/load.
                savedLogInfo("Saved novel APK extension \(entry.name) — trusting & loading via DEX runtime.")
            }
            if !loadedNovelSources.contains(where: { $0.id == loaded.id }) {
                loadedNovelSources.append(loaded)
            }
            persistSources()
            if !saved.trusted {
                pendingTrustExtension = saved
            } else {
                activeStatusMessage = "Installed \(entry.name)."
            }
            reloadAll()
        } catch {
            logDiagnostic("Install novel [\(entry.name)]: \(error.localizedDescription)")
            handleError(error)
        }
    }

    private func savedLogInfo(_ message: String) {
        logDiagnostic(message)
    }

    /// Ensures a persisted source's backing `.js`, `.apk`, or `.jar` is loaded into its runtime before querying it,
    /// returning the actual runtime `sourceId` (important when an extension's internal `getId()` differs from the index hash).
    @discardableResult
    public func ensureSourceLoaded(sourceId: Int64, mediaType: MediaType) async throws -> Int64 {
        if mediaType == .novel {
            guard let src = loadedNovelSources.first(where: { $0.id == sourceId }),
                  let ext = installedExtensions.first(where: { $0.packageName == src.pluginId })
            else { return sourceId }
            let url = URL(fileURLWithPath: ext.localPath)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw ExtensionError.malformedPackage("Missing local plugin file for \(ext.name). Please reinstall it.")
            }
            if url.pathExtension.lowercased() == "js" {
                _ = try await novelRuntime.loadPlugin(from: url, metadata: src)
                return sourceId
            } else {
                let loaded = try await runtime(for: url).loadExtension(from: url)
                if let match = loaded.first(where: { $0.id == sourceId }) ?? loaded.first {
                    return match.id
                }
                return sourceId
            }
        } else {
            guard let src = loadedMangaSources.first(where: { $0.id == sourceId }),
                  let ext = installedExtensions.first(where: { $0.packageName == src.className })
            else { return sourceId }
            let url = URL(fileURLWithPath: ext.localPath)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw ExtensionError.malformedPackage("Missing local package file for \(ext.name). Please reinstall it.")
            }
            let loaded = try await runtime(for: url).loadExtension(from: url)
            if let match = loaded.first(where: { $0.id == sourceId }) ?? loaded.first {
                return match.id
            }
            return sourceId
        }
    }

    public func uninstallExtension(_ ext: InstalledExtension) {
        try? FileManager.default.removeItem(atPath: ext.localPath)
        try? extensionRepository.deleteExtension(packageName: ext.packageName)
        loadedMangaSources.removeAll { $0.className == ext.packageName }
        loadedNovelSources.removeAll { $0.pluginId == ext.packageName }
        persistSources()
        reloadAll()
    }

    public func trustExtension(_ ext: InstalledExtension) {
        do {
            try extensionRepository.setExtensionTrusted(packageName: ext.packageName, trusted: true)
            pendingTrustExtension = nil
            persistSources()
            reloadAll()

            let localURL = URL(fileURLWithPath: ext.localPath)
            guard FileManager.default.fileExists(atPath: localURL.path) else {
                logDiagnostic("Trust [\(ext.name)]: file missing at \(ext.localPath)")
                activeErrorMessage = "Trusted \(ext.name), but its local file is missing. Try reinstalling it."
                return
            }

            let fileExt = localURL.pathExtension.lowercased()
            if fileExt == "apk" || fileExt == "jar" {
                let targetRuntime = runtime(for: localURL)
                let extName = ext.name
                Task.detached(priority: .userInitiated) { [weak self] in
                    do {
                        let sources = try await targetRuntime.loadExtension(from: localURL)
                        await MainActor.run {
                            guard let self else { return }
                            for src in sources where !self.loadedMangaSources.contains(where: { $0.id == src.id }) {
                                self.loadedMangaSources.append(src)
                            }
                            self.persistSources()
                            self.activeStatusMessage = "Trusted and loaded \(extName)."
                        }
                    } catch {
                        await MainActor.run {
                            guard let self else { return }
                            self.logDiagnostic("Load [\(extName)]: \(error.localizedDescription)")
                            self.activeErrorMessage = "Trusted \(extName), but runtime reported: \(error.localizedDescription)"
                        }
                    }
                }
            }
        } catch {
            logDiagnostic("Trust [\(ext.name)]: \(error.localizedDescription)")
            activeErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Categories, Diagnostics & Cookies

    public func createCategory(name: String, defaultMediaType: MediaType) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let cat = BokrdDomain.Category(name: trimmed, sortOrder: categories.count, defaultMediaType: defaultMediaType)
        try? libraryRepository.upsertCategory(cat)
        reloadAll()
    }

    public func deleteCategory(_ category: BokrdDomain.Category) {
        try? libraryRepository.deleteCategory(id: category.id)
        reloadAll()
    }

    public func logDiagnostic(_ message: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        diagnosticLogs.insert("[\(stamp)] \(message)", at: 0)
        if diagnosticLogs.count > 100 {
            diagnosticLogs = Array(diagnosticLogs.prefix(100))
        }
    }

    public func clearCookies() {
        let storage = HTTPCookieStorage.shared
        storage.cookies?.forEach { storage.deleteCookie($0) }
        activeStatusMessage = "Cleared all stored cookies."
    }

    public func persistSources() {
        struct StoredMangaSource: Codable { let id: Int64; let name: String; let lang: String; let baseUrl: String; let supportsLatest: Bool; let isNsfw: Bool; let className: String }
        struct StoredNovelSource: Codable { let id: Int64; let pluginId: String; let name: String; let lang: String; let siteUrl: String; let iconUrl: String?; let version: String }
        let m = loadedMangaSources.map { StoredMangaSource(id: $0.id, name: $0.name, lang: $0.lang, baseUrl: $0.baseUrl, supportsLatest: $0.supportsLatest, isNsfw: $0.isNsfw, className: $0.className) }
        let n = loadedNovelSources.map { StoredNovelSource(id: $0.id, pluginId: $0.pluginId, name: $0.name, lang: $0.lang, siteUrl: $0.siteUrl, iconUrl: $0.iconUrl, version: $0.version) }
        if let md = try? JSONEncoder().encode(m) { UserDefaults.standard.set(md, forKey: "bokrd.sources.manga") }
        if let nd = try? JSONEncoder().encode(n) { UserDefaults.standard.set(nd, forKey: "bokrd.sources.novel") }
    }

    private func restorePersistedSources() {
        struct StoredMangaSource: Codable { let id: Int64; let name: String; let lang: String; let baseUrl: String; let supportsLatest: Bool; let isNsfw: Bool; let className: String }
        struct StoredNovelSource: Codable { let id: Int64; let pluginId: String; let name: String; let lang: String; let siteUrl: String; let iconUrl: String?; let version: String }
        if let md = UserDefaults.standard.data(forKey: "bokrd.sources.manga"),
           let decoded = try? JSONDecoder().decode([StoredMangaSource].self, from: md)
        {
            loadedMangaSources = decoded.map { LoadedMangaSource(id: $0.id, name: $0.name, lang: $0.lang, baseUrl: $0.baseUrl, supportsLatest: $0.supportsLatest, isNsfw: $0.isNsfw, className: $0.className) }
        }
        if let nd = UserDefaults.standard.data(forKey: "bokrd.sources.novel"),
           let decoded = try? JSONDecoder().decode([StoredNovelSource].self, from: nd)
        {
            loadedNovelSources = decoded.map { LoadedNovelSource(id: $0.id, pluginId: $0.pluginId, name: $0.name, lang: $0.lang, siteUrl: $0.siteUrl, iconUrl: $0.iconUrl, version: $0.version) }
        }
    }

    // MARK: - Library, Treasury, Stats & Achievements

    public func toggleFavorite(item: MediaItem) {
        do {
            var copy = item
            copy.favorite.toggle()
            try libraryRepository.upsertMediaItem(copy)
            reloadAll()
        } catch {
            activeErrorMessage = error.localizedDescription
        }
    }

    public func recordReadingSession(item: MediaItem, chapter: Chapter, durationSeconds: Int = 60, progress: Int = 0, completed: Bool = false) {
        guard !incognitoMode else { return }
        do {
            if (try? libraryRepository.fetchMediaItem(id: item.id)) == nil {
                var toSave = item
                toSave.favorite = false
                try libraryRepository.upsertMediaItem(toSave)
            }
            let existingChapters = (try? libraryRepository.fetchChapters(mediaItemId: item.id)) ?? []
            if !existingChapters.contains(where: { $0.id == chapter.id }) {
                try libraryRepository.upsertChapters([chapter])
            }
            try libraryRepository.updateChapterProgress(chapterId: chapter.id, lastPageRead: progress, read: completed || chapter.read)
            try libraryRepository.recordHistory(HistoryEntry(chapterId: chapter.id, mediaItemId: item.id, readAt: Date(), durationSeconds: durationSeconds))
            reloadAll()
        } catch {
            activeErrorMessage = error.localizedDescription
        }
    }

    public func addTreasuryNote(kind: TreasuryItemKind, title: String, body: String, sourceTitle: String? = nil) {
        let item = TreasuryItem(kind: kind, title: title, body: body, sourceTitle: sourceTitle)
        treasuryItems.insert(item, at: 0)
    }

    public func deleteTreasuryItem(_ item: TreasuryItem) {
        treasuryItems.removeAll { $0.id == item.id }
    }

    public var readingStats: ReadingStatsSnapshot {
        let mangaCount = libraryItems.filter { $0.mediaType == .manga }.count
        let novelCount = libraryItems.filter { $0.mediaType == .novel }.count
        let chaptersRead = history.count
        let totalMinutes = max(0, history.reduce(0) { $0 + $1.durationSeconds } / 60)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var dayCounts: [Date: Int] = [:]
        for entry in history {
            let day = calendar.startOfDay(for: entry.readAt)
            dayCounts[day, default: 0] += 1
        }

        // Streak calculation
        var streak = 0
        var cursor = today
        while (dayCounts[cursor] ?? 0) > 0 {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        if streak == 0 && !history.isEmpty { streak = 1 }

        // 12-week heatmap (84 days oldest -> newest)
        var heatmap: [Int] = []
        for offset in stride(from: 83, through: 0, by: -1) {
            if let day = calendar.date(byAdding: .day, value: -offset, to: today) {
                heatmap.append(min(4, dayCounts[day] ?? 0))
            } else {
                heatmap.append(0)
            }
        }

        let totalXP = (libraryItems.count * 20) + (chaptersRead * 15) + (repos.count * 30) + (installedExtensions.count * 25) + (treasuryItems.count * 10)
        return ReadingStatsSnapshot(
            totalLibraryCount: libraryItems.count,
            mangaCount: mangaCount,
            novelCount: novelCount,
            chaptersRead: chaptersRead,
            totalReadingMinutes: totalMinutes,
            currentStreakDays: streak,
            activeDaysLast84: heatmap,
            totalXP: totalXP
        )
    }

    public var achievements: [Achievement] {
        let stats = readingStats
        return [
            Achievement(id: "first_repo", title: "Repository Explorer", subtitle: "Connect your first extension repository", category: .explorer, iconName: "link.badge.plus", xpReward: 50, currentValue: repos.count, targetValue: 1),
            Achievement(id: "ext_collector", title: "Source Collector", subtitle: "Install 3 extensions or plugins", category: .collector, iconName: "puzzlepiece.extension.fill", xpReward: 100, currentValue: installedExtensions.count, targetValue: 3),
            Achievement(id: "first_title", title: "Shelf Starter", subtitle: "Add your first title to the library", category: .library, iconName: "books.vertical.fill", xpReward: 50, currentValue: stats.totalLibraryCount, targetValue: 1),
            Achievement(id: "library_10", title: "Growing Collection", subtitle: "Save 10 titles across manga and novels", category: .library, iconName: "square.stack.3d.up.fill", xpReward: 150, currentValue: stats.totalLibraryCount, targetValue: 10),
            Achievement(id: "dual_reader", title: "Dual Medium", subtitle: "Collect both Manga and Novels", category: .reading, iconName: "sparkles", xpReward: 120, currentValue: (stats.mangaCount > 0 ? 1 : 0) + (stats.novelCount > 0 ? 1 : 0), targetValue: 2),
            Achievement(id: "chapters_10", title: "Page Turner", subtitle: "Read 10 chapters", category: .reading, iconName: "book.pages.fill", xpReward: 100, currentValue: stats.chaptersRead, targetValue: 10),
            Achievement(id: "chapters_50", title: "Dedicated Reader", subtitle: "Read 50 chapters", category: .reading, iconName: "flame.fill", xpReward: 250, currentValue: stats.chaptersRead, targetValue: 50),
            Achievement(id: "streak_7", title: "Seven-Day Spark", subtitle: "Maintain a 7-day reading streak", category: .streak, iconName: "calendar.badge.clock", xpReward: 200, currentValue: stats.currentStreakDays, targetValue: 7),
            Achievement(id: "treasury_keeper", title: "Treasury Keeper", subtitle: "Save 3 quotes or bookmarks in your Treasury", category: .collector, iconName: "archivebox.fill", xpReward: 75, currentValue: treasuryItems.count, targetValue: 3)
        ]
    }

    // MARK: - Backup & Storage

    public func exportBackupJSON() -> String? {
        do {
            let data = try backupService.exportJSON()
            return String(data: data, encoding: .utf8)
        } catch {
            activeErrorMessage = error.localizedDescription
            return nil
        }
    }

    public func importBackupJSON(_ text: String) {
        guard let data = text.data(using: .utf8) else {
            activeErrorMessage = "Backup text is not valid UTF-8 JSON."
            return
        }
        do {
            try backupService.importJSON(data)
            reloadAll()
            activeStatusMessage = "Backup restored successfully."
        } catch {
            activeErrorMessage = "Failed to restore backup: \(error.localizedDescription)"
        }
    }

    public func importBackupFile(url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let ext = url.pathExtension.lowercased()
            if ext == "json" {
                try backupService.importJSON(data)
                reloadAll()
                activeStatusMessage = "JSON backup restored successfully."
            } else {
                let summary = try backupService.importTachibk(data)
                if let name = summary.importedUsername, !name.isEmpty {
                    readerDisplayName = name
                }
                for theme in summary.unlockedThemes {
                    unlockedIds.insert(theme)
                }
                reloadAll()
                activeStatusMessage = summary.descriptionText
            }
        } catch {
            logDiagnostic("Backup import failed: \(error.localizedDescription)")
            activeErrorMessage = "Failed to import backup: \(error.localizedDescription)"
        }
    }

    public func extensionStorageBytes() -> Int64 {
        let fm = FileManager.default
        let dir = extensionsDirectory()
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        return files.reduce(0) { sum, file in
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size)
        }
    }

    public func clearImageCache() {
        URLCache.shared.removeAllCachedResponses()
        activeStatusMessage = "Cleared cached network responses and images."
    }

    // MARK: - Downloads

    public func queueDownload(item: MediaItem, chapter: Chapter) {
        if downloads.contains(where: { $0.chapterId == chapter.id }) { return }
        downloads.append(DownloadTask(
            mediaItemId: item.id,
            chapterId: chapter.id,
            chapterName: chapter.name,
            mediaTitle: item.title,
            state: downloadsPaused ? .queued : .queued,
            progress: 0
        ))
        activeStatusMessage = "Queued \(chapter.name) for download."
    }

    public func clearDownloads() {
        downloads.removeAll()
    }

    // MARK: - Errors & Helpers

    public func handleError(_ error: Error) {
        if case let ExtensionError.cloudflareRequired(url, sourceId) = error {
            cloudflareChallenge = CloudflareChallengeRequest(url: url, sourceId: sourceId)
        } else {
            activeErrorMessage = error.localizedDescription
        }
    }

    private func extensionsDirectory() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = support.appendingPathComponent("Bokrd/Extensions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: "bokrd.aurora.preferences")
        }
    }

    private func saveTreasury() {
        if let data = try? JSONEncoder().encode(treasuryItems) {
            UserDefaults.standard.set(data, forKey: "bokrd.treasury.items")
        }
    }
}
#endif
