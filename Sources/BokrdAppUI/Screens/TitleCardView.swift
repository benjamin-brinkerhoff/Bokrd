#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

/// Full-bleed edge-to-edge hero Title Card matching Tadami Aurora screenshot 5.jpg.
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
        ZStack {
            AuroraBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    // Edge-to-edge hero artwork with bottom scrim
                    ZStack(alignment: .bottomLeading) {
                        Group {
                            if let thumb = currentItem.thumbnailUrl, let url = URL(string: thumb) {
                                AsyncImage(url: url) { phase in
                                    if let image = phase.image {
                                        image.resizable().scaledToFill()
                                    } else {
                                        AuroraTheme.heroGradient
                                    }
                                }
                            } else {
                                AuroraTheme.heroGradient
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 410)
                        .clipped()

                        LinearGradient(
                            colors: [.clear, AuroraTheme.backgroundDeep.opacity(0.65), AuroraTheme.backgroundDeep],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            Text(currentItem.title)
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            HStack(spacing: 10) {
                                Label("N/A", systemImage: "star.fill")
                                    .foregroundStyle(.yellow)
                                Text("•")
                                Text(currentItem.status.displayName)
                                Text("•")
                                Text("\(chapters.count) chapters")
                            }
                            .font(.subheadline)
                            .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 18)
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        // Wide glossy sky-blue primary action pill
                        if let first = chapters.last {
                            NavigationLink {
                                if currentItem.mediaType == .manga {
                                    MangaReaderView(item: currentItem, chapter: first)
                                } else {
                                    NovelReaderView(item: currentItem, chapter: first)
                                }
                            } label: {
                                Label("Start", systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 15)
                                    .background(AuroraTheme.pillGradient)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .shadow(color: AuroraTheme.accent.opacity(0.45), radius: 12, y: 4)
                            }
                        }

                        // Secondary glass actions row
                        HStack(spacing: 10) {
                            Button {
                                container.toggleFavorite(item: currentItem)
                                currentItem.favorite.toggle()
                            } label: {
                                Label(currentItem.favorite ? "In Library" : "Add", systemImage: currentItem.favorite ? "heart.fill" : "heart")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .auroraGlassCard(cornerRadius: 14)
                                    .foregroundStyle(currentItem.favorite ? AuroraTheme.accentSecondary : .white)
                            }
                            Button {
                                container.addTreasuryNote(
                                    kind: .bookmark,
                                    title: currentItem.title,
                                    body: currentItem.description ?? "Saved from Title Card",
                                    sourceTitle: currentItem.mediaType.rawValue.capitalized
                                )
                                container.activeStatusMessage = "Saved to Treasury."
                            } label: {
                                Label("Treasury", systemImage: "archivebox.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .auroraGlassCard(cornerRadius: 14)
                                    .foregroundStyle(.white)
                            }
                            if let url = URL(string: currentItem.url), url.scheme?.hasPrefix("http") == true {
                                Button {
                                    container.cloudflareChallenge = CloudflareChallengeRequest(url: url, sourceId: currentItem.sourceId)
                                } label: {
                                    Image(systemName: "globe")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(11)
                                        .auroraGlassCard(cornerRadius: 14)
                                        .foregroundStyle(.white)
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
                                .foregroundStyle(.white)
                            if chapters.isEmpty {
                                Text("No chapters loaded yet.")
                                    .font(.footnote)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                            } else {
                                ForEach(chapters) { ch in
                                    HStack {
                                        NavigationLink {
                                            if currentItem.mediaType == .manga {
                                                MangaReaderView(item: currentItem, chapter: ch)
                                            } else {
                                                NovelReaderView(item: currentItem, chapter: ch)
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(ch.name)
                                                    .foregroundStyle(ch.read ? AuroraTheme.textSecondary : .white)
                                                if let scan = ch.scanlator, !scan.isEmpty {
                                                    Text(scan).font(.caption).foregroundStyle(AuroraTheme.textSecondary)
                                                }
                                            }
                                        }
                                        Spacer()
                                        Button {
                                            container.queueDownload(item: currentItem, chapter: ch)
                                        } label: {
                                            Image(systemName: ch.downloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                                                .foregroundStyle(AuroraTheme.accentSecondary)
                                        }
                                    }
                                    .padding(14)
                                    .auroraGlassCard(cornerRadius: 14)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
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
