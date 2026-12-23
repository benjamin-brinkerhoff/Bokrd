#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct StatisticsView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        let stats = container.readingStats
        ZStack {
            AuroraBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Level / XP card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Level \(stats.level)")
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                            Spacer()
                            Label("\(stats.currentStreakDays)d streak", systemImage: "flame.fill")
                                .font(.caption.bold())
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule().fill(AuroraTheme.accent.opacity(0.24)))
                                .foregroundStyle(AuroraTheme.accentSecondary)
                        }
                        ProgressView(value: stats.levelProgress)
                            .tint(AuroraTheme.accent)
                        Text("\(stats.totalXP) Total XP")
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                    }
                    .padding(18)
                    .auroraGlassCard()

                    // Stat tiles
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        statTile(title: "Library Titles", value: "\(stats.totalLibraryCount)", icon: "books.vertical.fill")
                        statTile(title: "Chapters Read", value: "\(stats.chaptersRead)", icon: "book.pages.fill")
                        statTile(title: "Manga Titles", value: "\(stats.mangaCount)", icon: "photo.stack.fill")
                        statTile(title: "Novel Titles", value: "\(stats.novelCount)", icon: "text.book.closed.fill")
                        statTile(title: "Reading Time", value: "\(stats.totalReadingMinutes)m", icon: "clock.fill")
                        statTile(title: "Installed Exts", value: "\(container.installedExtensions.count)", icon: "puzzlepiece.extension.fill")
                    }

                    // 12-week activity heatmap
                    VStack(alignment: .leading, spacing: 10) {
                        Text("12-Week Activity Heatmap")
                            .font(.headline)
                            .foregroundStyle(.white)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 12), spacing: 4) {
                            ForEach(Array(stats.activeDaysLast84.enumerated()), id: \.offset) { _, intensity in
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(heatColor(intensity))
                                    .frame(height: 16)
                            }
                        }
                    }
                    .padding(18)
                    .auroraGlassCard()
                }
                .padding(16)
                .padding(.bottom, 80)
            }
        }
        .navigationTitle("Statistics")
    }

    private func statTile(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(AuroraTheme.accent)
            Text(value)
                .font(.title.bold())
                .foregroundStyle(.white)
            Text(title)
                .font(.caption)
                .foregroundStyle(AuroraTheme.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
    }

    private func heatColor(_ intensity: Int) -> Color {
        switch intensity {
        case 0: return Color.white.opacity(0.06)
        case 1: return AuroraTheme.accent.opacity(0.32)
        case 2: return AuroraTheme.accent.opacity(0.55)
        case 3: return AuroraTheme.accent.opacity(0.78)
        default: return AuroraTheme.accentSecondary
        }
    }
}
#endif
