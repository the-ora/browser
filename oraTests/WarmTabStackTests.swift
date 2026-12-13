import AppKit
@testable import Ora
import Testing

struct WarmTabsSelectionTests {
    private let ids = (0 ..< 6).map { _ in UUID() }

    @Test func keepsTheActiveTabAndTheMostRecentOnesUpToTheLimit() {
        let selected = WarmTabs.select(activeID: ids[0], recentIDs: [ids[1], ids[2], ids[3], ids[4]], limit: 3)
        #expect(Set(selected) == [ids[0], ids[1], ids[2]])
    }

    @Test func alwaysKeepsTheActiveTabEvenWhenItIsNotRecent() {
        let selected = WarmTabs.select(activeID: ids[5], recentIDs: [ids[1], ids[2]], limit: 2)
        #expect(Set(selected) == [ids[5], ids[1]])
    }

    @Test func countsTheActiveTabOnceWhenItIsAlsoRecent() {
        let selected = WarmTabs.select(activeID: ids[1], recentIDs: [ids[1], ids[2], ids[3]], limit: 2)
        #expect(selected.count == 2)
        #expect(Set(selected) == [ids[1], ids[2]])
    }

    @Test func aLimitBelowOneStillKeepsTheActiveTab() {
        #expect(WarmTabs.select(activeID: ids[0], recentIDs: [ids[1]], limit: 0) == [ids[0]])
    }

    /// Switching tabs must not reorder the stacked views: reordering would
    /// detach and re-attach their pages, which is what made switching slow.
    @Test func orderDoesNotDependOnWhichTabIsActive() {
        let recent = [ids[0], ids[1], ids[2]]
        let fromFirst = WarmTabs.select(activeID: ids[0], recentIDs: recent, limit: 3)
        let fromLast = WarmTabs.select(activeID: ids[2], recentIDs: recent.reversed(), limit: 3)
        #expect(fromFirst == fromLast)
    }
}

@MainActor
struct StackedPageFocusTests {
    @Test func pageComingToTheFrontTakesFocusFromAnotherPage() {
        let (window, back, front) = makeStack()
        window.makeFirstResponder(back.hostedContentView)

        back.isFrontPage = false
        front.isFrontPage = true
        front.takeKeyboardFocusFromOtherPages()

        #expect(window.firstResponder === front.hostedContentView)
    }

    @Test func pageComingToTheFrontLeavesFocusOutsidePagesAlone() {
        let (window, _, front) = makeStack()
        let urlField = FocusableView()
        window.contentView?.addSubview(urlField)
        window.makeFirstResponder(urlField)

        front.takeKeyboardFocusFromOtherPages()

        #expect(window.firstResponder === urlField)
    }

    @Test func pageSentToTheBackHandsFocusToTheFrontPage() async {
        let (window, back, front) = makeStack()
        window.makeFirstResponder(back.hostedContentView)

        back.isFrontPage = false
        front.isFrontPage = true
        back.resignKeyboardFocusLater()
        await drainMainQueue()

        #expect(window.firstResponder === front.hostedContentView)
    }

    @Test func pageSentToTheBackWithNoFrontPageGivesFocusToTheWindow() async {
        let (window, back, front) = makeStack()
        window.makeFirstResponder(back.hostedContentView)

        back.isFrontPage = false
        front.isFrontPage = false
        back.resignKeyboardFocusLater()
        await drainMainQueue()

        #expect(window.firstResponder === window)
    }

    private func makeStack() -> (NSWindow, BrowserPageHostView, BrowserPageHostView) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        window.isReleasedWhenClosed = false
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        window.contentView = container

        let back = BrowserPageHostView(frame: container.bounds)
        let front = BrowserPageHostView(frame: container.bounds)
        back.host(contentView: FocusableView())
        front.host(contentView: FocusableView())
        container.addSubview(back)
        container.addSubview(front)
        return (window, back, front)
    }

    private func drainMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}

private final class FocusableView: NSView {
    override var acceptsFirstResponder: Bool {
        true
    }
}
