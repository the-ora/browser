import Foundation

extension TabManager {
    /// Turns the peeked page into a tab, keeping the page as it is (no reload,
    /// same scroll position and history) rather than loading its URL again.
    @discardableResult
    func openPeekInNewTab() -> Tab? {
        guard let session = peekController.detachSession() else {
            return nil
        }
        let page = session.page
        let sourceTab = session.sourceTab
        let historyManager = sourceTab?.historyManager ?? HistoryManager(
            modelContainer: modelContainer,
            modelContext: modelContext
        )
        guard let newTab = openTab(
            url: page.currentURL ?? session.url,
            historyManager: historyManager,
            downloadManager: sourceTab?.downloadManager,
            focusAfterOpening: false,
            isPrivate: session.isPrivate
        ) else {
            page.stopMediaAndTeardown {}
            return nil
        }

        if let title = session.title, !title.isEmpty {
            newTab.title = title
        }
        newTab.browserPage = page
        newTab.setupBrowserPageDelegate(for: page)
        newTab.syncBackgroundColorFromHex()
        newTab.isLoading = page.isLoading
        newTab.isWebViewReady = true
        activateTab(newTab)
        if !page.isLoading {
            newTab.updateHistory()
        }
        return newTab
    }
}
