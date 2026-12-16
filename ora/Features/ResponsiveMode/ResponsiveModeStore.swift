import AppKit
import os.log

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "ResponsiveMode")

@MainActor
final class ResponsiveModeStore: ObservableObject {
    static let shared = ResponsiveModeStore()

    @Published private(set) var modes: [UUID: ResponsiveMode] = [:]
    @Published private(set) var fits: [UUID: DeviceFit] = [:]
    private var defaults: [UUID: WebViewDefaults] = [:]
    private var layouts: [UUID: HostedLayout] = [:]
    private var awaitingOffLayout: Set<UUID> = []
    private var pendingReloads: [UUID: Task<Void, Never>] = [:]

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

    // Sets or clears the mode, and reloads the page once after the new layout when the user agent changed.
    func change(to mode: ResponsiveMode?, tabID: UUID, page: BrowserPage) {
        guard set(mode, tabID: tabID, page: page), page.currentURL != nil else { return }
        pendingReloads[tabID]?.cancel()
        let reload = Task { @MainActor in
            await reloadAfterLayout(tabID: tabID, page: page)
        }
        pendingReloads[tabID] = reload
        Task { @MainActor in
            await reload.value
            if pendingReloads[tabID] == reload { pendingReloads[tabID] = nil }
        }
    }

    // Removes everything the store keeps for a tab that is gone.
    func forget(tabID: UUID) {
        pendingReloads.removeValue(forKey: tabID)?.cancel()
        modes[tabID] = nil
        fits[tabID] = nil
        defaults[tabID] = nil
        layouts[tabID] = nil
        awaitingOffLayout.remove(tabID)
    }

    // Counts the entries kept for a tab in the private tables.
    func keptEntryCount(for tabID: UUID) -> Int {
        [defaults[tabID] != nil, layouts[tabID] != nil, awaitingOffLayout.contains(tabID), pendingReloads[tabID] != nil]
            .filter { $0 }.count
    }

    // Counts the reloads that wait for a tab (0 or 1).
    func pendingReloadCount(for tabID: UUID) -> Int {
        pendingReloads[tabID] == nil ? 0 : 1
    }

    // Waits for the layout of the mode and reloads the page, unless a newer change cancelled this one.
    private func reloadAfterLayout(tabID: UUID, page: BrowserPage) async {
        _ = await waitUntilApplied(tabID: tabID, page: page)
        guard !Task.isCancelled else { return }
        page.reload()
    }

    // Sets or clears the mode and user agent (a clear restores the zoom); tells whether the user agent changed.
    @discardableResult
    func set(_ mode: ResponsiveMode?, tabID: UUID, page: BrowserPage) -> Bool {
        if let mode {
            let saved = defaults[tabID] ?? WebViewDefaults(page)
            defaults[tabID] = saved
            modes[tabID] = mode
            logger.debug("Responsive mode \(mode.label, privacy: .public) on a tab")
            return ResponsiveWebView.setUserAgent(mode.userAgent ?? saved.userAgent, on: page)
        }
        if modes[tabID] != nil { awaitingOffLayout.insert(tabID) }
        modes[tabID] = nil
        fits[tabID] = nil
        guard let saved = defaults.removeValue(forKey: tabID) else { return false }
        ResponsiveWebView.setZoom(saved.pageZoom, on: page)
        return ResponsiveWebView.setUserAgent(saved.userAgent, on: page)
    }

    // Records a layout of the tab's page and gives its web view the zoom and user agent of the mode.
    func didLayout(tabID: UUID, page: BrowserPage, mode: ResponsiveMode?, fit: DeviceFit?, frameSize: CGSize) {
        if mode != nil || awaitingOffLayout.contains(tabID) {
            layouts[tabID] = HostedLayout(mode: mode, frameSize: frameSize)
        } else {
            layouts[tabID] = nil
        }
        guard let mode, modes[tabID] == mode, let fit else { return }
        if fits[tabID] != fit { fits[tabID] = fit }
        ResponsiveWebView.setZoom(fit.zoom, on: page)
        let userAgent = mode.userAgent ?? defaults[tabID]?.userAgent
        if ResponsiveWebView.setUserAgent(userAgent, on: page), page.currentURL != nil {
            page.reload()
        }
    }

    // Waits up to a second until the page shows the tab's mode; lays the page out itself when no view does.
    func waitUntilApplied(tabID: UUID, page: BrowserPage) async -> Bool {
        for _ in 0 ..< 100 {
            if Task.isCancelled { return false }
            if isApplied(tabID: tabID, page: page) {
                finishOffSwitch(tabID: tabID)
                return true
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        if Task.isCancelled { return false }
        if let mode = modes[tabID] {
            let content = page.hostSize ?? page.frameSize
            if content.width > 0, content.height > 0 {
                let fit = ResponsiveLayout.fit(viewport: mode.viewportSize, content: content)
                ResponsiveWebView.apply(fit, to: page)
                fits[tabID] = fit
            }
        }
        finishOffSwitch(tabID: tabID)
        logger.warning("Responsive mode was applied without a hosting view")
        return false
    }

    // Drops the layout kept for a tab that left the mode once the switch is done.
    private func finishOffSwitch(tabID: UUID) {
        guard modes[tabID] == nil else { return }
        awaitingOffLayout.remove(tabID)
        layouts[tabID] = nil
    }

    // Tells whether the last layout shows the tab's mode and the page has its frame and zoom.
    private func isApplied(tabID: UUID, page: BrowserPage) -> Bool {
        guard let layout = layouts[tabID], layout.mode == modes[tabID], page.frameSize == layout.frameSize else {
            return false
        }
        guard modes[tabID] != nil else { return true }
        guard let fit = fits[tabID] else { return false }
        return layout.frameSize == fit.frameSize && ResponsiveWebView.hasZoom(fit.zoom, page)
    }
}
