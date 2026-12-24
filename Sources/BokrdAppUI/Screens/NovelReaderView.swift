#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct NovelReaderView: View {
    @EnvironmentObject private var container: AppContainer
    public let item: MediaItem
    public let chapter: Chapter
    public let allChapters: [Chapter]

    @State private var orderedChapters: [Chapter] = []
    @State private var currentChapter: Chapter
    @State private var currentText: String = ""
    @State private var currentError: String?
    @State private var isLoading = false
    @State private var isAdvancing = false
    @State private var autoAdvanceArmed = false
    @State private var preloadedChapterId: String?
    @State private var preloadedText: String?
    @State private var showAppearanceSheet = false

    public init(item: MediaItem, chapter: Chapter, allChapters: [Chapter] = []) {
        self.item = item
        self.chapter = chapter
        self.allChapters = allChapters
        self._currentChapter = State(initialValue: chapter)
    }

    private var currentIndex: Int? {
        orderedChapters.firstIndex(where: { $0.id == currentChapter.id })
    }

    private var previousChapter: Chapter? {
        guard let idx = currentIndex, idx > 0 else { return nil }
        return orderedChapters[idx - 1]
    }

    private var nextChapter: Chapter? {
        guard let idx = currentIndex, idx + 1 < orderedChapters.count else { return nil }
        return orderedChapters[idx + 1]
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Color.clear
                    .frame(height: 0)
                    .id("chapter-top")

                if isLoading {
                    ProgressView("Loading \(currentChapter.name)...")
                        .padding(.top, 80)
                        .frame(maxWidth: .infinity)
                } else {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if let prev = previousChapter {
                            Button {
                                Task { await switchToChapter(prev, scrollProxy: proxy) }
                            } label: {
                                Label("Previous: \(prev.name)", systemImage: "chevron.up")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(foregroundColor.opacity(0.75))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 12)
                                    .auroraGlassCard(cornerRadius: 10)
                            }
                        }

                        Text(currentChapter.name)
                            .font(.system(size: container.preferences.novelFontSize + 3, weight: .bold, design: .serif))
                            .foregroundStyle(foregroundColor)
                            .padding(.top, 8)

                        if let error = currentError {
                            Text("Failed to load chapter:\n\n\(error)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.red.opacity(0.95))
                                .textSelection(.enabled)
                                .padding(.vertical, 8)
                        } else {
                            Text(renderedText(for: currentText))
                                .font(.system(size: container.preferences.novelFontSize, design: .serif))
                                .lineSpacing(container.preferences.novelLineSpacing)
                                .foregroundStyle(foregroundColor)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let next = nextChapter {
                            Button {
                                Task { await switchToChapter(next, scrollProxy: proxy) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(isAdvancing ? "Loading Next Chapter..." : "Scroll or Tap for Next Chapter")
                                            .font(.caption2)
                                            .foregroundStyle(foregroundColor.opacity(0.65))
                                        Text(next.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(foregroundColor)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if isAdvancing {
                                        ProgressView()
                                    } else {
                                        Image(systemName: preloadedChapterId == next.id ? "bolt.fill" : "chevron.down")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(AuroraTheme.accentSecondary)
                                    }
                                }
                                .padding(14)
                                .auroraGlassCard(cornerRadius: 14)
                            }
                            .id("next-\(currentChapter.id)")
                            .padding(.top, 18)
                            .padding(.bottom, 120)
                            .onAppear {
                                guard autoAdvanceArmed, !isLoading, !isAdvancing else { return }
                                isAdvancing = true
                                Task {
                                    try? await Task.sleep(nanoseconds: 250_000_000)
                                    await switchToChapter(next, scrollProxy: proxy)
                                    isAdvancing = false
                                }
                            }
                        } else {
                            Text("End of available chapters")
                                .font(.footnote)
                                .foregroundStyle(foregroundColor.opacity(0.55))
                                .frame(maxWidth: .infinity)
                                .padding(.top, 20)
                                .padding(.bottom, 120)
                        }
                    }
                    .padding(.horizontal, container.preferences.novelHorizontalMargin)
                    .padding(.top, 12)
                }
            }
            .background(backgroundColor.ignoresSafeArea())
            .navigationTitle(currentChapter.name)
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
                if currentText.isEmpty && currentError == nil {
                    await switchToChapter(currentChapter, scrollProxy: proxy)
                }
            }
        }
    }

    private func switchToChapter(_ target: Chapter, scrollProxy: ScrollViewProxy) async {
        autoAdvanceArmed = false
        currentChapter = target
        currentError = nil

        if preloadedChapterId == target.id, let cached = preloadedText {
            currentText = cached
            preloadedChapterId = nil
            preloadedText = nil
            withAnimation(.easeOut(duration: 0.15)) {
                scrollProxy.scrollTo("chapter-top", anchor: .top)
            }
            if !cached.isEmpty {
                container.recordReadingSession(item: item, chapter: target, durationSeconds: 120, progress: 100, completed: true)
            }
            Task { await preloadNextChapter() }
            try? await Task.sleep(nanoseconds: 350_000_000)
            autoAdvanceArmed = true
            return
        }

        isLoading = true
        currentText = ""
        do {
            let text = try await fetchChapterText(target)
            currentText = text
            isLoading = false
            scrollProxy.scrollTo("chapter-top", anchor: .top)
            if !text.isEmpty {
                container.recordReadingSession(item: item, chapter: target, durationSeconds: 120, progress: 100, completed: true)
            }
            Task { await preloadNextChapter() }
            try? await Task.sleep(nanoseconds: 350_000_000)
            autoAdvanceArmed = true
        } catch {
            currentError = error.localizedDescription
            isLoading = false
            container.logDiagnostic("NovelReader [\(target.name)]: \(error.localizedDescription)")
        }
    }

    private func preloadNextChapter() async {
        guard let next = nextChapter, preloadedChapterId != next.id else { return }
        if let text = try? await fetchChapterText(next), !text.isEmpty {
            preloadedChapterId = next.id
            preloadedText = text
        }
    }

    private func fetchChapterText(_ target: Chapter) async throws -> String {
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
        if isNovelApk {
            return try await container.dexRuntime.novelChapterText(sourceId: resolvedId, chapter: target)
        }
        return try await container.novelRuntime.chapterContent(sourceId: resolvedId, chapter: target)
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
