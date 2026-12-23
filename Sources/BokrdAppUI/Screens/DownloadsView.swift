#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct DownloadsView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        ZStack {
            AuroraBackdrop()
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    Button {
                        container.downloadsPaused.toggle()
                    } label: {
                        Label(container.downloadsPaused ? "Resume Queue" : "Pause Queue", systemImage: container.downloadsPaused ? "play.fill" : "pause.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(AuroraTheme.pillGradient)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    Button(role: .destructive) {
                        container.clearDownloads()
                    } label: {
                        Label("Clear", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .auroraGlassCard(cornerRadius: 20)
                            .foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 16)

                if container.downloads.isEmpty {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 46))
                            .foregroundStyle(AuroraTheme.accent)
                        Text("Download Queue Is Empty")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("Tap the download icon next to any chapter to queue it here.")
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(container.downloads) { task in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(task.mediaTitle).font(.caption).foregroundStyle(AuroraTheme.accentSecondary)
                                    Text(task.chapterName).font(.headline).foregroundStyle(.white)
                                    ProgressView(value: task.progress).tint(AuroraTheme.accent)
                                    Text(task.state.rawValue.capitalized).font(.caption2).foregroundStyle(AuroraTheme.textSecondary)
                                }
                                .padding(14)
                                .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 80)
                    }
                }
            }
        }
        .navigationTitle("Downloads")
    }
}
#endif
