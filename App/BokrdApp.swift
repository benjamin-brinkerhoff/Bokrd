import SwiftUI
import BokrdAppUI

@main
struct BokrdApp: App {
    @StateObject private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(container)
        }
    }
}
