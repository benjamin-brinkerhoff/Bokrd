#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct UpdatesView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        NavigationStack {
            Group {
                if container.recentUpdates.isEmpty {
                    ContentUnavailableView(
                        "No Recent Updates",
                        systemImage: "bell.slash",
                        description: Text("New chapters from your library sources will show up here.")
                    )
                } else {
                    List(container.recentUpdates) { chapter in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(chapter.name)
                                .font(.headline)
                                .foregroundStyle(AuroraTheme.textPrimary)
                            if let date = chapter.dateUpload {
                                Text(date, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                            }
                        }
                        .listRowBackground(AuroraTheme.surface)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(AuroraTheme.background.ignoresSafeArea())
            .navigationTitle("Updates")
        }
    }
}
#endif
