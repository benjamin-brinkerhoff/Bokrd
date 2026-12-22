#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct TreasuryView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var showAddNote = false
    @State private var noteTitle = ""
    @State private var noteBody = ""
    @State private var noteKind: TreasuryItemKind = .quote

    public init() {}

    public var body: some View {
        let unlockedBadges = container.achievements.filter(\.isUnlocked)
        ZStack {
            AuroraBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Unlocked badges showcase
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Unlocked Badges (\(unlockedBadges.count))")
                            .font(.headline)
                            .foregroundStyle(.white)
                        if unlockedBadges.isEmpty {
                            Text("Earn achievements to display badges inside your Treasury.")
                                .font(.caption)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(unlockedBadges) { badge in
                                        VStack(spacing: 6) {
                                            Image(systemName: badge.iconName)
                                                .font(.title2)
                                                .foregroundStyle(AuroraTheme.accentSecondary)
                                                .frame(width: 52, height: 52)
                                                .background(Circle().fill(AuroraTheme.accent.opacity(0.22)))
                                            Text(badge.title)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 90)
                                        .padding(10)
                                        .auroraGlassCard(cornerRadius: 16)
                                    }
                                }
                            }
                        }
                    }

                    // Saved quotes & bookmarks
                    HStack {
                        Text("Saved Quotes & Keepsakes")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Button { showAddNote = true } label: {
                            Label("Add", systemImage: "plus")
                                .font(.caption.bold())
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(AuroraTheme.pillGradient)
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                    }

                    if container.treasuryItems.isEmpty {
                        Text("Save favorite quotes, notes, or bookmarks from any Title Card.")
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                            .padding(20)
                            .frame(maxWidth: .infinity)
                            .auroraGlassCard()
                    } else {
                        ForEach(container.treasuryItems) { entry in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label(entry.title, systemImage: entry.kind == .quote ? "quote.opening" : "bookmark.fill")
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Button(role: .destructive) {
                                        container.deleteTreasuryItem(entry)
                                    } label: {
                                        Image(systemName: "trash").font(.caption)
                                    }
                                }
                                Text(entry.body)
                                    .font(.subheadline)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                                if let src = entry.sourceTitle, !src.isEmpty {
                                    Text(src)
                                        .font(.caption2)
                                        .foregroundStyle(AuroraTheme.accentSecondary)
                                }
                            }
                            .padding(14)
                            .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                        }
                    }
                }
                .padding(16)
                .padding(.bottom, 80)
            }
        }
        .navigationTitle("Treasury")
        .sheet(isPresented: $showAddNote) {
            NavigationStack {
                Form {
                    Picker("Type", selection: $noteKind) {
                        Text("Quote").tag(TreasuryItemKind.quote)
                        Text("Bookmark").tag(TreasuryItemKind.bookmark)
                    }
                    TextField("Title", text: $noteTitle)
                    TextField("Quote or note...", text: $noteBody, axis: .vertical)
                        .lineLimit(3...6)
                }
                .navigationTitle("Add to Treasury")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showAddNote = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            container.addTreasuryNote(kind: noteKind, title: noteTitle.isEmpty ? "Saved Note" : noteTitle, body: noteBody)
                            noteTitle = ""
                            noteBody = ""
                            showAddNote = false
                        }
                    }
                }
            }
        }
    }
}
#endif
