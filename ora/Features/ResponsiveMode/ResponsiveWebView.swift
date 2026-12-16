import CoreGraphics

@MainActor
enum ResponsiveWebView {
    static let zoomTolerance: CGFloat = 0.0001

    // Sets the user agent and tells whether it changed.
    @discardableResult
    static func setUserAgent(_ userAgent: String?, on page: BrowserPage) -> Bool {
        guard page.customUserAgent != userAgent else { return false }
        page.customUserAgent = userAgent
        return true
    }

    // Sets the page zoom when it differs.
    static func setZoom(_ zoom: CGFloat, on page: BrowserPage) {
        guard !hasZoom(zoom, page) else { return }
        page.pageZoom = zoom
    }

    // Tells whether the page already has a zoom.
    static func hasZoom(_ zoom: CGFloat, _ page: BrowserPage) -> Bool {
        abs(page.pageZoom - zoom) < zoomTolerance
    }

    // Gives a page the frame size and zoom of a fit, for a page that no view lays out.
    static func apply(_ fit: DeviceFit, to page: BrowserPage) {
        page.setFrameSize(fit.frameSize)
        setZoom(fit.zoom, on: page)
    }
}
