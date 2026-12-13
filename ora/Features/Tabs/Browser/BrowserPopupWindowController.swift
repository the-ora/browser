import AppKit
import os
import SwiftUI

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "BrowserPopup")

final class BrowserPopupState: ObservableObject {
    @Published var url: URL?
    @Published var isLoading = true
}

/// A small window for a page opened with `window.open` and window features,
/// typically a "Sign in with …" or payment flow (the-ora/browser#172).
///
/// The popup's web view is the one WebKit asked for, so `window.opener`,
/// `postMessage` and `window.close()` keep working. It is owned by the opener
/// tab's `TabBrowserPageDelegate` and closes with that tab. Dialogs, permissions
/// and new tabs are forwarded to the opener tab's delegate.
final class BrowserPopupWindowController: NSObject, NSWindowDelegate, BrowserPageDelegate {
    private static let addressBarHeight: CGFloat = 28

    let page: BrowserPage
    private let window: NSWindow
    private let state = BrowserPopupState()
    private weak var tab: Tab?
    private weak var openerDelegate: TabBrowserPageDelegate?
    private var isClosed = false

    var onClose: ((BrowserPopupWindowController) -> Void)?

    init(
        page: BrowserPage,
        features: BrowserWindowFeatures,
        tab: Tab,
        openerDelegate: TabBrowserPageDelegate,
        parentWindow: NSWindow?
    ) {
        self.page = page
        self.tab = tab
        self.openerDelegate = openerDelegate

        window = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentMinSize = BrowserPopupLayout.minimumContentSize
        window.tabbingMode = .disallowed

        super.init()

        page.delegate = self
        window.delegate = self
        window.contentView = makeContentView()

        let screen = parentWindow?.screen ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let titleBarHeight = window.frameRect(forContentRect: .zero).height
        let frame = BrowserPopupLayout.windowFrame(
            features: features,
            chromeHeight: titleBarHeight + Self.addressBarHeight,
            visibleFrame: visibleFrame,
            parentFrame: parentWindow?.frame
        )
        window.setFrame(frame, display: false)
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window.close()
    }

    // MARK: - Content

    private func makeContentView() -> NSView {
        let container = NSView()
        let addressBar = NSHostingView(
            rootView: BrowserPopupAddressBar(state: state) { [weak self] in
                self?.openInTab()
            }
        )
        let webView = page.contentView

        addressBar.translatesAutoresizingMaskIntoConstraints = false
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(addressBar)
        container.addSubview(webView)

        NSLayoutConstraint.activate([
            addressBar.topAnchor.constraint(equalTo: container.topAnchor),
            addressBar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            addressBar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            addressBar.heightAnchor.constraint(equalToConstant: Self.addressBarHeight),
            webView.topAnchor.constraint(equalTo: addressBar.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    /// Moves the popup's page into a regular tab. The tab is a fresh page, so the
    /// link back to the opener is lost; that is the trade-off the user chose.
    private func openInTab() {
        guard let url = page.currentURL ?? state.url else { return }

        openerDelegate?.browserPage(page, didRequestOpenInNewTab: url)
        close()
    }

    private func updateTitle(_ title: String?) {
        if let title, !title.isEmpty {
            window.title = title
        } else {
            window.title = BrowserPopupAddress(url: state.url).text
        }
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        guard !isClosed else { return }

        isClosed = true
        page.teardown()
        onClose?(self)
    }

    // MARK: - BrowserPageDelegate

    func browserPage(
        _ page: BrowserPage,
        decidePolicyFor navigationAction: BrowserNavigationAction
    ) -> BrowserNavigationActionDisposition {
        openerDelegate?.browserPage(page, decidePolicyFor: navigationAction) ?? .allow
    }

    func browserPage(_ page: BrowserPage, didRequestOpenInNewTab url: URL) {
        openerDelegate?.browserPage(page, didRequestOpenInNewTab: url)
    }

    func browserPage(_ page: BrowserPage, didUpdateNavigation event: BrowserNavigationEvent) {
        state.isLoading = event.isLoading
        if let url = event.url {
            state.url = url
        }
        updateTitle(event.title)
    }

    func browserPage(_ page: BrowserPage, didFailNavigationWith error: Error, failingURL: URL?) {
        logger.error("Popup navigation failed: \(error.localizedDescription, privacy: .public)")
    }

    func browserPage(
        _ page: BrowserPage,
        requestPermission permission: BrowserPermissionKind,
        origin: URL?,
        decisionHandler: @escaping (BrowserPermissionDecision) -> Void
    ) {
        guard let openerDelegate else {
            decisionHandler(.deny)
            return
        }

        openerDelegate.browserPage(
            page,
            requestPermission: permission,
            origin: origin,
            decisionHandler: decisionHandler
        )
    }

    func browserPage(
        _ page: BrowserPage,
        runOpenPanelWith options: BrowserOpenPanelOptions,
        completion: @escaping ([URL]?) -> Void
    ) {
        guard let openerDelegate else {
            completion(nil)
            return
        }

        openerDelegate.browserPage(page, runOpenPanelWith: options, completion: completion)
    }

    func browserPage(_ page: BrowserPage, runJavaScriptAlert message: String) {
        openerDelegate?.browserPage(page, runJavaScriptAlert: message)
    }

    func browserPage(_ page: BrowserPage, runJavaScriptConfirm message: String, completion: @escaping (Bool) -> Void) {
        guard let openerDelegate else {
            completion(false)
            return
        }

        openerDelegate.browserPage(page, runJavaScriptConfirm: message, completion: completion)
    }

    func browserPage(
        _ page: BrowserPage,
        runJavaScriptPrompt prompt: String,
        defaultText: String?,
        completion: @escaping (String?) -> Void
    ) {
        guard let openerDelegate else {
            completion(nil)
            return
        }

        openerDelegate.browserPage(page, runJavaScriptPrompt: prompt, defaultText: defaultText, completion: completion)
    }

    func browserPage(_ page: BrowserPage, didStartDownload download: BrowserDownloadTask) {
        MainActor.assumeIsolated {
            tab?.downloadManager?.handleDownload(download)
        }

        // A popup that only existed to start a download has nothing left to show.
        if page.isDownloadNavigation, page.lastCommittedURL == nil {
            close()
        }
    }

    func browserPage(_ page: BrowserPage, presentPopup popup: BrowserPage, features: BrowserWindowFeatures) -> Bool {
        // Nested popups belong to the opener tab too, so they close with it.
        openerDelegate?.browserPage(page, presentPopup: popup, features: features) ?? false
    }

    func browserPageDidRequestClose(_ page: BrowserPage) {
        close()
    }
}

private struct BrowserPopupAddressBar: View {
    @ObservedObject var state: BrowserPopupState
    let onOpenInTab: () -> Void

    var body: some View {
        let address = BrowserPopupAddress(url: state.url)

        HStack(spacing: 6) {
            Image(systemName: address.isSecure ? "lock.fill" : "exclamationmark.triangle.fill")
                .foregroundColor(address.isSecure ? .secondary : .orange)
                .help(address.isSecure ? "Secure connection" : "This connection is not secure")
            Text(address.text)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: 8)
            if state.isLoading {
                ProgressView()
                    .controlSize(.small)
            }
            Button("Open in Tab", action: onOpenInTab)
                .buttonStyle(.borderless)
                .font(.system(size: 12))
                .disabled(state.url == nil)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.bar)
    }
}
