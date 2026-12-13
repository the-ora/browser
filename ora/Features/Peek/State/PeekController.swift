import AppKit
import os

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "Peek")

/// A link shown in Peek: its own page, in the space and privacy mode of the
/// tab it was opened from.
@MainActor
final class PeekSession: ObservableObject, Identifiable {
    let id = UUID()
    let page: BrowserPage
    let spaceID: UUID
    let isPrivate: Bool
    /// The tab the link was opened from: its managers open new tabs and
    /// downloads started in Peek.
    weak var sourceTab: Tab?

    @Published var url: URL
    @Published var title: String?
    @Published var isLoading = true

    /// The page only keeps a weak reference to its delegate.
    fileprivate(set) var pageDelegate: PeekPageDelegate?

    init(page: BrowserPage, url: URL, spaceID: UUID, isPrivate: Bool, sourceTab: Tab?) {
        self.page = page
        self.url = url
        self.spaceID = spaceID
        self.isPrivate = isPrivate
        self.sourceTab = sourceTab
    }

    /// What the header shows: the page title once there is one, else the host.
    var displayTitle: String {
        if let title, !title.isEmpty {
            return title
        }
        return displayHost
    }

    var displayHost: String {
        guard let host = url.host else {
            return url.absoluteString
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// Peek for one window: at most one link is peeked at a time, and opening
/// another one replaces it (the-ora/browser#169).
@MainActor
final class PeekController: ObservableObject {
    typealias PageFactory = @MainActor (_ spaceID: UUID, _ isPrivate: Bool) -> BrowserPage
    typealias PageDisposer = @MainActor (BrowserPage) -> Void

    @Published private(set) var session: PeekSession?

    private let makePage: PageFactory
    private let disposePage: PageDisposer

    init(
        makePage: @escaping PageFactory = { Tab.makeBrowserPage(spaceID: $0, isPrivate: $1) },
        disposePage: @escaping PageDisposer = { $0.stopMediaAndTeardown {} }
    ) {
        self.makePage = makePage
        self.disposePage = disposePage
    }

    var isPresented: Bool {
        session != nil
    }

    var peekedPageHasKeyboardFocus: Bool {
        guard let session else {
            return false
        }
        return Self.hasKeyboardFocus(session.page.contentView)
    }

    @discardableResult
    func open(url: URL, spaceID: UUID, isPrivate: Bool, sourceTab: Tab?) -> PeekSession {
        close()

        let page = makePage(spaceID, isPrivate)
        let session = PeekSession(
            page: page,
            url: url,
            spaceID: spaceID,
            isPrivate: isPrivate,
            sourceTab: sourceTab
        )
        let delegate = PeekPageDelegate()
        delegate.session = session
        page.delegate = delegate
        session.pageDelegate = delegate

        self.session = session
        page.load(URLRequest(url: url))
        logger.debug("Peeking at \(url.host ?? "", privacy: .private)")
        return session
    }

    /// Closes Peek and tears its page down, stopping its media.
    func close() {
        guard let session = detachSession() else {
            return
        }
        returnKeyboardFocus(from: session)
        disposePage(session.page)
    }

    /// Ends Peek without tearing its page down, for the caller to keep it
    /// (in a new tab). The page no longer reports to Peek.
    func detachSession() -> PeekSession? {
        guard let session else {
            return nil
        }
        self.session = nil
        if session.page.delegate === session.pageDelegate {
            session.page.delegate = nil
        }
        session.pageDelegate = nil
        return session
    }

    /// Hands the keyboard back to the tab Peek was opened over, or it would
    /// be left with the window once the peeked page is gone.
    private func returnKeyboardFocus(from session: PeekSession) {
        let peekView = session.page.contentView
        guard Self.hasKeyboardFocus(peekView),
              let window = peekView.window,
              let tabView = session.sourceTab?.browserPage?.contentView,
              tabView.window === window
        else {
            return
        }
        window.makeFirstResponder(tabView)
    }

    private static func hasKeyboardFocus(_ view: NSView) -> Bool {
        guard let responder = view.window?.firstResponder as? NSView else {
            return false
        }
        return responder === view || responder.isDescendant(of: view)
    }
}
