import AppKit
import SwiftUI

/// Sends links opened in other apps to the browser window used last. Private
/// windows never receive them, and with no browser window open a new one does.
@MainActor
final class IncomingLinkRouter {
    static let shared = IncomingLinkRouter()

    private struct Target {
        weak var window: NSWindow?
        let openLink: (URL) -> Void
    }

    /// Opens a regular browser window, which then registers itself. Set by
    /// `OraCommands`, which exists even while no window does.
    var openBrowserWindow: () -> Void = {}

    /// Browser windows, most recently used first.
    private var targets: [Target] = []
    private var waitingLinks: [URL] = []
    private var isReady = false
    private var isOpeningWindow = false

    /// Call when a regular browser window appears, and again each time it becomes key.
    func register(_ window: NSWindow, openLink: @escaping (URL) -> Void) {
        targets.removeAll { $0.window == nil || $0.window === window }
        targets.insert(Target(window: window, openLink: openLink), at: 0)
        isOpeningWindow = false
        let links = waitingLinks
        waitingLinks = []
        links.forEach(openLink)
    }

    func unregister(_ window: NSWindow) {
        targets.removeAll { $0.window == nil || $0.window === window }
    }

    func open(_ links: [URL]) {
        guard let target = targets.first(where: { $0.window != nil }), let window = target.window else {
            waitingLinks += links
            openWindowForWaitingLinks()
            return
        }
        links.forEach(target.openLink)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Links can arrive before the windows restored at launch, so wait for those
    /// before opening another one. macOS may restore none when a link starts the app.
    func applicationDidLaunch(windowGracePeriod: TimeInterval = 1) {
        DispatchQueue.main.asyncAfter(deadline: .now() + windowGracePeriod) {
            self.isReady = true
            self.openWindowForWaitingLinks()
        }
    }

    private func openWindowForWaitingLinks() {
        guard isReady, !isOpeningWindow, !waitingLinks.isEmpty else { return }
        isOpeningWindow = true
        openBrowserWindow()
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension View {
    /// Lets links from other apps open in this window.
    func receivesIncomingLinks(in window: NSWindow?, isEnabled: Bool, openLink: @escaping (URL) -> Void) -> some View {
        modifier(IncomingLinkReceiver(window: window, isEnabled: isEnabled, openLink: openLink))
    }
}

private struct IncomingLinkReceiver: ViewModifier {
    let window: NSWindow?
    let isEnabled: Bool
    let openLink: (URL) -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: window, initial: true) { register() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
                guard note.object as? NSWindow === window else { return }
                register()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
                guard let window, note.object as? NSWindow === window else { return }
                IncomingLinkRouter.shared.unregister(window)
            }
    }

    private func register() {
        guard isEnabled, let window else { return }
        IncomingLinkRouter.shared.register(window, openLink: openLink)
    }
}
