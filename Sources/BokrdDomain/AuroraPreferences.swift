import Foundation

public enum HomeRecentCardStyle: String, Codable, CaseIterable, Sendable {
    case poster
    case wide
    case compact
}

public enum ActionButtonStyle: String, Codable, CaseIterable, Sendable {
    case auroraPill
    case glassIcon
    case classicRow
}

public enum NovelReaderTheme: String, Codable, CaseIterable, Sendable {
    case light
    case sepia
    case dark
    case amoled
}

public enum MangaReadingMode: String, Codable, CaseIterable, Sendable {
    case verticalWebtoon
    case pagedLTR
    case pagedRTL
}

public struct AuroraPreferences: Codable, Equatable, Sendable {
    public var homeRecentCardStyle: HomeRecentCardStyle
    public var homeActionButtonStyle: ActionButtonStyle
    public var titleCardActionButtonStyle: ActionButtonStyle
    public var novelReaderTheme: NovelReaderTheme
    public var novelFontSize: Double
    public var novelLineSpacing: Double
    public var novelHorizontalMargin: Double
    public var mangaReadingMode: MangaReadingMode
    public var preferEnhancedArtRuntime: Bool
    public var showNsfwSources: Bool

    public init(
        homeRecentCardStyle: HomeRecentCardStyle = .poster,
        homeActionButtonStyle: ActionButtonStyle = .auroraPill,
        titleCardActionButtonStyle: ActionButtonStyle = .auroraPill,
        novelReaderTheme: NovelReaderTheme = .dark,
        novelFontSize: Double = 17,
        novelLineSpacing: Double = 6,
        novelHorizontalMargin: Double = 20,
        mangaReadingMode: MangaReadingMode = .verticalWebtoon,
        preferEnhancedArtRuntime: Bool = false,
        showNsfwSources: Bool = false
    ) {
        self.homeRecentCardStyle = homeRecentCardStyle
        self.homeActionButtonStyle = homeActionButtonStyle
        self.titleCardActionButtonStyle = titleCardActionButtonStyle
        self.novelReaderTheme = novelReaderTheme
        self.novelFontSize = novelFontSize
        self.novelLineSpacing = novelLineSpacing
        self.novelHorizontalMargin = novelHorizontalMargin
        self.mangaReadingMode = mangaReadingMode
        self.preferEnhancedArtRuntime = preferEnhancedArtRuntime
        self.showNsfwSources = showNsfwSources
    }
}
