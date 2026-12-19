import AppKit
import SwiftUI

final class BrowserPageHostView: NSView {
    private(set) weak var hostedContentView: NSView?

    /// False while the page is stacked, hidden, under the active tab's page.
    var isFrontPage = true

    /// Called when Escape reaches the host without being handled by the page.
    var cancelOperationHandler: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        autoresizesSubviews = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func host(contentView newContentView: NSView?) {
        let previousContentView = hostedContentView
        let isSameContentView = previousContentView === newContentView

        if isSameContentView, newContentView?.superview === self {
            return
        }

        let shouldRestoreFirstResponder = shouldTransferFirstResponder(from: previousContentView)

        if isSameContentView {
            hostedContentView = nil
        } else {
            detachHostedContentView()
        }

        guard let newContentView else {
            refreshHostingLayout()
            return
        }

        configure(contentView: newContentView)

        if let previousHost = newContentView.superview as? BrowserPageHostView,
           previousHost !== self
        {
            previousHost.releaseHostedContentView(newContentView)
        }

        if newContentView.superview !== self {
            if newContentView.superview != nil {
                newContentView.removeFromSuperview()
            }
            addSubview(newContentView)
        }

        newContentView.frame = bounds
        hostedContentView = newContentView

        needsLayout = true
        layoutSubtreeIfNeeded()
        newContentView.needsLayout = true
        newContentView.layoutSubtreeIfNeeded()
        newContentView.needsDisplay = true
        displayIfNeeded()

        if shouldRestoreFirstResponder {
            window?.makeFirstResponder(newContentView)
        }
    }

    override func layout() {
        super.layout()
        hostedContentView?.frame = bounds
    }

    /// A page stacked under the active one must not be hit by clicks, scrolls
    /// or cursor checks, whatever order SwiftUI gives the stacked views.
    override func hitTest(_ point: NSPoint) -> NSView? {
        isFrontPage ? super.hitTest(point) : nil
    }

    /// Escape that the page does not handle travels up the responder chain as
    /// `cancelOperation(_:)`. Left alone it reaches the window, which exits full
    /// screen (the-ora/browser#179), so it stops here. Pages still receive the
    /// key first (closing their own dialogs, leaving video full screen...).
    override func cancelOperation(_ sender: Any?) {
        cancelOperationHandler?()
    }

    /// When a stacked page comes to the front, it takes keyboard focus if
    /// another page had it (not if the URL bar or a panel has it).
    func takeKeyboardFocusFromOtherPages() {
        guard let window,
              let contentView = hostedContentView,
              let firstResponder = window.firstResponder as? NSView,
              !firstResponder.isDescendant(of: self),
              Self.enclosingHost(of: firstResponder) != nil
        else {
            return
        }
        window.makeFirstResponder(contentView)
    }

    /// A page sent to the back must not keep receiving keystrokes: if it still
    /// has keyboard focus, focus moves to the page now in front, or to the
    /// window if there is none.
    func resignKeyboardFocusLater() {
        DispatchQueue.main.async { [weak self] in
            guard let self,
                  !self.isFrontPage,
                  let window = self.window,
                  let firstResponder = window.firstResponder as? NSView,
                  firstResponder.isDescendant(of: self)
            else {
                return
            }
            let frontPage = window.contentView.flatMap { Self.frontPage(in: $0, excluding: self) }
            window.makeFirstResponder(frontPage?.hostedContentView)
        }
    }

    private static func frontPage(in view: NSView, excluding excluded: BrowserPageHostView) -> BrowserPageHostView? {
        if let host = view as? BrowserPageHostView, host !== excluded, host.isFrontPage {
            return host
        }
        for subview in view.subviews {
            if let host = frontPage(in: subview, excluding: excluded) {
                return host
            }
        }
        return nil
    }

    private static func enclosingHost(of view: NSView) -> BrowserPageHostView? {
        var current: NSView? = view
        while let candidate = current {
            if let host = candidate as? BrowserPageHostView {
                return host
            }
            current = candidate.superview
        }
        return nil
    }

    private func configure(contentView: NSView) {
        contentView.wantsLayer = true
        contentView.autoresizingMask = [.width, .height]
        contentView.layer?.isOpaque = true
        contentView.layer?.drawsAsynchronously = true
    }

    private func detachHostedContentView() {
        guard let hostedContentView else {
            return
        }

        if hostedContentView.superview === self {
            hostedContentView.removeFromSuperview()
        }

        self.hostedContentView = nil
    }

    private func releaseHostedContentView(_ contentView: NSView) {
        guard hostedContentView === contentView else {
            return
        }

        detachHostedContentView()
        refreshHostingLayout()
    }

    private func refreshHostingLayout() {
        needsLayout = true
        layoutSubtreeIfNeeded()
        displayIfNeeded()
    }

    private func shouldTransferFirstResponder(from previousContentView: NSView?) -> Bool {
        guard let previousContentView,
              let firstResponder = window?.firstResponder as? NSView
        else {
            return false
        }

        return firstResponder === previousContentView || firstResponder.isDescendant(of: previousContentView)
    }
}

struct BrowserPageView: NSViewRepresentable {
    let page: BrowserPage
    /// False for the recently used tabs kept attached under the active one.
    var isActive: Bool = true
    /// False for the unfocused pane of a split view: visible, but it does not
    /// take keyboard focus from the other page (the-ora/browser#167).
    var isFocused: Bool = true
    /// Called when a click lands on this page while it is visible.
    var onMouseDown: (() -> Void)?
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject var historyManager: HistoryManager
    @EnvironmentObject var privacyMode: PrivacyMode

    func makeCoordinator() -> Coordinator {
        Coordinator(
            tabManager: tabManager,
            historyManager: historyManager,
            privacyMode: privacyMode
        )
    }

