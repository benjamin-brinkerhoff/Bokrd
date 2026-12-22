#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct HistoryView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        ZStack {
            AuroraBackdrop()
            if container.history.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 46))
                        .foregroundStyle(AuroraTheme.accent)
                    Text("No Reading History Yet")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Chapters you read will be tracked here automatically.")
                        .font(.caption)
                        .foregroundStyle(AuroraTheme.textSecondary)
                }
                .padding()
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(container.history) { entry in
                            HStack(spacing: 12) {
                                Image(systemName: "book.fill")
                                    .foregroundStyle(AuroraTheme.accent)
                                    .frame(width: 36, height: 36)
                                    .background(Circle().fill(AuroraTheme.accent.opacity(0.16)))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.chapterId)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(entry.readAt, style: .relative)
                                        .font(.caption)
                                        .foregroundStyle(AuroraTheme.textSecondary)
                                }
                                Spacer()
                                Text("\(max(1, entry.durationSeconds / 60))m")
                                    .font(.caption.bold())
                                    .foregroundStyle(AuroraTheme.accentSecondary)
                            }
                            .padding(14)
                            .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 80)
                }
            }
        }
        .navigationTitle("History")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
    }
}
#endif
