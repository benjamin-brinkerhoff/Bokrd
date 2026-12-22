#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain
import BokrdExtensionAPI

/// Tadami Aurora `More` screen matching screenshot `7.jpg` with hairline-rimmed rounded glass cards.
public struct MoreView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("More")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.top, 8)
                            .padding(.bottom, 6)

                        moreLink(title: "History", icon: "clock.arrow.circlepath") {
                            HistoryView()
                        }
                        moreLink(title: "Settings", icon: "gearshape.fill") {
                            SettingsView()
                        }
                        moreLink(title: "Manga reader", icon: "book.pages.fill") {
                            MangaReaderSettingsView()
                        }
                        moreLink(title: "Novel Reader", icon: "text.book.closed.fill") {
                            NovelReaderSettingsView()
                        }
                        moreLink(title: "Statistics", icon: "chart.line.uptrend.xyaxis") {
                            StatisticsView()
                        }
                        moreLink(title: "Achievements", icon: "trophy.fill") {
                            AchievementsView()
                        }
                        moreLink(title: "Treasury", icon: "archivebox.fill") {
                            TreasuryView()
                        }
                        moreLink(title: "Data & Storage", icon: "externaldrive.fill") {
                            DataStorageView()
                        }
                        moreLink(
                            title: "Downloads",
                            subtitle: container.downloads.isEmpty ? nil : "\(container.downloads.count) queued",
                            icon: "arrow.down.circle.fill"
                        ) {
                            DownloadsView()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
            }
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
        }
    }

    private func moreLink<Destination: View>(
        title: String,
        subtitle: String? = nil,
        icon: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(AuroraTheme.accent)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline.weight(.medium))
                        .foregroundStyle(.white)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(AuroraTheme.textSecondary.opacity(0.6))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        Form {
            Section("Aurora Appearance") {
                Picker("Home Card Style", selection: $container.preferences.homeRecentCardStyle) {
                    ForEach(HomeRecentCardStyle.allCases, id: \.self) { style in
                        Text(style.rawValue.capitalized).tag(style)
                    }
                }
                Toggle("Show NSFW Sources", isOn: $container.preferences.showNsfwSources)
            }
            Section("Extension Runtime") {
                Toggle("Enhanced ART/JIT Mode (Experimental)", isOn: $container.preferences.preferEnhancedArtRuntime)
                Text("Active: \(container.activeMangaRuntime.runtimeMode.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
    }
}

struct MangaReaderSettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        Form {
            Picker("Default Reading Mode", selection: $container.preferences.mangaReadingMode) {
                Text("Vertical Webtoon").tag(MangaReadingMode.verticalWebtoon)
                Text("Paged LTR").tag(MangaReadingMode.pagedLTR)
                Text("Paged RTL").tag(MangaReadingMode.pagedRTL)
            }
        }
        .navigationTitle("Manga reader")
    }
}

struct NovelReaderSettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        Form {
            Picker("Theme", selection: $container.preferences.novelReaderTheme) {
                ForEach(NovelReaderTheme.allCases, id: \.self) { theme in
                    Text(theme.rawValue.capitalized).tag(theme)
                }
            }
            Slider(value: $container.preferences.novelFontSize, in: 13...28, step: 1) {
                Text("Font Size: \(Int(container.preferences.novelFontSize))")
            }
            Slider(value: $container.preferences.novelLineSpacing, in: 2...16, step: 1) {
                Text("Line Spacing: \(Int(container.preferences.novelLineSpacing))")
            }
            Slider(value: $container.preferences.novelHorizontalMargin, in: 10...40, step: 2) {
                Text("Margins: \(Int(container.preferences.novelHorizontalMargin))")
            }
        }
        .navigationTitle("Novel Reader")
    }
}
#endif
