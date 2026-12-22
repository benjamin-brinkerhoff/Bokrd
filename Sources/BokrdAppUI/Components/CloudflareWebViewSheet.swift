#if canImport(SwiftUI) && canImport(WebKit) && canImport(UIKit)
import SwiftUI
import WebKit

public struct CloudflareWebViewSheet: View {
    public let url: URL
    public let onSolved: () -> Void
    @Environment(\.dismiss) private var dismiss

    public init(url: URL, onSolved: @escaping () -> Void) {
        self.url = url
        self.onSolved = onSolved
    }

    public var body: some View {
        NavigationStack {
            CookieSharingWebView(url: url)
                .navigationTitle("Browser Check")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
                                let shared = HTTPCookieStorage.shared
                                for cookie in cookies {
                                    shared.setCookie(cookie)
                                }
                                DispatchQueue.main.async {
                                    onSolved()
                                    dismiss()
                                }
                            }
                        }
                    }
                }
        }
    }
}

private struct CookieSharingWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                let shared = HTTPCookieStorage.shared
                for cookie in cookies {
                    shared.setCookie(cookie)
                }
            }
        }
    }
}
#endif
