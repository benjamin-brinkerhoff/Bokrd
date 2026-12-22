#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct NovelReaderView: View {
    @EnvironmentObject private var container: AppContainer
    public let item: MediaItem
    public let chapter: Chapter
    @State private var contentText: String = ""
    @State private var isLoading = false
    @State private var showAppearanceSheet = false

    public init(item: MediaItem, chapter: Chapter) {
        self.item = item
        self.chapter = chapter
    }

    public var body: some View {
        ScrollView {
            if isLoading {
                ProgressView("Loading chapter...")
                    .padding(.top, 80)
            } else {
                Text(renderedText)
                    .font(.system(size: container.preferences.novelFontSize, design: .serif))
                    .lineSpacing(container.preferences.novelLineSpacing)
                    .foregroundStyle(foregroundColor)
                    .padding(.horizontal, container.preferences.novelHorizontalMargin)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(backgroundColor.ignoresSafeArea())
        .navigationTitle(chapter.name)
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
            isLoading = true
            defer { isLoading = false }
            do {
                contentText = try await container.novelRuntime.chapterContent(sourceId: item.sourceId, chapter: chapter)
                container.recordReadingSession(item: item, chapter: chapter, durationSeconds: 120, progress: 100, completed: true)
            } catch {
                container.handleError(error)
            }
        }
    }

    private var renderedText: String {
        guard !contentText.isEmpty else {
            return "Install an LNReader v3 novel plugin to read this chapter."
        }
        let withBreaks = contentText
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "</p>", with: "\n\n", options: .caseInsensitive)
        return withBreaks
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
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
