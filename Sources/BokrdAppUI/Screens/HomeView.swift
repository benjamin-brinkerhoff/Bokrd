#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct HomeView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedMedia: MediaType = .manga
    @State private var showRenameSheet = false
    @State private var draftName = ""

    public let onOpenRepos: () -> Void
    public let onOpenBrowseExtensions: () -> Void

    public init(
        onOpenRepos: @escaping () -> Void = {},
        onOpenBrowseExtensions: @escaping () -> Void = {}
    ) {
        self.onOpenRepos = onOpenRepos
        self.onOpenBrowseExtensions = onOpenBrowseExtensions
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        headerSection

                        AuroraPillSwitcher(
                            options: [(.manga, "Manga"), (.novel, "Novel")],
                            selection: $selectedMedia
                        )

                        if filteredRecent.isEmpty && filteredLibrary.isEmpty {
                            emptyHeroCard
                        } else {
                            if let featured = filteredRecent.first ?? filteredLibrary.first {
                                continueHeroCard(featured)
                            }
                            if !filteredRecent.isEmpty {
                                recentlyReadSection
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 100)
                }
            }
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
            .alert("Edit Display Name", isPresented: $showRenameSheet) {
                TextField("Name", text: $draftName)
                Button("Save") {
                    let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { container.readerDisplayName = trimmed }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("✦ \(greetingQuote) ✦")
                    .font(.caption.italic())
                    .foregroundStyle(AuroraTheme.textSecondary)
                HStack(spacing: 8) {
                    Text(container.readerDisplayName)
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(.white)
                    Button {
                        draftName = container.readerDisplayName
                        showRenameSheet = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption.bold())
                            .foregroundStyle(AuroraTheme.accentSecondary)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(AuroraTheme.accent.opacity(0.18)))
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.caption)
                        .foregroundStyle(AuroraTheme.accentSecondary)
                    Text("\(container.readingStats.currentStreakDays)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(AuroraTheme.surfaceElevated).overlay(Capsule().stroke(AuroraTheme.glassBorder, lineWidth: 1)))

                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(AuroraTheme.accent)
                    Image(systemName: "camera.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(Circle().fill(AuroraTheme.accent))
                }
            }
        }
    }

    private var emptyHeroCard: some View {
        VStack(spacing: 18) {
            Image(systemName: selectedMedia == .manga ? "book.pages" : "text.book.closed")
                .font(.system(size: 56))
                .foregroundStyle(AuroraTheme.accent)
                .padding(.top, 18)

            VStack(spacing: 6) {
                Text("Start reading")
                    .font(.title.bold())
                    .foregroundStyle(.white)
                Text("Add sources and find something interesting")
                    .font(.subheadline)
                    .foregroundStyle(AuroraTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 12) {
                Button(action: onOpenRepos) {
                    Label("Connect repository", systemImage: "magnifyingglass")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AuroraTheme.pillGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                Button(action: onOpenBrowseExtensions) {
                    Label("Add Extension", systemImage: "puzzlepiece.extension.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(white: 0.34).opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .auroraGlassCard(cornerRadius: 28)
    }

    private func continueHeroCard(_ featured: MediaItem) -> some View {
        NavigationLink(destination: TitleCardView(item: featured)) {
            VStack(alignment: .leading, spacing: 12) {
                Text("CONTINUE \(featured.mediaType.rawValue.uppercased())")
                    .font(.caption.bold())
                    .foregroundStyle(AuroraTheme.accentSecondary)
                Text(featured.title)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if let desc = featured.description, !desc.isEmpty {
                    Text(desc)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(2)
                }
                Label("Continue", systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(AuroraTheme.pillGradient)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AuroraTheme.heroGradient)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AuroraTheme.glassBorder, lineWidth: 1)
            )
        }
    }

    private var recentlyReadSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recently Read")
                .font(.headline)
                .foregroundStyle(.white)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(filteredRecent) { item in
                        NavigationLink(destination: TitleCardView(item: item)) {
                            MediaCoverCard(item: item, badgeText: item.mediaType == .manga ? "MANGA" : "NOVEL")
                                .frame(width: 118)
                        }
                    }
                }
            }
        }
    }

    private var filteredRecent: [MediaItem] {
        container.recentlyRead.filter { $0.mediaType == selectedMedia }
    }

    private var filteredLibrary: [MediaItem] {
        container.libraryItems.filter { $0.mediaType == selectedMedia }
    }

    private var greetingQuote: String {
        selectedMedia == .manga
            ? "Time to turn the next page..."
            : "Every chapter opens a new world..."
    }
}
#endif
