#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct TitleCardView: View {
    @EnvironmentObject private var container: AppContainer
    public let item: MediaItem
    @State private var currentItem: MediaItem
    @State private var chapters: [Chapter] = []

    public init(item: MediaItem) {
        self.item = item
        self._currentItem = State(initialValue: item)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 16) {
                    MediaCoverCard(item: currentItem)
                        .frame(width: 112)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(currentItem.title)
                            .font(.title3.bold())
                            .foregroundStyle(AuroraTheme.textPrimary)
                        if let author = currentItem.author, !author.isEmpty {
                            Text(author)
                                .font(.subheadline)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        Text("\(currentItem.mediaType.rawValue.capitalized) • \(currentItem.status.displayName)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AuroraTheme.accentSecondary)
                    }
                    Spacer()
                }

                HStack(spacing: 12) {
                    Button {
                        container.toggleFavorite(item: currentItem)
                        currentItem.favorite.toggle()
                    } label: {
                        Label(
                            currentItem.favorite ? "In Library" : "Add to Library",
                            systemImage: currentItem.favorite ? "heart.fill" : "heart"
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(currentItem.favorite ? AnyShapeStyle(AuroraTheme.surfaceElevated) : AnyShapeStyle(AuroraTheme.pillGradient))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                    }
                    if let first = chapters.last {
                        NavigationLink {
                            if currentItem.mediaType == .manga {
                                MangaReaderView(item: currentItem, chapter: first)
                            } else {
                                NovelReaderView(item: currentItem, chapter: first)
                            }
                        } label: {
                            Label("Read", systemImage: "book.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(AuroraTheme.surfaceElevated)
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                    }
                }

                if let desc = currentItem.description, !desc.isEmpty {
                    Text(desc)
                        .font(.subheadline)
                        .foregroundStyle(AuroraTheme.textSecondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Chapters (\(chapters.count))")
                        .font(.headline)
                        .foregroundStyle(AuroraTheme.textPrimary)
                    if chapters.isEmpty {
                        Text("No chapters loaded yet.")
                            .font(.footnote)
                            .foregroundStyle(AuroraTheme.textSecondary)
                    } else {
                        ForEach(chapters) { ch in
                            NavigationLink {
                                if currentItem.mediaType == .manga {
                                    MangaReaderView(item: currentItem, chapter: ch)
                                } else {
                                    NovelReaderView(item: currentItem, chapter: ch)
                                }
                            } label: {
                                HStack {
                                    Text(ch.name)
                                        .foregroundStyle(ch.read ? AuroraTheme.textSecondary : AuroraTheme.textPrimary)
                                    Spacer()
                                    if ch.bookmark {
                                        Image(systemName: "bookmark.fill").foregroundStyle(AuroraTheme.accentSecondary)
                                    }
                                }
                                .padding()
                                .background(AuroraTheme.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .background(AuroraTheme.background.ignoresSafeArea())
        .navigationTitle(currentItem.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            if let refreshed = try? container.libraryRepository.fetchMediaItem(id: item.id) {
                currentItem = refreshed
            }
            chapters = (try? container.libraryRepository.fetchChapters(mediaItemId: item.id)) ?? []
        }
    }
}
#endif
