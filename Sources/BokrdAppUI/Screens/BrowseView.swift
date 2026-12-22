#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain
import BokrdRepoDecoder

public struct BrowseView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedMedia: MediaType = .manga
    @State private var selectedSubTab: Int = 0 // 0=Sources, 1=Extensions, 2=Repos
    @State private var searchQuery = ""
    @State private var showAddRepo = false
    @State private var newRepoName = ""
    @State private var newRepoURL = ""
    @State private var newRepoKind: RepoKind = .mangaApk

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdrop()
                VStack(spacing: 14) {
                    // Header
                    HStack {
                        Text("Browse")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        NavigationLink(destination: GlobalSearchView()) {
                            Image(systemName: "magnifyingglass").auroraCircleIconButton()
                        }
                        Button {
                            selectedSubTab = 2
                            showAddRepo = true
                        } label: {
                            Image(systemName: "plus").auroraCircleIconButton()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    // Tier 1 switcher: Manga | Novel
                    AuroraPillSwitcher(
                        options: [(.manga, "Manga"), (.novel, "Novel")],
                        selection: $selectedMedia
                    )
                    .padding(.horizontal, 16)

                    // Tier 2 switcher: Sources | Extensions | Repos
                    AuroraPillSwitcher(
                        options: [(0, "Sources"), (1, "Extensions"), (2, "Repos")],
                        selection: $selectedSubTab
                    )
                    .padding(.horizontal, 16)

                    // Search field
                    TextField("Search \(selectedSubTab == 1 ? "extensions" : "sources")...", text: $searchQuery)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .auroraGlassCard(cornerRadius: 14)
                        .padding(.horizontal, 16)

                    ScrollView {
                        VStack(spacing: 12) {
                            switch selectedSubTab {
                            case 0: sourcesList
                            case 1: extensionsList
                            default: reposList
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 100)
                    }
                }
            }
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
            .sheet(isPresented: $showAddRepo) {
                addRepoSheet
            }
        }
    }

    @ViewBuilder
    private var sourcesList: some View {
        if selectedMedia == .manga {
            let sources = container.loadedMangaSources.filter {
                searchQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(searchQuery)
            }
            if sources.isEmpty {
                emptyBox(icon: "book.pages", title: "No manga sources installed", subtitle: "Sync a repo and install extensions from the Extensions tab.")
            } else {
                ForEach(sources) { src in
                    HStack(spacing: 14) {
                        NavigationLink(
                            destination: SourceCatalogView(
                                sourceId: src.id,
                                sourceName: src.name,
                                mediaType: .manga,
                                baseUrl: src.baseUrl,
                                initialMode: 0
                            )
                        ) {
                            HStack(spacing: 14) {
                                Image(systemName: "book.pages.fill")
                                    .font(.title2)
                                    .foregroundStyle(AuroraTheme.accent)
                                    .frame(width: 44, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(AuroraTheme.accent.opacity(0.14)))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(src.name).font(.headline).foregroundStyle(.white)
                                    Text("\(src.lang.uppercased()) • \(src.baseUrl)")
                                        .font(.caption)
                                        .foregroundStyle(AuroraTheme.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        Spacer()
                        NavigationLink(
                            destination: SourceCatalogView(
                                sourceId: src.id,
                                sourceName: src.name,
                                mediaType: .manga,
                                baseUrl: src.baseUrl,
                                initialMode: 1
                            )
                        ) {
                            Text("Latest")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AuroraTheme.accentSecondary)
                        }
                    }
                    .padding(14)
                    .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                }
            }
        } else {
            let sources = container.loadedNovelSources.filter {
                searchQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(searchQuery)
            }
            if sources.isEmpty {
                emptyBox(icon: "text.book.closed", title: "No novel sources installed", subtitle: "Sync a novel repo (index.pb or plugins.min.json) and install plugins.")
            } else {
                ForEach(sources) { src in
                    NavigationLink(
                        destination: SourceCatalogView(
                            sourceId: src.id,
                            sourceName: src.name,
                            mediaType: .novel,
                            baseUrl: src.siteUrl,
                            initialMode: 0
                        )
                    ) {
                        HStack(spacing: 14) {
                            Image(systemName: "text.book.closed.fill")
                                .font(.title2)
                                .foregroundStyle(AuroraTheme.accent)
                                .frame(width: 44, height: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(AuroraTheme.accent.opacity(0.14)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(src.name).font(.headline).foregroundStyle(.white)
                                Text("\(src.lang) • \(src.siteUrl)")
                                    .font(.caption)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        .padding(14)
                        .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var extensionsList: some View {
        let installed = container.installedExtensions.filter {
            $0.kind == (selectedMedia == .manga ? .mangaApk : .novelJs)
        }
        if !installed.isEmpty {
            sectionHeader("Installed (\(installed.count))")
            ForEach(installed) { ext in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ext.name).font(.headline).foregroundStyle(.white)
                        Text("\(ext.lang.uppercased()) • v\(ext.versionName) • \(ext.trusted ? "Trusted" : "Untrusted")")
                            .font(.caption)
                            .foregroundStyle(ext.trusted ? AuroraTheme.accentSecondary : .orange)
                    }
                    Spacer()
                    if !ext.trusted {
                        Button("Trust") { container.pendingTrustExtension = ext }
                            .font(.caption.bold())
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(Color.orange))
                            .foregroundStyle(.white)
                    }
                    Button(role: .destructive) {
                        container.uninstallExtension(ext)
                    } label: {
                        Image(systemName: "trash").font(.caption)
                    }
                }
                .padding(14)
                .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
            }
        }

        if selectedMedia == .manga {
            let entries = container.availableMangaEntries.filter {
                (container.preferences.showNsfwSources || !$0.isNsfw) &&
                (searchQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(searchQuery))
            }
            if entries.isEmpty {
                emptyBox(icon: "puzzlepiece.extension", title: "No manga extensions synced", subtitle: "Add a Mihon/Tadami index.pb, index.json, or index.min.json repo and tap Sync.")
            } else {
                sectionHeader("Available (\(entries.count))")
                ForEach(entries.prefix(100), id: \.pkg) { entry in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.name).font(.headline).foregroundStyle(.white).lineLimit(1)
                            Text("\(entry.lang.uppercased()) • v\(entry.version) • \(entry.sources.count) source(s)")
                                .font(.caption)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        Spacer()
                        if container.installingPackage == entry.pkg {
                            ProgressView()
                        } else if container.installedExtensions.contains(where: { $0.packageName == entry.pkg }) {
                            Text("Installed")
                                .font(.caption.bold())
                                .foregroundStyle(AuroraTheme.accentSecondary)
                        } else {
                            Button("Install") {
                                Task { await container.installMangaExtension(entry) }
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(AuroraTheme.pillGradient)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                        }
                    }
                    .padding(14)
                    .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                }
            }
        } else {
            let entries = container.availableNovelEntries.filter {
                searchQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(searchQuery)
            }
            if entries.isEmpty {
                emptyBox(icon: "puzzlepiece.extension", title: "No novel plugins synced", subtitle: "Add a NovelSourcery index.pb or LNReader v3 plugins.min.json repo and tap Sync.")
            } else {
                sectionHeader("Available (\(entries.count))")
                ForEach(entries.prefix(100), id: \.id) { entry in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.name).font(.headline).foregroundStyle(.white).lineLimit(1)
                            Text("\(entry.lang) • v\(entry.version)")
                                .font(.caption)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        Spacer()
                        if container.installingPackage == entry.id {
                            ProgressView()
                        } else if container.installedExtensions.contains(where: { $0.packageName == entry.id }) {
                            Text("Installed")
                                .font(.caption.bold())
                                .foregroundStyle(AuroraTheme.accentSecondary)
                        } else {
                            Button("Install") {
                                Task { await container.installNovelPlugin(entry) }
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(AuroraTheme.pillGradient)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                        }
                    }
                    .padding(14)
                    .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                }
            }
        }
    }

    @ViewBuilder
    private var reposList: some View {
        let filtered = container.repos.filter {
            $0.kind == (selectedMedia == .manga ? .mangaApk : .novelJs)
        }
        Button {
            newRepoKind = selectedMedia == .manga ? .mangaApk : .novelJs
            showAddRepo = true
        } label: {
            Label("Add \(selectedMedia == .manga ? "Manga" : "Novel") Repository", systemImage: "plus.circle.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(AuroraTheme.pillGradient)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }

        if filtered.isEmpty {
            emptyBox(icon: "link", title: "No repositories added", subtitle: "Supports index.pb, index.pb.gz, index.json, index.min.json, and plugins.min.json.")
        } else {
            ForEach(filtered) { repo in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(repo.name).font(.headline).foregroundStyle(.white)
                        Text(repo.indexUrl)
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        Task { await container.syncRepo(repo) }
                    } label: {
                        if container.isSyncingRepo {
                            ProgressView()
                        } else {
                            Text("Sync")
                                .font(.caption.bold())
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .background(Capsule().fill(AuroraTheme.accent.opacity(0.25)))
                                .foregroundStyle(AuroraTheme.accentSecondary)
                        }
                    }
                    Button(role: .destructive) {
                        container.deleteRepo(repo)
                    } label: {
                        Image(systemName: "trash").font(.caption)
                    }
                }
                .padding(14)
                .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AuroraTheme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }

    private func emptyBox(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(AuroraTheme.accent.opacity(0.8))
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(AuroraTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .auroraGlassCard()
    }

    private var addRepoSheet: some View {
        NavigationStack {
            Form {
                TextField("Repository Name", text: $newRepoName)
                TextField("Repo URL (index.pb / index.json / index.min.json)", text: $newRepoURL)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                Picker("Repo Kind", selection: $newRepoKind) {
                    Text("Manga (index.pb / index.min.json)").tag(RepoKind.mangaApk)
                    Text("Novels (index.pb / plugins.min.json)").tag(RepoKind.novelJs)
                }
            }
            .navigationTitle("Add Repository")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showAddRepo = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save & Sync") {
                        container.addRepo(name: newRepoName, indexUrl: newRepoURL, kind: newRepoKind)
                        newRepoName = ""
                        newRepoURL = ""
                        showAddRepo = false
                    }
                }
            }
        }
    }
}
#endif
