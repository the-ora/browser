import AppKit
@testable import Ora
import Testing

/// Links opened while Ora launches wait for its first window
/// (the-ora/browser#178).
@MainActor
struct IncomingURLInboxTests {
    private let link = URL(string: "https://example.com")!
    private let otherLink = URL(string: "https://example.org")!

    @Test func linkWaitsUntilAWindowIsReady() {
        let inbox = IncomingURLInbox()
        inbox.add([link])
        #expect(inbox.pendingURLs == [link])

        var opened: [URL] = []
        inbox.register(id: UUID(), window: { nil }, open: { opened.append($0) })

        #expect(opened == [link])
        #expect(inbox.pendingURLs.isEmpty)
    }

    @Test func linkOpensRightAwayWhenAWindowIsReady() {
        let inbox = IncomingURLInbox()
        var opened: [URL] = []
        inbox.register(id: UUID(), window: { nil }, open: { opened.append($0) })

        inbox.add([link, otherLink])

        #expect(opened == [link, otherLink])
    }

    @Test func linkPrefersAVisibleWindow() {
        let inbox = IncomingURLInbox()
        let visibleWindow = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        visibleWindow.orderFront(nil)
        defer { visibleWindow.orderOut(nil) }
        var openedInVisible: [URL] = []
        var openedInHidden: [URL] = []
        inbox.register(id: UUID(), window: { visibleWindow }, open: { openedInVisible.append($0) })
        inbox.register(id: UUID(), window: { nil }, open: { openedInHidden.append($0) })

        inbox.add([link])

        #expect(openedInVisible == [link])
        #expect(openedInHidden.isEmpty)
    }

    @Test func closedWindowNoLongerReceivesLinks() {
        let inbox = IncomingURLInbox()
        let id = UUID()
        var opened: [URL] = []
        inbox.register(id: id, window: { nil }, open: { opened.append($0) })
        inbox.unregister(id: id)

        inbox.add([link])

        #expect(opened.isEmpty)
        #expect(!inbox.hasReceiver)
        #expect(inbox.pendingURLs == [link])
    }
}
