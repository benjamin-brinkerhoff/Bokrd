#if canImport(SwiftUI)
import Foundation
import SwiftUI
import BokrdDomain
import BokrdData
import BokrdExtensionAPI
import BokrdRepoDecoder
import BokrdAndroidShims
import BokrdNovelJS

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
    public let artStubRuntime = ArtJitRuntimeStub()
    public let novelRuntime: NovelJSRuntime

    @Published public var preferences: AuroraPreferences {
        didSet { savePreferences() }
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

    @Published public var activeErrorMessage: String?
    @Published public var cloudflareChallenge: CloudflareChallengeRequest?
    @Published public var pendingTrustExtension: InstalledExtension?

    public var activeMangaRuntime: any ExtensionRuntime {
        preferences.preferEnhancedArtRuntime ? artStubRuntime : dexRuntime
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
        self.novelRuntime = NovelJSRuntime()

        if let data = UserDefaults.standard.data(forKey: "bokrd.aurora.preferences"),
           let decoded = try? JSONDecoder().decode(AuroraPreferences.self, from: data)
        {
            self.preferences = decoded
        } else {
            self.preferences = AuroraPreferences()
        }

        reloadAll()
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
        } catch {
            activeErrorMessage = error.localizedDescription
        }
    }

    public func syncRepo(_ repo: ExtensionRepo) async {
        guard let url = URL(string: repo.indexUrl) else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            switch repo.kind {
            case .mangaApk:
                let entries = try MangaRepoDecoder.decode(data: data, repoBaseURL: url)
                availableMangaEntries = entries
            case .novelJs:
                let entries = try NovelRepoDecoder.decode(data: data, repoBaseURL: url)
                availableNovelEntries = entries
            }
            var updated = repo
            updated.lastSyncedAt = Date()
            try extensionRepository.upsertRepo(updated)
            reloadAll()
        } catch {
            handleError(error)
        }
    }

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

    public func trustExtension(_ ext: InstalledExtension) {
        do {
            try extensionRepository.setExtensionTrusted(packageName: ext.packageName, trusted: true)
            pendingTrustExtension = nil
            reloadAll()
        } catch {
            activeErrorMessage = error.localizedDescription
        }
    }

    public func handleError(_ error: Error) {
        if case let ExtensionError.cloudflareRequired(url, sourceId) = error {
            cloudflareChallenge = CloudflareChallengeRequest(url: url, sourceId: sourceId)
        } else {
            activeErrorMessage = error.localizedDescription
        }
    }

    private func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: "bokrd.aurora.preferences")
        }
    }
}
#endif
