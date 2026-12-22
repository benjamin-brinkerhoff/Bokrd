#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct UpdatesView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdrop()
                VStack(spacing: 14) {
                    HStack {
                        Text("Updates")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    if container.recentUpdates.isEmpty {
                        Spacer()
                        VStack(spacing: 10) {
                            Image(systemName: "bell.badge")
                                .font(.system(size: 46))
                                .foregroundStyle(AuroraTheme.accent)
                            Text("No Recent Updates")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("New chapters from your library sources will appear here.")
                                .font(.caption)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        Spacer()
                    } else {
                        ScrollView {
                            VStack(spacing: 10) {
                                ForEach(container.recentUpdates) { chapter in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(chapter.name)
                                                .font(.headline)
                                                .foregroundStyle(.white)
                                            if let date = chapter.dateUpload {
                                                Text(date, style: .relative)
                                                    .font(.caption)
                                                    .foregroundStyle(AuroraTheme.textSecondary)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.bold())
                                            .foregroundStyle(AuroraTheme.textSecondary)
                                    }
                                    .padding(14)
                                    .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 100)
                        }
                    }
                }
            }
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
        }
    }
}
#endif
