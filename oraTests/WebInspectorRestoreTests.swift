import AppKit
@testable import Ora
import Testing
import WebKit

/// A restored page reopens its Web Inspector and leaves room for it
/// (the-ora/browser#176).
@MainActor
struct WebInspectorRestoreTests {
    /// Restoring the inspector relies on WebKit's `_inspector`; if a WebKit
    /// update removes it, this fails instead of the feature silently stopping.
    @Test func webKitStillProvidesTheInspector() {
        let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        #expect(webView.responds(to: NSSelectorFromString("_inspector")))
        let inspector = webView.perform(NSSelectorFromString("_inspector"))?.takeUnretainedValue() as? NSObject
        #expect(inspector?.responds(to: NSSelectorFromString("isVisible")) == true)
        #expect(inspector?.responds(to: NSSelectorFromString("show")) == true)
        #expect(inspector?.responds(to: NSSelectorFromString("close")) == true)
    }

    @Test func pageFillsTheHostWhenAlone() {
        let host = BrowserPageHostView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let page = NSView(frame: .zero)
        host.host(contentView: page)
        page.frame = NSRect(x: 0, y: 0, width: 10, height: 10)

        host.layout()

        #expect(page.frame == host.bounds)
    }

    @Test func pageLeavesRoomForAnAttachedInspector() {
        let host = BrowserPageHostView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let page = NSView(frame: .zero)
        host.host(contentView: page)
        let inspectorView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        host.addSubview(inspectorView)
        let pageFrame = NSRect(x: 0, y: 100, width: 400, height: 200)
        page.frame = pageFrame

        host.layout()

        #expect(page.frame == pageFrame)
    }

    @Test func hostReportsJoiningAWindow() {
        let host = BrowserPageHostView(frame: .zero)
        var joined = 0
        host.didMoveToWindowHandler = { joined += 1 }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [],
            backing: .buffered,
            defer: true
        )

        window.contentView?.addSubview(host)

        #expect(joined == 1)
    }
}
