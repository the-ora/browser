import AppKit
import os.log
import WebKit

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "ResponsiveMode")

@MainActor
final class ResponsiveModeStore: ObservableObject {
    static let shared = ResponsiveModeStore()

    @Published private(set) var modes: [UUID: ResponsiveMode] = [:]
    @Published private(set) var fits: [UUID: DeviceFit] = [:]
    private var defaults: [UUID: WebViewDefaults] = [:]
    private var layouts: [UUID: HostedLayout] = [:]

    // Returns the mode of a tab, or nil when the tab is not in the mode.
    func mode(for tabID: UUID) -> ResponsiveMode? {
        modes[tabID]
    }

    // Returns the frame and zoom the tab's page was last shown at.
    func fit(for tabID: UUID) -> DeviceFit? {
        fits[tabID]
    }

    // Turns the mode on with the iPhone preset, or off, and reloads the page when the user agent changes.
    func toggle(tabID: UUID, page: BrowserPage) {
        change(to: modes[tabID] == nil ? .preset(.iPhone) : nil, tabID: tabID, page: page)
    }

    // Sets or clears the mode, and reloads the page after the new layout when the user agent changed.
    func change(to mode: ResponsiveMode?, tabID: UUID, page: BrowserPage) {
        guard set(mode, tabID: tabID, page: page), page.currentURL != nil else { return }
        Task { @MainActor in
            _ = await waitUntilApplied(tabID: tabID, page: page)
            page.reload()
        }
    }

    // Sets or clears the mode and user agent (a clear restores the zoom); tells whether the user agent changed.
    @discardableResult
    func set(_ mode: ResponsiveMode?, tabID: UUID, page: BrowserPage) -> Bool {
        let webView = page.engineWebView
        if let mode {
            let saved = defaults[tabID] ?? WebViewDefaults(webView)
            defaults[tabID] = saved
            modes[tabID] = mode
            logger.debug("Responsive mode \(mode.label, privacy: .public) on a tab")
            return ResponsiveWebView.setUserAgent(mode.userAgent ?? saved.userAgent, on: webView)
        }
        modes[tabID] = nil
        fits[tabID] = nil
        guard let saved = defaults.removeValue(forKey: tabID) else { return false }
        ResponsiveWebView.setZoom(saved.pageZoom, on: webView)
        return ResponsiveWebView.setUserAgent(saved.userAgent, on: webView)
    }

    // Records a layout of the tab's page and gives its web view the zoom and user agent of the mode.
    func didLayout(tabID: UUID, page: BrowserPage, mode: ResponsiveMode?, fit: DeviceFit?, frameSize: CGSize) {
        layouts[tabID] = HostedLayout(mode: mode, frameSize: frameSize)
        guard let mode, modes[tabID] == mode, let fit else { return }
        if fits[tabID] != fit { fits[tabID] = fit }
        let webView = page.engineWebView
        ResponsiveWebView.setZoom(fit.zoom, on: webView)
        let userAgent = mode.userAgent ?? defaults[tabID]?.userAgent
        if ResponsiveWebView.setUserAgent(userAgent, on: webView), webView.url != nil {
            page.reload()
        }
    }

    // Waits up to a second until the page shows the tab's mode; lays the web view out itself when no view does.
    func waitUntilApplied(tabID: UUID, page: BrowserPage) async -> Bool {
        for _ in 0 ..< 100 {
            if isApplied(tabID: tabID, page: page) { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let webView = page.engineWebView
        if let mode = modes[tabID] {
            let content = webView.superview?.bounds.size ?? webView.frame.size
            let fit = ResponsiveLayout.fit(viewport: mode.viewportSize, content: content)
            ResponsiveWebView.apply(fit, to: webView)
            fits[tabID] = fit
        }
        logger.warning("Responsive mode was applied without a hosting view")
        return false
    }

    // Tells whether the last layout shows the tab's mode and the web view has its frame and zoom.
    private func isApplied(tabID: UUID, page: BrowserPage) -> Bool {
        let webView = page.engineWebView
        guard let layout = layouts[tabID], layout.mode == modes[tabID], webView.frame.size == layout.frameSize else {
            return false
        }
        guard modes[tabID] != nil else { return true }
        guard let fit = fits[tabID] else { return false }
        return layout.frameSize == fit.frameSize && ResponsiveWebView.hasZoom(fit.zoom, webView)
    }
}
