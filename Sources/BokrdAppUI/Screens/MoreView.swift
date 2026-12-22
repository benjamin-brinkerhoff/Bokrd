#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain
import BokrdExtensionAPI

public struct MoreView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var showAddRepo = false
    @State private var newRepoName = ""
    @State private var newRepoURL = ""
    @State private var newRepoKind: RepoKind = .mangaApk

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                Section("Extension Repos") {
                    ForEach(container.repos) { repo in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(repo.name).font(.headline)
                                Text("\(repo.kind == .mangaApk ? "Manga APK" : "Novel JS") • \(repo.indexUrl)")
                                    .font(.caption)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button("Sync") {
                                Task { await container.syncRepo(repo) }
                            }
                            .buttonStyle(.bordered)
                        }
                        .listRowBackground(AuroraTheme.surface)
                    }
                    Button {
                        showAddRepo = true
                    } label: {
                        Label("Add Repository", systemImage: "plus.circle.fill")
                    }
                    .listRowBackground(AuroraTheme.surface)
                }

                Section("Aurora Appearance") {
                    Picker("Home Card Style", selection: $container.preferences.homeRecentCardStyle) {
                        ForEach(HomeRecentCardStyle.allCases, id: \.self) { style in
                            Text(style.rawValue.capitalized).tag(style)
                        }
                    }
                    Picker("Manga Reading Mode", selection: $container.preferences.mangaReadingMode) {
                        Text("Webtoon").tag(MangaReadingMode.verticalWebtoon)
                        Text("Paged LTR").tag(MangaReadingMode.pagedLTR)
                        Text("Paged RTL").tag(MangaReadingMode.pagedRTL)
                    }
                    Toggle("Show NSFW Sources", isOn: $container.preferences.showNsfwSources)
                }
                .listRowBackground(AuroraTheme.surface)

                Section("Extension Runtime") {
                    Toggle("Enhanced ART/JIT Mode (Experimental)", isOn: $container.preferences.preferEnhancedArtRuntime)
                    Text("Active: \(container.activeMangaRuntime.runtimeMode.displayName)")
                        .font(.caption)
                        .foregroundStyle(AuroraTheme.textSecondary)
                }
                .listRowBackground(AuroraTheme.surface)

                Section("Library Data") {
                    LabeledContent("History Entries", value: "\(container.history.count)")
                    LabeledContent("Downloads Queued", value: "\(container.downloads.count)")
                    LabeledContent("Categories", value: "\(container.categories.count)")
                }
                .listRowBackground(AuroraTheme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(AuroraTheme.background.ignoresSafeArea())
            .navigationTitle("More")
            .sheet(isPresented: $showAddRepo) {
                NavigationStack {
                    Form {
                        TextField("Repository Name", text: $newRepoName)
                        TextField("Index URL (index.min.json / plugins.min.json)", text: $newRepoURL)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                        Picker("Repo Kind", selection: $newRepoKind) {
                            Text("Manga (Mihon/Tadami APK)").tag(RepoKind.mangaApk)
                            Text("Novels (LNReader v3 JS)").tag(RepoKind.novelJs)
                        }
                    }
                    .navigationTitle("Add Repository")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showAddRepo = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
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
    }
}
#endif
