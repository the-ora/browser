import Foundation

/// Availability-free entry points for the rest of the app. Web extensions
/// need macOS 15.4 while Ora still runs on 15.0, so every call is a no-op on
/// older systems and callers don't need their own `#available` checks.
///
/// All calls are expected on the main thread (tab and page lifecycle already are).
enum WebExtensionsBridge {
    /// Creates the extension controller, hands it to the browser engine so new
    /// pages pick it up, and loads the installed extensions. Call at launch,
    /// before the first page is created.
    static func start() {
        guard #available(macOS 15.4, *) else { return }
        onMain {
            let manager = ExtensionManager.shared
            BrowserEngine.shared.webExtensionController = manager.controller
            manager.loadInstalledExtensions()
        }
    }

    static func registerWindow(for tabManager: TabManager) {
        guard #available(macOS 15.4, *) else { return }
        onMain {
            ExtensionManager.shared.registerWindow(for: tabManager)
        }
    }

    static func unregisterWindow(for tabManager: TabManager) {
        guard #available(macOS 15.4, *) else { return }
        onMain {
            ExtensionManager.shared.unregisterWindow(for: tabManager)
        }
    }

    static func tabDidCreatePage(_ tab: Tab) {
        guard #available(macOS 15.4, *),
              !tab.isPrivate,
              tab.browserPage?.hasWebExtensionController == true
        else {
            return
        }
        onMain {
            ExtensionManager.shared.tabDidCreatePage(tab)
        }
    }

    static func tabWillTearDownPage(_ tab: Tab) {
        guard #available(macOS 15.4, *), !tab.isPrivate else { return }
        onMain {
            ExtensionManager.shared.tabWillTearDownPage(tab)
        }
    }

    static func tabDidActivate(_ tab: Tab, previous: Tab?) {
        guard #available(macOS 15.4, *), !tab.isPrivate else { return }
        onMain {
            ExtensionManager.shared.tabDidActivate(tab, previous: previous)
        }
    }

    static func tabDidChangeProperties(_ tab: Tab) {
        guard #available(macOS 15.4, *), !tab.isPrivate else { return }
        onMain {
            ExtensionManager.shared.tabDidChangeProperties(tab)
        }
    }

    /// An "Add to Ora" click on the Chrome Web Store. Ignored unless it comes
    /// from the store's own main frame in a normal window.
    static func handleChromeWebStoreMessage(_ message: BrowserScriptMessage, page: BrowserPage, tab: Tab) {
        guard #available(macOS 15.4, *),
              !tab.isPrivate,
              message.isMainFrame,
              let origin = message.frameOrigin,
              ChromeWebStore.isStoreOrigin(scheme: origin.scheme, host: origin.host, port: origin.port),
              let id = ChromeWebStore.installRequestID(from: message.body)
        else {
            return
        }
        onMain {
            Task { @MainActor in
                let result = await ExtensionManager.shared.installFromChromeWebStore(id: id)
                if let script = ChromeWebStoreScript.stateUpdate(extensionID: id, state: result.rawValue) {
                    page.evaluateJavaScript(script)
                }
            }
        }
    }

    private static func onMain(_ body: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(body)
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated(body)
            }
        }
    }
}
