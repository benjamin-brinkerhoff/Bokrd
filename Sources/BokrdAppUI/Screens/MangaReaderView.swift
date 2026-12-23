#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct MangaReaderView: View {
    @EnvironmentObject private var container: AppContainer
    public let item: MediaItem
    public let chapter: Chapter
    @State private var pages: [MangaPage] = []
    @State private var isLoading = false

    public init(item: MediaItem, chapter: Chapter) {
        self.item = item
        self.chapter = chapter
    }

    public var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading pages...")
            } else if pages.isEmpty {
                ContentUnavailableView(
                    "No Pages",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("Install and trust the source extension to load manga pages.")
                )
            } else if container.preferences.mangaReadingMode == .verticalWebtoon {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(pages) { page in
                            pageImage(page)
                        }
                    }
                }
            } else {
                TabView {
                    ForEach(container.preferences.mangaReadingMode == .pagedRTL ? pages.reversed() : pages) { page in
                        pageImage(page)
                    }
                }
                #if os(iOS)
                .tabViewStyle(.page(indexDisplayMode: .automatic))
                #endif
            }
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(chapter.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            isLoading = true
            defer { isLoading = false }
            do {
                pages = try await container.activeMangaRuntime.pages(sourceId: item.sourceId, chapter: chapter)
                if !pages.isEmpty {
                    container.recordReadingSession(item: item, chapter: chapter, durationSeconds: 120, progress: 1, completed: false)
                }
            } catch {
                container.handleError(error)
            }
        }
    }

    @ViewBuilder
    private func pageImage(_ page: MangaPage) -> some View {
        if let raw = page.imageUrl ?? Optional(page.url), let url = URL(string: raw) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFit()
                } else {
                    ProgressView().frame(height: 360)
                }
            }
        }
    }
}
#endif
