#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct HomeView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    greetingHeader
                    heroCard
                    recentlyReadSection
                    quickJumpSection
                }
                .padding()
            }
            .background(AuroraTheme.background.ignoresSafeArea())
            .navigationTitle("Bokrd")
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
        }
    }

    private var greetingHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greetingText)
                .font(.largeTitle.bold())
                .foregroundStyle(AuroraTheme.textPrimary)
            Text("Manga & Novels — Aurora Reading Hub")
                .font(.subheadline)
                .foregroundStyle(AuroraTheme.textSecondary)
        }
    }

    private var heroCard: some View {
        Group {
            if let featured = container.recentlyRead.first ?? container.libraryItems.first {
                NavigationLink(destination: TitleCardView(item: featured)) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(featured.mediaType == .manga ? "CONTINUE MANGA" : "CONTINUE NOVEL")
                            .font(.caption.bold())
                            .foregroundStyle(AuroraTheme.accentSecondary)
                        Text(featured.title)
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        if let desc = featured.description, !desc.isEmpty {
                            Text(desc)
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.8))
                                .lineLimit(2)
                        }
                        HStack {
                            Label("Open Title", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(AuroraTheme.pillGradient)
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            Spacer()
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AuroraTheme.heroGradient)
                    .clipShape(RoundedRectangle(cornerRadius: AuroraTheme.cardRadius))
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Welcome to Bokrd")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text("Add a manga APK repo or LNReader v3 novel repo under Browse to get started. Zero sources are bundled.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AuroraTheme.heroGradient)
                .clipShape(RoundedRectangle(cornerRadius: AuroraTheme.cardRadius))
            }
        }
    }

    private var recentlyReadSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recently Read")
                .font(.headline)
                .foregroundStyle(AuroraTheme.textPrimary)
            if container.recentlyRead.isEmpty {
                Text("Chapters you read will appear here.")
                    .font(.footnote)
                    .foregroundStyle(AuroraTheme.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(container.recentlyRead) { item in
                            NavigationLink(destination: TitleCardView(item: item)) {
                                MediaCoverCard(item: item, badgeText: item.mediaType == .manga ? "MANGA" : "NOVEL")
                                    .frame(width: cardWidth)
                            }
                        }
                    }
                }
            }
        }
    }

    private var quickJumpSection: some View {
        HStack(spacing: 12) {
            quickTile(title: "Manga Library", count: container.libraryItems.filter { $0.mediaType == .manga }.count, icon: "book.pages")
            quickTile(title: "Novel Library", count: container.libraryItems.filter { $0.mediaType == .novel }.count, icon: "text.book.closed")
        }
    }

    private func quickTile(title: String, count: Int, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(AuroraTheme.accentSecondary)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AuroraTheme.textPrimary)
            Text("\(count) titles")
                .font(.caption)
                .foregroundStyle(AuroraTheme.textSecondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AuroraTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: AuroraTheme.cardRadius))
    }

    private var cardWidth: CGFloat {
        switch container.preferences.homeRecentCardStyle {
        case .poster: return 118
        case .wide: return 180
        case .compact: return 96
        }
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }
}
#endif
