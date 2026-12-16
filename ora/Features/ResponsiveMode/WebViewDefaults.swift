import CoreGraphics

struct WebViewDefaults: Equatable {
    let userAgent: String?
    let pageZoom: CGFloat

    // Reads the user agent and zoom a page has before the mode changes them.
    @MainActor
    init(_ page: BrowserPage) {
        userAgent = page.customUserAgent
        pageZoom = page.pageZoom
    }
}
