#if canImport(SwiftUI)
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import BokrdDomain
import BokrdExtensionAPI

/// Interactive catalog browser for any installed Manga or Novel source:
/// Supports **Popular**, **Latest**, **Search**, pagination, pull-to-refresh, and opening Title Cards.
public struct SourceCatalogView: View {
    @EnvironmentObject private var container: AppContainer

    public let sourceId: Int64
    public let sourceName: String
    public let mediaType: MediaType
    public let baseUrl: String
    public let initialMode: Int

    @State private var mode: Int // 0 = Popular, 1 = Latest, 2 = Search
    @State private var query: String = ""
    @State private var page: Int = 1
    @State private var hasNextPage: Bool = false
    @State private var items: [MediaItem] = []
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var copiedTrace: Bool = false

    private let columns = [
        GridItem(.adaptive(minimum: 110), spacing: 12)
    ]

    public init(
        sourceId: Int64,
        sourceName: String,
        mediaType: MediaType,
        baseUrl: String,
        initialMode: Int = 0
    ) {
        self.sourceId = sourceId
        self.sourceName = sourceName
        self.mediaType = mediaType
        self.baseUrl = baseUrl
        self.initialMode = initialMode
        self._mode = State(initialValue: initialMode)
    }

    public var body: some View {
        ZStack {
            AuroraBackdrop()
            VStack(spacing: 12) {
                AuroraPillSwitcher(
                    options: [(0, "Popular"), (1, "Latest"), (2, "Search")],
                    selection: $mode
                )
                .padding(.horizontal, 16)
                .onChange(of: mode) { _, newMode in
                    page = 1
                    items = []
                    errorMessage = nil
                    if newMode == 2 && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return
                    }
                    Task { await load(reset: true) }
                }

                if mode == 2 {
                    HStack(spacing: 8) {
                        TextField("Search \(sourceName)...", text: $query)
                            .submitLabel(.search)
                            .onSubmit {
                                Task { await load(reset: true) }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .auroraGlassCard(cornerRadius: 14)
                        Button {
                            Task { await load(reset: true) }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .auroraCircleIconButton()
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if isLoading && items.isEmpty {
                    Spacer()
                    ProgressView("Loading from \(sourceName)...")
                        .foregroundStyle(.white)
                    Spacer()
                } else if let errorMessage, items.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.largeTitle)
                            .foregroundStyle(.orange)
                        Text("Could not load catalog")
                            .font(.headline)
                            .foregroundStyle(.white)
                        ScrollView {
                            Text(errorMessage)
                                .font(.caption2.monospaced())
                                .foregroundStyle(AuroraTheme.textSecondary)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                        }
                        .frame(maxHeight: 200)
                        .auroraGlassCard(cornerRadius: 12)
                        .padding(.horizontal, 16)
                        HStack(spacing: 10) {
                            Button("Retry") {
                                copiedTrace = false
                                Task { await load(reset: true) }
                            }
                            .font(.subheadline.bold())
                            .padding(.horizontal, 16).padding(.vertical, 9)
                            .background(AuroraTheme.pillGradient)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())

                            Button(copiedTrace ? "Copied" : "Copy Trace") {
                                #if canImport(UIKit)
                                UIPasteboard.general.string = "\(sourceName): \(errorMessage)"
                                #endif
                                copiedTrace = true
                            }
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .auroraGlassCard(cornerRadius: 18)
                            .foregroundStyle(.white)

                            if let webUrl = URL(string: baseUrl), !baseUrl.isEmpty {
                                Button("Open Web") {
                                    container.cloudflareChallenge = CloudflareChallengeRequest(url: webUrl, sourceId: sourceId)
                                }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .auroraGlassCard(cornerRadius: 18)
                                .foregroundStyle(.white)
                            }
                        }
                    }
                    Spacer()
                } else if items.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Text("Σ(ಠ_ಠ)")
                            .font(.system(size: 40))
                            .foregroundStyle(.white.opacity(0.85))
                        Text(mode == 2 ? "Enter a search query above" : "No titles returned")
                            .font(.subheadline)
                            .foregroundStyle(AuroraTheme.textSecondary)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(items) { item in
                                NavigationLink(destination: TitleCardView(item: item)) {
                                    MediaCoverCard(item: item, badgeText: item.mediaType == .novel ? "NOVEL" : nil)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 4)

                        if hasNextPage {
                            Button {
                                page += 1
                                Task { await load(reset: false) }
                            } label: {
                                if isLoading {
                                    ProgressView().padding()
                                } else {
                                    Text("Load More")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 24).padding(.vertical, 10)
                                        .auroraGlassCard(cornerRadius: 18)
                                        .foregroundStyle(.white)
                                        .padding()
                                }
                            }
                        }
                        Spacer(minLength: 90)
                    }
                    .refreshable {
                        await load(reset: true)
                    }
                }
            }
            .padding(.top, 8)
        }
        .navigationTitle(sourceName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let webUrl = URL(string: baseUrl), !baseUrl.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        container.cloudflareChallenge = CloudflareChallengeRequest(url: webUrl, sourceId: sourceId)
                    } label: {
                        Image(systemName: "globe")
                    }
                }
            }
        }
        .task {
            if items.isEmpty && mode != 2 {
                await load(reset: true)
            }
        }
    }

    private func load(reset: Bool) async {
        if reset {
            page = 1
            errorMessage = nil
        }
        if mode == 2 && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items = []
            hasNextPage = false
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let resolvedId = try await container.ensureSourceLoaded(sourceId: sourceId, mediaType: mediaType)
            let isNovelApk: Bool = {
                guard mediaType == .novel,
                      let src = container.loadedNovelSources.first(where: { $0.id == sourceId }),
                      let ext = container.installedExtensions.first(where: { $0.packageName == src.pluginId })
                else { return false }
                return ext.localPath.lowercased().hasSuffix(".apk")
            }()

            let result: MediaPage
            if mediaType == .manga || isNovelApk {
                switch mode {
                case 0:
                    result = try await container.activeMangaRuntime.popular(sourceId: resolvedId, page: page)
                case 1:
                    result = try await container.activeMangaRuntime.latest(sourceId: resolvedId, page: page)
                default:
                    result = try await container.activeMangaRuntime.search(sourceId: resolvedId, query: query, page: page, filters: [])
                }
            } else {
                switch mode {
                case 2:
                    result = try await container.novelRuntime.search(sourceId: resolvedId, query: query, page: page)
                default:
                    result = try await container.novelRuntime.popular(sourceId: resolvedId, page: page)
                }
            }

            let normalizedItems: [MediaItem]
            if isNovelApk {
                normalizedItems = result.items.map { raw in
                    var copy = raw
                    copy.id = "\(sourceId)::\(raw.url)"
                    copy.sourceId = sourceId
                    copy.mediaType = .novel
                    return copy
                }
            } else {
                normalizedItems = result.items
            }

            if reset {
                items = normalizedItems
            } else {
                items.append(contentsOf: normalizedItems)
            }
            hasNextPage = result.hasNextPage
            errorMessage = nil
        } catch let extErr as ExtensionError {
            if case .cloudflareRequired = extErr {
                container.handleError(extErr)
            } else {
                errorMessage = extErr.localizedDescription
                container.logDiagnostic("Catalog [\(sourceName)]: \(extErr.localizedDescription)")
            }
        } catch {
            errorMessage = error.localizedDescription
            container.logDiagnostic("Catalog [\(sourceName)]: \(error.localizedDescription)")
        }
    }
}
#endif
