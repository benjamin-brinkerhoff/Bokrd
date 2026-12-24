#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct GlobalSearchView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var query = ""
    @State private var selectedMedia: MediaType = .manga
    @State private var results: [(sourceName: String, items: [MediaItem], error: String?)] = []
    @State private var isSearching = false

    public init() {}

    public var body: some View {
        ZStack {
            AuroraBackdrop()
            VStack(spacing: 14) {
                AuroraPillSwitcher(
                    options: [(.manga, "Manga"), (.novel, "Novel")],
                    selection: $selectedMedia
                )
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    TextField("Search all installed \(selectedMedia.rawValue) sources...", text: $query)
                        .submitLabel(.search)
                        .onSubmit { Task { await runSearch() } }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .auroraGlassCard(cornerRadius: 14)
                    Button {
                        Task { await runSearch() }
                    } label: {
                        Image(systemName: "magnifyingglass").auroraCircleIconButton()
                    }
                }
                .padding(.horizontal, 16)

                if isSearching {
                    ProgressView("Searching sources...").padding(.top, 24)
                    Spacer()
                } else if results.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "globe.badge.chevron.backward")
                            .font(.largeTitle)
                            .foregroundStyle(AuroraTheme.accent)
                        Text("Global Search")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("Search across every installed source at once.")
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(results.enumerated()), id: \.offset) { _, group in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(group.sourceName)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    if let err = group.error {
                                        Text(err)
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    } else if group.items.isEmpty {
                                        Text("No matches")
                                            .font(.caption)
                                            .foregroundStyle(AuroraTheme.textSecondary)
                                    } else {
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 12) {
                                                ForEach(group.items) { item in
                                                    NavigationLink(destination: TitleCardView(item: item)) {
                                                        MediaCoverCard(item: item)
                                                            .frame(width: 108)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                .padding(14)
                                .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 90)
                    }
                }
            }
            .padding(.top, 8)
        }
        .navigationTitle("Global Search")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func runSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        defer { isSearching = false }

        var collected: [(String, [MediaItem], String?)] = []
        if selectedMedia == .manga {
            for src in container.loadedMangaSources {
                do {
                    let resolvedId = try await container.ensureSourceLoaded(sourceId: src.id, mediaType: .manga)
                    let page = try await container.activeMangaRuntime.search(sourceId: resolvedId, query: trimmed, page: 1, filters: [])
                    collected.append((src.name, page.items, nil))
                } catch {
                    collected.append((src.name, [], error.localizedDescription))
                }
            }
        } else {
            for src in container.loadedNovelSources {
                do {
                    let resolvedId = try await container.ensureSourceLoaded(sourceId: src.id, mediaType: .novel)
                    let isNovelApk: Bool = {
                        guard let ext = container.installedExtensions.first(where: { $0.packageName == src.pluginId }) else {
                            return false
                        }
                        return ext.localPath.lowercased().hasSuffix(".apk")
                    }()
                    if isNovelApk {
                        let page = try await container.activeMangaRuntime.search(sourceId: resolvedId, query: trimmed, page: 1, filters: [])
                        let normalized = page.items.map { raw -> MediaItem in
                            var copy = raw
                            copy.id = "\(src.id)::\(raw.url)"
                            copy.sourceId = src.id
                            copy.mediaType = .novel
                            return copy
                        }
                        collected.append((src.name, normalized, nil))
                    } else {
                        let page = try await container.novelRuntime.search(sourceId: resolvedId, query: trimmed, page: 1)
                        collected.append((src.name, page.items, nil))
                    }
                } catch {
                    collected.append((src.name, [], error.localizedDescription))
                }
            }
        }
        results = collected
    }
}
#endif
