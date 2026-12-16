import AppKit
@testable import Ora
import Testing
import WebKit

/// Pages stacked under the active tab must not react to the pointer
/// (the-ora/browser#173, the-ora/browser#245).
@MainActor
struct BrowserWebViewTests {
    private func makeWebView() -> BrowserWebView {
        BrowserWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 200), configuration: WKWebViewConfiguration())
    }

    @Test func frontPageCanBeHit() {
        let webView = makeWebView()
        #expect(webView.hitTest(NSPoint(x: 100, y: 100)) != nil)
    }

    @Test func pageInTheBackCannotBeHit() {
        let webView = makeWebView()
        webView.receivesPointerEvents = false
        #expect(webView.hitTest(NSPoint(x: 100, y: 100)) == nil)
    }

    @Test func pageInTheBackDoesNotRegisterTooltips() {
        let webView = makeWebView()
        webView.receivesPointerEvents = false
        let tag = webView.addToolTip(webView.bounds, owner: webView, userData: nil)
        #expect(tag == 0)
    }

    @Test func hostOfAPageInTheBackCannotBeHit() {
        let host = BrowserPageHostView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
        host.host(contentView: makeWebView())
        #expect(host.hitTest(NSPoint(x: 100, y: 100)) != nil)
        host.isFrontPage = false
        #expect(host.hitTest(NSPoint(x: 100, y: 100)) == nil)
    }
}
