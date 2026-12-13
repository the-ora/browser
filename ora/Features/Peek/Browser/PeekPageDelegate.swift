import AppKit
import os

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "Peek")

/// Delegate of the page shown in Peek. It keeps the header up to date and
/// sends what can't happen inside Peek (new tabs, downloads) to the tab the
/// link was opened from. Links clicked in Peek, Shift-clicked ones included,
/// navigate Peek itself; those that ask for a new window open a background tab.
final class PeekPageDelegate: BrowserPageDelegate {
    weak var session: PeekSession?

    func browserPage(
        _ page: BrowserPage,
        decidePolicyFor navigationAction: BrowserNavigationAction
    ) -> BrowserNavigationActionDisposition {
        // Same as in a tab: Cmd-click opens a new tab.
        guard navigationAction.modifierFlags.contains(.command),
              navigationAction.request.url != nil
        else {
            return .allow
        }
        return .openInNewTab
    }

    func browserPage(_ page: BrowserPage, didRequestOpenInNewTab url: URL) {
        MainActor.assumeIsolated {
            guard let session,
                  let tab = session.sourceTab,
                  let tabManager = tab.tabManager,
                  let historyManager = tab.historyManager
            else {
                return
            }
            // In the background: switching tabs would close Peek.
            tabManager.openTab(
                url: url,
                historyManager: historyManager,
                downloadManager: tab.downloadManager,
                focusAfterOpening: false,
                isPrivate: session.isPrivate,
                loadSilently: true
            )
        }
    }

    func browserPage(_ page: BrowserPage, didUpdateNavigation event: BrowserNavigationEvent) {
        MainActor.assumeIsolated {
            guard let session else {
                return
            }
            session.isLoading = event.isLoading
            if let url = event.url {
                session.url = url
            }
            if let title = event.title, !title.isEmpty {
                session.title = title
            }
        }
    }

    func browserPage(_ page: BrowserPage, didFailNavigationWith error: Error, failingURL: URL?) {
        // Peek has no error page yet: WebKit leaves the page blank.
        logger.error("Peek navigation failed: \(error.localizedDescription)")
    }

    func browserPage(_ page: BrowserPage, didStartDownload download: BrowserDownloadTask) {
        MainActor.assumeIsolated {
            session?.sourceTab?.downloadManager?.handleDownload(download)
        }
    }
}
