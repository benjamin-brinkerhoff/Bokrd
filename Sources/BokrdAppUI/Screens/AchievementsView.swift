#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct AchievementsView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedCategory: AchievementCategory?

    public init() {}

    public var body: some View {
        let all = container.achievements
        let unlockedCount = all.filter(\.isUnlocked).count
        let filtered = all.filter { selectedCategory == nil || $0.category == selectedCategory }

        ZStack {
            AuroraBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Summary banner
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(unlockedCount) / \(all.count) Unlocked")
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                            Text("Level \(container.readingStats.level) • \(container.readingStats.totalXP) XP")
                                .font(.subheadline)
                                .foregroundStyle(AuroraTheme.accentSecondary)
                        }
                        Spacer()
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(AuroraTheme.accent)
                    }
                    .padding(18)
                    .background(AuroraTheme.heroGradient)
                    .clipShape(RoundedRectangle(cornerRadius: AuroraTheme.cardRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: AuroraTheme.cardRadius, style: .continuous).stroke(AuroraTheme.glassBorder, lineWidth: 1))

                    // Category chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("All", isSelected: selectedCategory == nil) { selectedCategory = nil }
                            ForEach(AchievementCategory.allCases, id: \.self) { cat in
                                chip(cat.displayName, isSelected: selectedCategory == cat) { selectedCategory = cat }
                            }
                        }
                    }

                    ForEach(filtered) { ach in
                        HStack(spacing: 14) {
                            Image(systemName: ach.iconName)
                                .font(.title2)
                                .foregroundStyle(ach.isUnlocked ? AuroraTheme.accentSecondary : AuroraTheme.textSecondary)
                                .frame(width: 48, height: 48)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(ach.isUnlocked ? AuroraTheme.accent.opacity(0.24) : Color.white.opacity(0.06))
                                )
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(ach.title)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("+\(ach.xpReward) XP")
                                        .font(.caption2.bold())
                                        .foregroundStyle(ach.isUnlocked ? AuroraTheme.accentSecondary : AuroraTheme.textSecondary)
                                }
                                Text(ach.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                                ProgressView(value: ach.progress)
                                    .tint(ach.isUnlocked ? AuroraTheme.accentSecondary : AuroraTheme.accent)
                                Text("\(min(ach.currentValue, ach.targetValue)) / \(ach.targetValue)")
                                    .font(.caption2)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                            }
                        }
                        .padding(14)
                        .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                    }
                }
                .padding(16)
                .padding(.bottom, 80)
            }
        }
        .navigationTitle("Achievements")
    }

    private func chip(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(isSelected ? AuroraTheme.accent.opacity(0.3) : AuroraTheme.surface)
                        .overlay(Capsule().stroke(isSelected ? AuroraTheme.accent : AuroraTheme.glassBorder, lineWidth: 1))
                )
                .foregroundStyle(isSelected ? .white : AuroraTheme.textSecondary)
        }
    }
}
#endif
