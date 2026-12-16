import CoreGraphics
import WebKit

struct WebViewDefaults: Equatable {
    let userAgent: String?
    let pageZoom: CGFloat

    // Reads the user agent and zoom a web view has before the mode changes them.
    @MainActor
    init(_ webView: WKWebView) {
        userAgent = webView.customUserAgent
        pageZoom = webView.pageZoom
    }
}