    func makeNSView(context: Context) -> BrowserPageHostView {
        let hostView = BrowserPageHostView(frame: .zero)
        let contentView = page.contentView
        context.coordinator.update(
            page: page,
            contentView: contentView,
            isActive: isActive,
            isFocused: isFocused,
            onMouseDown: onMouseDown
        )
        hostView.isFrontPage = isActive
        page.receivesPointerEvents = isActive
        hostView.host(contentView: contentView)
        hostView.cancelOperationHandler = Self.cancelOperationHandler(for: page)
        return hostView
    }

    func updateNSView(_ nsView: BrowserPageHostView, context: Context) {
        let contentView = page.contentView
        let wasFocusedFront = context.coordinator.isActive && context.coordinator.isFocused
        context.coordinator.update(
            page: page,
            contentView: contentView,
            isActive: isActive,
            isFocused: isFocused,
            onMouseDown: onMouseDown
        )
        nsView.isFrontPage = isActive
        page.receivesPointerEvents = isActive
        nsView.host(contentView: contentView)
        nsView.cancelOperationHandler = Self.cancelOperationHandler(for: page)

        if isActive, isFocused, !wasFocusedFront {
            nsView.takeKeyboardFocusFromOtherPages()
        } else if !isActive {
            nsView.resignKeyboardFocusLater()
        }
    }

    /// Like Safari, Escape stops a page that is still loading, and leaves a
    /// loaded page alone.
    static func cancelOperationHandler(for page: some LoadingStoppable) -> () -> Void {
        { [weak page] in
            guard let page, page.isLoading else { return }
            page.stopLoading()
        }
    }

    final class Coordinator: NSObject {
        weak var tabManager: TabManager?
        weak var historyManager: HistoryManager?
        weak var privacyMode: PrivacyMode?
        private weak var page: BrowserPage?
        private(set) var isActive = true
        private(set) var isFocused = true
        private var onMouseDown: (() -> Void)?
        private var mouseEventMonitor: Any?
        private weak var contentView: NSView?

        init(
            tabManager: TabManager?,
            historyManager: HistoryManager?,
            privacyMode: PrivacyMode
        ) {
            self.tabManager = tabManager
            self.historyManager = historyManager
            self.privacyMode = privacyMode
            super.init()
            startMouseEventMonitoring()
        }

        deinit {
            if let monitor = mouseEventMonitor {
                NSEvent.removeMonitor(monitor)
            }
        }

        func update(
            page: BrowserPage,
            contentView: NSView,
            isActive: Bool,
            isFocused: Bool,
            onMouseDown: (() -> Void)?
        ) {
            self.page = page
            self.contentView = contentView
            self.isActive = isActive
            self.isFocused = isFocused
            self.onMouseDown = onMouseDown
        }

        private func startMouseEventMonitoring() {
            mouseEventMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] event in
                // Every stacked page has a monitor and the same frame: only
                // the visible one may handle the click.
                guard let self,
                      self.isActive,
                      let page = self.page,
                      let contentView = self.contentView,
                      self.isEventInContentView(event, contentView: contentView)
                else {
                    return event
                }

                // Observed only (the page still gets the click), e.g. to focus
                // the clicked pane of a split view.
                if let onMouseDown = self.onMouseDown {
                    DispatchQueue.main.async(execute: onMouseDown)
                }
                guard event.type == .otherMouseDown else {
                    return event
                }

                switch event.buttonNumber {
                case 2:
                    self.handleMiddleClick(at: event.locationInWindow, contentView: contentView, page: page)
                    return nil
                case 3:
                    if page.canGoBack {
                        DispatchQueue.main.async {
                            page.goBack()
                        }
                    }
                    return nil
                case 4:
                    if page.canGoForward {
                        DispatchQueue.main.async {
                            page.goForward()
                        }
                    }
                    return nil
                default:
                    return event
                }
            }
        }

        private func handleMiddleClick(at location: NSPoint, contentView: NSView, page: BrowserPage) {
            let locationInContentView = contentView.convert(location, from: nil)
            guard locationInContentView.x.isFinite,
                  locationInContentView.y.isFinite,
                  locationInContentView.x >= 0,
                  locationInContentView.y >= 0
            else {
                return
            }

            let script = """
            (function() {
                var element = document.elementFromPoint(\(locationInContentView.x), \(locationInContentView.y));
                while (element && element.tagName !== 'A') {
                    element = element.parentElement;
                }
                return element ? element.href : null;
            })();
            """

            page.evaluateJavaScript(script) { [weak self, weak page] result, error in
                guard error == nil,
                      page != nil,
                      let urlString = result as? String,
                      let url = URL(string: urlString),
                      let tabManager = self?.tabManager,
                      let historyManager = self?.historyManager,
                      ["http", "https"].contains(url.scheme?.lowercased() ?? "")
                else {
                    return
                }

                DispatchQueue.main.async {
                    _ = tabManager.openTab(
                        url: url,
                        historyManager: historyManager,
                        focusAfterOpening: false,
                        isPrivate: self?.privacyMode?.isPrivate ?? false
                    )
                }
            }
        }

        private func isEventInContentView(_ event: NSEvent, contentView: NSView) -> Bool {
            // Another window's page can have the same frame.
            guard event.window === contentView.window else {
                return false
            }
            let locationInWindow = event.locationInWindow
            let locationInContentView = contentView.convert(locationInWindow, from: nil)
            return contentView.bounds.contains(locationInContentView)
        }
    }
}

/// A page that Escape can stop while it loads (see
/// `BrowserPageView.cancelOperationHandler(for:)`).
protocol LoadingStoppable: AnyObject {
    var isLoading: Bool { get }
    func stopLoading()
}

extension BrowserPage: LoadingStoppable {}
