#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct NovelReaderView: View {
    private struct LoadedChapterSection: Identifiable {
        let chapter: Chapter
        var text: String
        var error: String?
        var id: String { chapter.id }
    }

    @EnvironmentObject private var container: AppContainer
    public let item: MediaItem
    public let chapter: Chapter
    public let allChapters: [Chapter]

    @State private var orderedChapters: [Chapter] = []
    @State private var sections: [LoadedChapterSection] = []
    @State private var isLoadingInitial = false
    @State private var isLoadingNext = false
    @State private var activeTitle: String = ""
    @State private var showAppearanceSheet = false

    public init(item: MediaItem, chapter: Chapter, allChapters: [Chapter] = []) {
        self.item = item
        self.chapter = chapter
        self.allChapters = allChapters
        self._activeTitle = State(initialValue: chapter.name)
    }

    private var nextChapter: Chapter? {
        guard let lastLoaded = sections.last?.chapter,
              let idx = orderedChapters.firstIndex(where: { $0.id == lastLoaded.id }),
              idx + 1 < orderedChapters.count
        else { return nil }
        return orderedChapters[idx + 1]
    }

    public var body: some View {
        ScrollView {
            if isLoadingInitial && sections.isEmpty {
                ProgressView("Loading chapter...")
                    .padding(.top, 80)
                    .frame(maxWidth: .infinity)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                        VStack(alignment: .leading, spacing: 14) {
                            if index > 0 {
                                Divider()
                                    .overlay(Color.white.opacity(0.18))
                                    .padding(.vertical, 12)
                            }

                            Text(section.chapter.name)
                                .font(.system(size: container.preferences.novelFontSize + 3, weight: .bold, design: .serif))
                                .foregroundStyle(foregroundColor)
                                .padding(.top, index == 0 ? 12 : 4)

                            if let error = section.error {
                                Text("Failed to load chapter:\n\n\(error)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.red.opacity(0.95))
                                    .textSelection(.enabled)
                                    .padding(.vertical, 8)
                            } else {
                                Text(renderedText(for: section.text))
                                    .font(.system(size: container.preferences.novelFontSize, design: .serif))
                                    .lineSpacing(container.preferences.novelLineSpacing)
                                    .foregroundStyle(foregroundColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.horizontal, container.preferences.novelHorizontalMargin)
                        .padding(.top, index == 0 ? 12 : 20)
                        .padding(.bottom, 16)
                        .onAppear {
                            activeTitle = section.chapter.name
                        }
                    }

                    if let upcoming = nextChapter {
                        VStack(spacing: 10) {
                            if isLoadingNext {
                                ProgressView("Loading \(upcoming.name)...")
                                    .foregroundStyle(foregroundColor.opacity(0.75))
                            } else {
                                Button {
                                    Task { await loadNextChapter() }
                                } label: {
                                    Text("Load Next: \(upcoming.name)")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(foregroundColor.opacity(0.85))
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .auroraGlassCard(cornerRadius: 12)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                        .padding(.bottom, 120)
                        .onAppear {
                            Task { await loadNextChapter() }
                        }
                    } else if !sections.isEmpty {
                        Text("End of available chapters")
                            .font(.footnote)
                            .foregroundStyle(foregroundColor.opacity(0.55))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 20)
                            .padding(.bottom, 120)
                    }
                }
            }
        }
        .background(backgroundColor.ignoresSafeArea())
        .navigationTitle(activeTitle.isEmpty ? chapter.name : activeTitle)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showAppearanceSheet = true } label: {
                    Image(systemName: "textformat.size")
                }
            }
        }
        .sheet(isPresented: $showAppearanceSheet) {
            NavigationStack {
                Form {
                    Picker("Theme", selection: $container.preferences.novelReaderTheme) {
                        ForEach(NovelReaderTheme.allCases, id: \.self) { theme in
                            Text(theme.rawValue.capitalized).tag(theme)
                        }
                    }
                    HStack {
                        Text("Font Size")
                        Slider(value: $container.preferences.novelFontSize, in: 13...28, step: 1)
                    }
                    HStack {
                        Text("Line Spacing")
                        Slider(value: $container.preferences.novelLineSpacing, in: 2...16, step: 1)
                    }
                    HStack {
                        Text("Margins")
                        Slider(value: $container.preferences.novelHorizontalMargin, in: 10...40, step: 2)
                    }
                }
                .navigationTitle("Reader Appearance")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
            }
            .presentationDetents([.medium])
        }
        .task {
            if orderedChapters.isEmpty {
                let sourceList = allChapters.isEmpty
                    ? ((try? container.libraryRepository.fetchChapters(mediaItemId: item.id)) ?? [chapter])
                    : allChapters
                orderedChapters = sourceList.sorted { a, b in
                    if a.chapterNumber >= 0 && b.chapterNumber >= 0 && a.chapterNumber != b.chapterNumber {
                        return a.chapterNumber < b.chapterNumber
                    }
                    return a.name.localizedStandardCompare(b.name) == .orderedAscending
                }
            }
            if sections.isEmpty {
                isLoadingInitial = true
                await appendChapter(chapter)
                isLoadingInitial = false
            }
        }
    }

    private func loadNextChapter() async {
        guard !isLoadingNext, !isLoadingInitial, let next = nextChapter else { return }
        guard !sections.contains(where: { $0.id == next.id }) else { return }
        isLoadingNext = true
        await appendChapter(next)
        isLoadingNext = false
    }

    private func appendChapter(_ target: Chapter) async {
        do {
            let isNovelApk: Bool = {
                guard let src = container.loadedNovelSources.first(where: { $0.id == item.sourceId }),
                      let ext = container.installedExtensions.first(where: { $0.packageName == src.pluginId })
                else { return false }
                return ext.localPath.lowercased().hasSuffix(".apk")
            }()
            let resolvedId = try await container.ensureSourceLoaded(
                sourceId: item.sourceId,
                mediaType: isNovelApk ? .novel : item.mediaType
            )
            let text: String
            if isNovelApk {
                text = try await container.dexRuntime.novelChapterText(sourceId: resolvedId, chapter: target)
            } else {
                text = try await container.novelRuntime.chapterContent(sourceId: resolvedId, chapter: target)
            }
            sections.append(LoadedChapterSection(chapter: target, text: text, error: nil))
            if !text.isEmpty {
                container.recordReadingSession(item: item, chapter: target, durationSeconds: 120, progress: 100, completed: true)
            }
        } catch {
            sections.append(LoadedChapterSection(chapter: target, text: "", error: error.localizedDescription))
            container.logDiagnostic("NovelReader [\(target.name)]: \(error.localizedDescription)")
        }
    }

    private func renderedText(for raw: String) -> String {
        guard !raw.isEmpty else {
            return "Install an LNReader v3 novel plugin to read this chapter."
        }
        let withBreaks = raw
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "</p>", with: "\n\n", options: .caseInsensitive)
        return withBreaks
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var backgroundColor: Color {
        switch container.preferences.novelReaderTheme {
        case .light: return Color(white: 0.98)
        case .sepia: return Color(red: 0.96, green: 0.92, blue: 0.84)
        case .dark: return AuroraTheme.background
        case .amoled: return .black
        }
    }

    private var foregroundColor: Color {
        switch container.preferences.novelReaderTheme {
        case .light, .sepia: return Color(white: 0.14)
        case .dark, .amoled: return Color(white: 0.92)
        }
    }
}
#endif
