import Foundation

public enum AchievementCategory: String, Codable, CaseIterable, Sendable {
    case reading
    case library
    case streak
    case explorer
    case collector

    public var displayName: String {
        rawValue.capitalized
    }
}

public struct Achievement: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var category: AchievementCategory
    public var iconName: String
    public var xpReward: Int
    public var currentValue: Int
    public var targetValue: Int

    public var isUnlocked: Bool {
        currentValue >= targetValue
    }

    public var progress: Double {
        guard targetValue > 0 else { return 0 }
        return min(1.0, Double(currentValue) / Double(targetValue))
    }

    public init(
        id: String,
        title: String,
        subtitle: String,
        category: AchievementCategory,
        iconName: String,
        xpReward: Int,
        currentValue: Int,
        targetValue: Int
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.iconName = iconName
        self.xpReward = xpReward
        self.currentValue = currentValue
        self.targetValue = targetValue
    }
}

public enum TreasuryItemKind: String, Codable, CaseIterable, Sendable {
    case quote
    case bookmark
    case badge
}

public struct TreasuryItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var kind: TreasuryItemKind
    public var title: String
    public var body: String
    public var sourceTitle: String?
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        kind: TreasuryItemKind,
        title: String,
        body: String,
        sourceTitle: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.sourceTitle = sourceTitle
        self.createdAt = createdAt
    }
}

public struct ReadingStatsSnapshot: Equatable, Sendable {
    public var totalLibraryCount: Int
    public var mangaCount: Int
    public var novelCount: Int
    public var chaptersRead: Int
    public var totalReadingMinutes: Int
    public var currentStreakDays: Int
    public var activeDaysLast84: [Int] // 12 weeks x 7 days intensity (0..4)
    public var totalXP: Int

    public var level: Int {
        max(1, (totalXP / 250) + 1)
    }

    public var levelProgress: Double {
        Double(totalXP % 250) / 250.0
    }

    public init(
        totalLibraryCount: Int = 0,
        mangaCount: Int = 0,
        novelCount: Int = 0,
        chaptersRead: Int = 0,
        totalReadingMinutes: Int = 0,
        currentStreakDays: Int = 0,
        activeDaysLast84: [Int] = Array(repeating: 0, count: 84),
        totalXP: Int = 0
    ) {
        self.totalLibraryCount = totalLibraryCount
        self.mangaCount = mangaCount
        self.novelCount = novelCount
        self.chaptersRead = chaptersRead
        self.totalReadingMinutes = totalReadingMinutes
        self.currentStreakDays = currentStreakDays
        self.activeDaysLast84 = activeDaysLast84
        self.totalXP = totalXP
    }
}
