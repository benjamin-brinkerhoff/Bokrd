#if canImport(SwiftUI)
import SwiftUI

public struct RootTabView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Label("Home", systemImage: "sparkles")
                }
            LibraryView()
                .tabItem {
                    Label("Library", systemImage: "books.vertical")
                }
            UpdatesView()
                .tabItem {
                    Label("Updates", systemImage: "bell.badge")
                }
            BrowseView()
                .tabItem {
                    Label("Browse", systemImage: "safari")
                }
            MoreView()
                .tabItem {
                    Label("More", systemImage: "ellipsis.circle")
                }
        }
        .tint(AuroraTheme.accent)
        .preferredColorScheme(.dark)
        .alert("Notice", isPresented: Binding(
            get: { container.activeErrorMessage != nil },
            set: { if !$0 { container.activeErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { container.activeErrorMessage = nil }
        } message: {
            Text(container.activeErrorMessage ?? "")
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
                Text("Allow '\(ext.name)' (\(ext.packageName)) to run in Bokrd? Its signing key changed or it is newly installed.")
            }
        }
    }
}
#endif
