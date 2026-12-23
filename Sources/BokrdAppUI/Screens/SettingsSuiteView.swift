#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain
import BokrdExtensionAPI

/// Full Tadami Aurora Settings hub mirroring `andarcanum/Tadami-Aniyomi-fork/presentation/more/settings/screen`.
struct SettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        ZStack {
            AuroraBackdrop()
            ScrollView {
                VStack(spacing: 10) {
                    settingsLink("Appearance", subtitle: "Aurora theme, card styles, E-Ink", icon: "paintbrush.fill") {
                        AppearanceSettingsView()
                    }
                    settingsLink("Library & Categories", subtitle: "\(container.categories.count) custom categories", icon: "folder.fill") {
                        CategoriesView()
                    }
                    settingsLink("Manga reader", subtitle: container.preferences.mangaReadingMode.rawValue, icon: "book.pages.fill") {
                        MangaReaderSettingsView()
                    }
                    settingsLink("Novel Reader", subtitle: "\(container.preferences.novelReaderTheme.rawValue.capitalized) • \(Int(container.preferences.novelFontSize))pt", icon: "text.book.closed.fill") {
                        NovelReaderSettingsView()
                    }
                    settingsLink("Browse & Repos", subtitle: "\(container.repos.count) repos • NSFW \(container.preferences.showNsfwSources ? "on" : "off")", icon: "safari.fill") {
                        BrowseSettingsView()
                    }
                    settingsLink("Tracking", subtitle: "AniList, MyAnimeList, Shikimori", icon: "arrow.triangle.2.circlepath") {
                        TrackingSettingsView()
                    }
                    settingsLink("Security & Privacy", subtitle: container.incognitoMode ? "Incognito ON" : "Incognito OFF", icon: "lock.shield.fill") {
                        SecuritySettingsView()
                    }
                    settingsLink("Data & Storage", subtitle: "Backup, restore & cache", icon: "externaldrive.fill") {
                        DataStorageView()
                    }
                    settingsLink("Advanced", subtitle: "Cookies, diagnostics & runtime", icon: "wrench.and.screwdriver.fill") {
                        AdvancedSettingsView()
                    }
                    settingsLink("About", subtitle: "Bokrd v\(bokrdAppVersion) • Tadami Aurora Port", icon: "info.circle.fill") {
                        AboutSettingsView()
                    }
                }
                .padding(16)
                .padding(.bottom, 80)
            }
        }
        .navigationTitle("Settings")
    }

    private func settingsLink<Destination: View>(
        _ title: String,
        subtitle: String,
        icon: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AuroraTheme.accent)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline.weight(.medium)).foregroundStyle(.white)
                    Text(subtitle).font(.caption).foregroundStyle(AuroraTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(AuroraTheme.textSecondary.opacity(0.6))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
        }
    }
}

struct AppearanceSettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        Form {
            Section("Aurora Layout") {
                Picker("Home Card Style", selection: $container.preferences.homeRecentCardStyle) {
                    ForEach(HomeRecentCardStyle.allCases, id: \.self) { style in
                        Text(style.rawValue.capitalized).tag(style)
                    }
                }
                Picker("Home Action Style", selection: $container.preferences.homeActionButtonStyle) {
                    ForEach(ActionButtonStyle.allCases, id: \.self) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                Picker("Title Card Action Style", selection: $container.preferences.titleCardActionButtonStyle) {
                    ForEach(ActionButtonStyle.allCases, id: \.self) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
            }
            Section("Display") {
                Toggle("E-Ink High Contrast Mode", isOn: $container.eInkMode)
            }
        }
        .navigationTitle("Appearance")
    }
}

struct BrowseSettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        Form {
            Section("Filtering") {
                Toggle("Show NSFW Sources", isOn: $container.preferences.showNsfwSources)
                Toggle("Downloaded Only Mode", isOn: $container.downloadedOnly)
            }
            Section("Repositories") {
                LabeledContent("Connected Repos", value: "\(container.repos.count)")
                LabeledContent("Installed Extensions", value: "\(container.installedExtensions.count)")
            }
        }
        .navigationTitle("Browse & Repos")
    }
}

struct TrackingSettingsView: View {
    var body: some View {
        List {
            Section("Trackers (Coming Soon)") {
                Label("AniList", systemImage: "sparkles")
                Label("MyAnimeList", systemImage: "list.star")
                Label("Shikimori", systemImage: "globe.asia.australia")
            }
            Section {
                Text("Tracker OAuth sync will be added in a follow-up update. Bokrd's SQLite schema already reserves optional tracking metadata.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Tracking")
    }
}

struct SecuritySettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        Form {
            Section("Privacy") {
                Toggle("Incognito Mode (Pause History & Progress)", isOn: $container.incognitoMode)
            }
            Section {
                Text("When Incognito Mode is enabled, reading manga or novels will not record History entries or update streaks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Security & Privacy")
    }
}

struct AdvancedSettingsView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        Form {
            Section("Extension Runtime") {
                Toggle("Enhanced ART/JIT Mode (Experimental)", isOn: $container.preferences.preferEnhancedArtRuntime)
                Text("Active: \(container.activeMangaRuntime.runtimeMode.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Network & Cache") {
                Button("Clear Cookies") { container.clearCookies() }
                Button("Clear Image & Network Cache") { container.clearImageCache() }
            }
            Section("Diagnostics (\(container.diagnosticLogs.count))") {
                if container.diagnosticLogs.isEmpty {
                    Text("No errors logged this session.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(container.diagnosticLogs, id: \.self) { line in
                        Text(line)
                            .font(.system(.caption2, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle("Advanced")
    }
}

private var bokrdAppVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.1"
}

private var bokrdBuildNumber: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
}

struct AboutSettingsView: View {
    var body: some View {
        Form {
            Section("Bokrd") {
                LabeledContent("Version", value: "\(bokrdAppVersion) (build \(bokrdBuildNumber))")
                LabeledContent("UI Design", value: "Tadami Aurora (iOS Port)")
                LabeledContent("License", value: "Apache 2.0")
            }
            Section("Credits") {
                Text("Inspired by andarcanum/Tadami-Aniyomi-fork, Aniyomi, Mihon, and LNReader.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("About")
    }
}
#endif
