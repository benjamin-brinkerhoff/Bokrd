#if canImport(SwiftUI)
import SwiftUI

/// Root 5-tab shell matching Tadami Aurora: `Home | Titles | Updates | Browse | More` with floating glass capsule.
public struct RootTabView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedTab: Int = 0

    public init() {}

    public var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case 0:
                    HomeView(
                        onOpenRepos: { selectedTab = 3 },
                        onOpenBrowseExtensions: { selectedTab = 3 }
                    )
                case 1:
                    LibraryView()
                case 2:
                    UpdatesView()
                case 3:
                    BrowseView()
                default:
                    MoreView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            floatingTabBar
        }
        .preferredColorScheme(.dark)
        .alert("Notice", isPresented: Binding(
            get: { container.activeErrorMessage != nil },
            set: { if !$0 { container.activeErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { container.activeErrorMessage = nil }
        } message: {
            Text(container.activeErrorMessage ?? "")
        }
        .alert("Done", isPresented: Binding(
            get: { container.activeStatusMessage != nil },
            set: { if !$0 { container.activeStatusMessage = nil } }
        )) {
            Button("OK", role: .cancel) { container.activeStatusMessage = nil }
        } message: {
            Text(container.activeStatusMessage ?? "")
        }
        #if canImport(WebKit) && canImport(UIKit)
        .sheet(item: $container.cloudflareChallenge) { challenge in
            CloudflareWebViewSheet(url: challenge.url) {
                container.cloudflareChallenge = nil
            }
        }
        #endif
        .alert("Trust Extension?", isPresented: Binding(
            get: { container.pendingTrustExtension != nil },
            set: { if !$0 { container.pendingTrustExtension = nil } }
        )) {
            Button("Trust") {
                if let ext = container.pendingTrustExtension {
                    container.trustExtension(ext)
                }
            }
            Button("Cancel", role: .cancel) { container.pendingTrustExtension = nil }
        } message: {
            if let ext = container.pendingTrustExtension {
                Text("Allow '\(ext.name)' (\(ext.packageName)) to run in Bokrd?")
            }
        }
    }

    private var floatingTabBar: some View {
        HStack(spacing: 4) {
            tabItem(index: 0, title: "Home", icon: "house.fill")
            tabItem(index: 1, title: "Titles", icon: "play.square.stack.fill")
            tabItem(index: 2, title: "Updates", icon: "seal.fill")
            tabItem(index: 3, title: "Browse", icon: "safari.fill")
            tabItem(index: 4, title: "More", icon: "ellipsis")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(AuroraTheme.surfaceSolid.opacity(0.92))
                .overlay(Capsule().stroke(AuroraTheme.glassBorder, lineWidth: 1))
                .shadow(color: .black.opacity(0.55), radius: 18, y: 6)
        )
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private func tabItem(index: Int, title: String, icon: String) -> some View {
        let isSelected = selectedTab == index
        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                selectedTab = index
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.caption2.weight(isSelected ? .bold : .medium))
            }
            .foregroundStyle(isSelected ? AuroraTheme.accent : AuroraTheme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    Capsule()
                        .fill(AuroraTheme.accent.opacity(0.20))
                        .overlay(Capsule().stroke(AuroraTheme.accent.opacity(0.45), lineWidth: 1))
                }
            }
        }
        .buttonStyle(.plain)
    }
}
#endif
