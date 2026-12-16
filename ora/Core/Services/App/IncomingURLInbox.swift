import AppKit

/// Links opened from other apps (Ora as the default browser) wait here until
/// a browser window can open them.
///
/// When Ora is not running, macOS hands over the link while Ora launches,
/// before its first window exists and is listening, so the link was lost or
/// opened a second, bare window (the-ora/browser#178). Each normal browser
/// window registers as a receiver once it is ready; links go to the key one,
/// or else a visible one, and wait while there is none.
@MainActor
final class IncomingURLInbox {
    static let shared = IncomingURLInbox()

    init() {}

    private struct Receiver {
        let id: UUID
        let window: () -> NSWindow?
        let open: (URL) -> Void
    }

    private(set) var pendingURLs: [URL] = []
    private var receivers: [Receiver] = []

    var hasReceiver: Bool {
        !receivers.isEmpty
    }

    func add(_ urls: [URL]) {
        pendingURLs.append(contentsOf: urls)
        deliver()
    }

    /// Registers a browser window that can open links, and gives it any that
    /// were waiting.
    func register(id: UUID, window: @escaping () -> NSWindow?, open: @escaping (URL) -> Void) {
        receivers.removeAll { $0.id == id }
        receivers.append(Receiver(id: id, window: window, open: open))
        deliver()
    }

    func unregister(id: UUID) {
        receivers.removeAll { $0.id == id }
    }

    private func deliver() {
        guard !pendingURLs.isEmpty, let receiver = preferredReceiver() else { return }
        let urls = pendingURLs
        pendingURLs.removeAll()
        urls.forEach(receiver.open)
    }

    private func preferredReceiver() -> Receiver? {
        receivers.first { $0.window()?.isKeyWindow == true }
            ?? receivers.first { $0.window()?.isVisible == true }
            ?? receivers.last
    }
}
