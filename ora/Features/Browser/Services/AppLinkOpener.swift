import AppKit
import WebKit

/// Hands links that belong to other apps (`tg://`, `mailto:`, `zoommtg://`) to macOS.
///
/// Any page can send the browser to such a link without a click, so the user is asked first.
@MainActor
final class AppLinkOpener {
    static let shared = AppLinkOpener()

    private let applicationURL: (URL) -> URL?
    private let openURL: (URL) -> Void
    private let present: @MainActor (NSAlert, NSWindow?, @escaping (Bool) -> Void) -> Void
    private var isAsking = false

    init(
        applicationURL: @escaping (URL) -> URL? = { NSWorkspace.shared.urlForApplication(toOpen: $0) },
        openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
        present: @escaping @MainActor (NSAlert, NSWindow?, @escaping (Bool) -> Void) -> Void = AppLinkOpener.presentAlert
    ) {
        self.applicationURL = applicationURL
        self.openURL = openURL
        self.present = present
    }

    /// Tells whether the link belongs to another app: WebKit cannot load it.
    static func isAppLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme != "webkit-extension" else { return false }
        return !WKWebView.handlesURLScheme(scheme)
    }

    /// Asks the user, then opens the link. Further links are ignored while a question is on screen.
    func open(_ link: BrowserAppLink, from window: NSWindow?) {
        guard !isAsking else { return }

        let alert = NSAlert()
        guard let appURL = applicationURL(link.url) else {
            // Pages also try links in hidden frames to find out which apps are installed.
            guard link.isMainFrame else { return }
            alert.messageText = "No app can open this link"
            alert.informativeText = "None of your apps opens “\(link.url.scheme ?? "")” links."
            alert.addButton(withTitle: "OK")
            ask(alert, in: window) { _ in }
            return
        }
        // Sending the link back to Ora would only bring it here again.
        guard Bundle(url: appURL)?.bundleIdentifier != Bundle.main.bundleIdentifier else { return }

        if link.isLinkClick, link.url.scheme?.lowercased() == "mailto" {
            openURL(link.url)
            return
        }

        let appName = FileManager.default.displayName(atPath: appURL.path).replacingOccurrences(of: ".app", with: "")
        alert.messageText = "Open this link in \(appName)?"
        alert.informativeText = "\(link.sourceHost ?? "This page") wants to open \(appName)."
        alert.addButton(withTitle: "Open \(appName)")
        alert.addButton(withTitle: "Cancel")
        ask(alert, in: window) { [openURL] accepted in
            if accepted {
                openURL(link.url)
            }
        }
    }

    private func ask(_ alert: NSAlert, in window: NSWindow?, completion: @escaping (Bool) -> Void) {
        isAsking = true
        present(alert, window) { [weak self] accepted in
            self?.isAsking = false
            completion(accepted)
        }
    }

    private static func presentAlert(
        _ alert: NSAlert,
        in window: NSWindow?,
        completion: @escaping (Bool) -> Void
    ) {
        if let window = window ?? NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window) { completion($0 == .alertFirstButtonReturn) }
        } else {
            completion(alert.runModal() == .alertFirstButtonReturn)
        }
    }
}
