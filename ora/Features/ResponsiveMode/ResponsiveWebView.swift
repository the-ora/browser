import CoreGraphics
import WebKit

@MainActor
enum ResponsiveWebView {
    static let zoomTolerance: CGFloat = 0.0001

    // Sets the user agent and tells whether it changed.
    @discardableResult
    static func setUserAgent(_ userAgent: String?, on webView: WKWebView) -> Bool {
        guard webView.customUserAgent != userAgent else { return false }
        webView.customUserAgent = userAgent
        return true
    }

    // Sets the page zoom when it differs.
    static func setZoom(_ zoom: CGFloat, on webView: WKWebView) {
        guard !hasZoom(zoom, webView) else { return }
        webView.pageZoom = zoom
    }

    // Tells whether the web view already has a zoom.
    static func hasZoom(_ zoom: CGFloat, _ webView: WKWebView) -> Bool {
        abs(webView.pageZoom - zoom) < zoomTolerance
    }

    // Gives a web view the frame size and zoom of a fit, for a web view that no view lays out.
    static func apply(_ fit: DeviceFit, to webView: WKWebView) {
        webView.setFrameSize(fit.frameSize)
        setZoom(fit.zoom, on: webView)
    }
}
