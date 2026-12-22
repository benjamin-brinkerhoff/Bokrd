#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct BrowseView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedTab = 0
    @State private var query = ""

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Browse", selection: $selectedTab) {
                    Text("Manga").tag(0)
                    Text("Novels").tag(1)
                    Text("Extensions").tag(2)
                    Text("Search").tag(3)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                switch selectedTab {
                case 0: mangaSourcesList
                case 1: novelSourcesList
                case 2: extensionsList
                default: globalSearchView
                }
            }
            .background(AuroraTheme.background.ignoresSafeArea())
            .navigationTitle("Browse")
        }
    }

    private var mangaSourcesList: some View {
        Group {
            if container.loadedMangaSources.isEmpty {
                ContentUnavailableView(
                    "No Manga Sources",
                    systemImage: "book.pages",
                    description: Text("Add a Mihon/Tadami index.min.json repo in More → Extension Repos.")
                )
            } else {
                List(container.loadedMangaSources) { src in
                    VStack(alignment: .leading) {
                        Text(src.name).font(.headline)
                        Text("\(src.lang.uppercased()) • \(src.baseUrl)")
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                    }
                    .listRowBackground(AuroraTheme.surface)
                }
                .scrollContentBackground(.hidden)
            }
        }
    }

    private var novelSourcesList: some View {
        Group {
            if container.loadedNovelSources.isEmpty {
                ContentUnavailableView(
                    "No Novel Sources",
                    systemImage: "text.book.closed",
                    description: Text("Add an LNReader v3 plugins.min.json repo in More → Extension Repos.")
                )
            } else {
                List(container.loadedNovelSources) { src in
                    VStack(alignment: .leading) {
                        Text(src.name).font(.headline)
                        Text("\(src.lang) • \(src.siteUrl)")
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                    }
                    .listRowBackground(AuroraTheme.surface)
                }
                .scrollContentBackground(.hidden)
            }
        }
    }

    private var extensionsList: some View {
        List {
            if !container.installedExtensions.isEmpty {
                Section("Installed") {
                    ForEach(container.installedExtensions) { ext in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(ext.name).font(.headline)
                                Text("\(ext.lang.uppercased()) • v\(ext.versionName) • \(ext.trusted ? "Trusted" : "Untrusted")")
                                    .font(.caption)
                                    .foregroundStyle(ext.trusted ? AuroraTheme.accentSecondary : .orange)
                            }
                            Spacer()
                            if !ext.trusted {
                                Button("Trust") { container.pendingTrustExtension = ext }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.orange)
                            }
                        }
                        .listRowBackground(AuroraTheme.surface)
                    }
                }
            }
            if !container.availableMangaEntries.isEmpty {
                Section("Available Manga Extensions (APK)") {
                    ForEach(container.availableMangaEntries, id: \.pkg) { entry in
                        VStack(alignment: .leading) {
                            Text(entry.name).font(.headline)
                            Text("\(entry.lang.uppercased()) • v\(entry.version)")
                                .font(.caption)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        .listRowBackground(AuroraTheme.surface)
                    }
                }
            }
            if !container.availableNovelEntries.isEmpty {
                Section("Available Novel Plugins (LNReader v3 JS)") {
                    ForEach(container.availableNovelEntries, id: \.id) { entry in
                        VStack(alignment: .leading) {
                            Text(entry.name).font(.headline)
                            Text("\(entry.lang) • v\(entry.version)")
                                .font(.caption)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        .listRowBackground(AuroraTheme.surface)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private var globalSearchView: some View {
        VStack {
            TextField("Search across all sources...", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal)
            Spacer()
            ContentUnavailableView(
                "Global Search",
                systemImage: "magnifyingglass",
                description: Text("Enter a title to search installed manga and novel sources.")
            )
            Spacer()
        }
    }
}
#endif
