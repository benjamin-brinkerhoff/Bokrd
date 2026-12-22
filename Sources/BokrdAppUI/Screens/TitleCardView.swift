#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct TitleCardView: View {
    @EnvironmentObject private var container: AppContainer
    public let item: MediaItem
    @State private var chapters: [Chapter] = []

    public init(item: MediaItem) {
        self.item = item
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 16) {
                    MediaCoverCard(item: item)
                        .frame(width: 112)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title)
                            .font(.title3.bold())
                            .foregroundStyle(AuroraTheme.textPrimary)
                        if let author = item.author, !author.isEmpty {
                            Text(author)
                                .font(.subheadline)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        Text("\(item.mediaType.rawValue.capitalized) • \(item.status.displayName)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AuroraTheme.accentSecondary)
                    }
                    Spacer()
                }

                HStack(spacing: 12) {
                    Button {
                        container.toggleFavorite(item: item)
                    } label: {
                        Label(
                            item.favorite ? "In Library" : "Add to Library",
                            systemImage: item.favorite ? "heart.fill" : "heart"
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(item.favorite ? AnyShapeStyle(AuroraTheme.surfaceElevated) : AnyShapeStyle(AuroraTheme.pillGradient))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                    }
                    if let first = chapters.last {
                        NavigationLink {
                            if item.mediaType == .manga {
                                MangaReaderView(item: item, chapter: first)
                            } else {
                                NovelReaderView(item: item, chapter: first)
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

                if let desc = item.description, !desc.isEmpty {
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
                                if item.mediaType == .manga {
                                    MangaReaderView(item: item, chapter: ch)
                                } else {
                                    NovelReaderView(item: item, chapter: ch)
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
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            chapters = (try? container.libraryRepository.fetchChapters(mediaItemId: item.id)) ?? []
        }
    }
}
#endif
