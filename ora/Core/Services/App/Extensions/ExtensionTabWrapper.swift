import AppKit
import WebKit

/// Exposes one tab with a live `BrowserPage` to web extensions.
@available(macOS 15.4, *)
@MainActor
final class ExtensionTabWrapper: NSObject, WKWebExtensionTab {
    private(set) weak var tab: Tab?
    private unowned let manager: ExtensionManager

    init(tab: Tab, manager: ExtensionManager) {
        self.tab = tab
        self.manager = manager
        super.init()
    }

    private static func tabGoneError() -> NSError {
        ExtensionManager.extensionError(code: 1, "The tab no longer exists.")
    }

    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        manager.windowWrapper(containing: self)
    }

    func indexInWindow(for context: WKWebExtensionContext) -> Int {
        guard let window = manager.windowWrapper(containing: self) else { return NSNotFound }
        return manager.tabWrappers(in: window).firstIndex { $0 === self } ?? NSNotFound
    }

    func webView(for context: WKWebExtensionContext) -> WKWebView? {
        tab?.browserPage?.webViewForWebExtensions
    }

    func title(for context: WKWebExtensionContext) -> String? {
        tab?.title
    }

    func url(for context: WKWebExtensionContext) -> URL? {
        tab?.currentPageURL ?? tab?.url
    }

    func isPinned(for context: WKWebExtensionContext) -> Bool {
        tab?.type == .pinned
    }

    func isSelected(for context: WKWebExtensionContext) -> Bool {
        guard let tab else { return false }
        return tab.tabManager?.isActive(tab) ?? false
    }

    func isLoadingComplete(for context: WKWebExtensionContext) -> Bool {
        !(tab?.browserPage?.isLoading ?? false)
    }

    func isPlayingAudio(for context: WKWebExtensionContext) -> Bool {
        tab?.isPlayingMedia ?? false
    }

    func activate(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        guard let tab, let tabManager = tab.tabManager else {
            completionHandler(Self.tabGoneError())
            return
        }
        tabManager.activateTab(tab)
        completionHandler(nil)
    }

    func loadURL(_ url: URL, for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        guard let page = tab?.browserPage else {
            completionHandler(Self.tabGoneError())
            return
        }
        page.load(URLRequest(url: url))
        completionHandler(nil)
    }

    func reload(fromOrigin: Bool, for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        guard let tab else {
            completionHandler(Self.tabGoneError())
            return
        }
        tab.reload()
        completionHandler(nil)
    }

    func goBack(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        guard let tab else {
            completionHandler(Self.tabGoneError())
            return
        }
        tab.goBack()
        completionHandler(nil)
    }

    func goForward(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        guard let tab else {
            completionHandler(Self.tabGoneError())
            return
        }
        tab.goForward()
        completionHandler(nil)
    }

    func close(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        guard let tab, let tabManager = tab.tabManager else {
            completionHandler(Self.tabGoneError())
            return
        }
        tabManager.closeTab(tab: tab)
        completionHandler(nil)
    }

    func takeSnapshot(
        using configuration: WKSnapshotConfiguration,
        for context: WKWebExtensionContext,
        completionHandler: @escaping (NSImage?, Error?) -> Void
    ) {
        guard let tab else {
            completionHandler(nil, Self.tabGoneError())
            return
        }
        let rect: CGRect? = configuration.rect.isNull || configuration.rect.isEmpty ? nil : configuration.rect
        let snapshot = BrowserSnapshotConfiguration(rect: rect, afterScreenUpdates: configuration.afterScreenUpdates)
        tab.takeSnapshot(configuration: snapshot, completion: completionHandler)
    }

    func shouldGrantPermissionsOnUserGesture(for context: WKWebExtensionContext) -> Bool {
        true
    }
}
