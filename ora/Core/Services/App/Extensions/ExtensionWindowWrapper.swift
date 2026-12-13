import AppKit
import WebKit

/// Exposes one (non-private) browser window, i.e. one `TabManager`, to web extensions.
@available(macOS 15.4, *)
@MainActor
final class ExtensionWindowWrapper: NSObject, WKWebExtensionWindow {
    private(set) weak var tabManager: TabManager?
    private unowned let manager: ExtensionManager

    init(tabManager: TabManager, manager: ExtensionManager) {
        self.tabManager = tabManager
        self.manager = manager
        super.init()
    }

    /// The window hosting this tab manager's pages, if any page is on screen.
    var nsWindow: NSWindow? {
        if let window = tabManager?.activeTab?.pageWindow {
            return window
        }
        return manager.tabWrappers(in: self).lazy.compactMap { $0.tab?.pageWindow }.first
    }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] {
        manager.tabWrappers(in: self)
    }

    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? {
        guard let activeTab = tabManager?.activeTab else { return nil }
        return manager.tabWrapper(for: activeTab)
    }

    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType {
        .normal
    }

    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState {
        guard let nsWindow else { return .normal }
        if nsWindow.isMiniaturized {
            return .minimized
        }
        if nsWindow.styleMask.contains(.fullScreen) {
            return .fullscreen
        }
        return nsWindow.isZoomed ? .maximized : .normal
    }

    func isPrivate(for context: WKWebExtensionContext) -> Bool {
        // Private windows are never registered with the controller.
        false
    }

    func frame(for context: WKWebExtensionContext) -> CGRect {
        nsWindow?.frame ?? .null
    }

    func screenFrame(for context: WKWebExtensionContext) -> CGRect {
        nsWindow?.screen?.frame ?? .null
    }

    func focus(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        nsWindow?.makeKeyAndOrderFront(nil)
        completionHandler(nil)
    }
}
