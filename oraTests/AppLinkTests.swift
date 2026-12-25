import AppKit
@testable import Ora
import Testing

/// Links such as `tg://` go to the app that owns them, and the page stays as it is.
@MainActor
struct AppLinkTests {
    @Test(arguments: [
        ("tg://resolve?domain=oauth", true), ("mailto:someone@example.com", true), ("ZOOMMTG://zoom.us/join", true),
        ("https://example.com", false), ("about:blank", false), ("data:text/html,hi", false),
        ("blob:https://example.com/1", false), ("file:///tmp/a.html", false), ("webkit-extension://id/page", false)
    ])
    func onlyLinksWebKitCannotLoadAreAppLinks(link: String, expected: Bool) throws {
        #expect(try AppLinkOpener.isAppLink(#require(URL(string: link))) == expected)
    }

    /// Every way a page can reach a link: a click, a script, a hidden frame, a new window and a server redirect.
    @Test(arguments: [
        "document.querySelector('a').click()",
        "location.href = 'tg://resolve?domain=oauth'",
        "document.body.appendChild(document.createElement('iframe')).src = 'tg://resolve?domain=oauth'",
        "document.querySelector('a').target = '_blank'; document.querySelector('a').click()",
        "location.href = '/redirect'"
    ])
    func pageHandsTheLinkOverAndStays(script: String) async throws {
        let server = try await LocalPageServer { path in
            path == "/redirect"
                ? .init(redirect: "tg://resolve?domain=oauth")
                : .init(body: "<title>start</title><a href='tg://resolve?domain=oauth'>open</a>")
        }
        defer { server.stop() }
        let recorder = PageRecorder()
        let page = makePage(delegate: recorder)
        defer { page.teardown() }
        page.load(URLRequest(url: server.url(path: "/")))
        try await waitUntil { page.title == "start" && !page.isLoading }

        page.evaluateJavaScript(script)
        try await waitUntil { !recorder.links.isEmpty }
        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(recorder.links.map(\.url.absoluteString) == ["tg://resolve?domain=oauth"])
        #expect(recorder.links.first?.sourceHost == "127.0.0.1")
        #expect(recorder.links.first?.isMainFrame == !script.contains("iframe"))
        #expect(recorder.failures.isEmpty)
        #expect(recorder.newTabs.isEmpty)
        #expect(page.currentURL == server.url(path: "/"))
    }

    @Test func newPageRedirectedToAnAppNamesTheSite() async throws {
        let server = try await LocalPageServer { _ in .init(redirect: "tg://resolve") }
        defer { server.stop() }
        let recorder = PageRecorder()
        let page = makePage(delegate: recorder)
        defer { page.teardown() }

        page.load(URLRequest(url: server.url(path: "/")))
        try await waitUntil { !recorder.links.isEmpty }

        #expect(recorder.links.first?.sourceHost == "127.0.0.1")
        #expect(page.lastCommittedURL == nil)
    }

    @Test func linkOpensOnlyAfterTheUserAgrees() throws {
        for accepts in [true, false] {
            let recorder = OpenerRecorder(accepts: accepts)
            let link = try makeLink("tg://resolve")
            recorder.opener.open(link, from: nil)
            #expect(recorder.opened == (accepts ? [link.url] : []))
            #expect(recorder.alerts.first?.informativeText.contains("example.com") == true)
        }
    }

    @Test func embeddedFrameIsNamedInsteadOfThePageAroundIt() async throws {
        let frame = "<a href='mailto:a@example.com'>mail</a><script>document.links[0].click()</script>"
        let outer = """
        <iframe></iframe>
        <script>document.querySelector('iframe').src = 'http://localhost:' + location.port + '/frame'</script>
        """
        let server = try await LocalPageServer { path in
            .init(body: path == "/frame" ? frame : outer)
        }
        defer { server.stop() }
        let recorder = PageRecorder()
        let page = makePage(delegate: recorder)
        defer { page.teardown() }

        page.load(URLRequest(url: server.url(path: "/")))
        try await waitUntil { !recorder.links.isEmpty }

        #expect(recorder.links.first?.sourceHost == "localhost")
        #expect(recorder.links.first?.isMainFrame == false)
    }

    @Test func mailLinksAlsoAskFirst() throws {
        let recorder = OpenerRecorder(accepts: false)
        try recorder.opener.open(makeLink("mailto:a@example.com"), from: nil)
        #expect(recorder.alerts.count == 1)
        #expect(recorder.opened.isEmpty)
    }

    @Test func linkWithoutAnAppIsExplainedUnlessAFrameTriedIt() throws {
        let recorder = OpenerRecorder(accepts: true, application: nil)
        try recorder.opener.open(makeLink("nothing://a", isMainFrame: false), from: nil)
        #expect(recorder.alerts.isEmpty)
        try recorder.opener.open(makeLink("nothing://a"), from: nil)
        #expect(recorder.alerts.first?.messageText == "No app can open this link")
        #expect(recorder.opened.isEmpty)
    }

    @Test func onlyOneQuestionShowsAtATime() throws {
        let recorder = OpenerRecorder(accepts: nil)
        for _ in 0 ..< 3 {
            try recorder.opener.open(makeLink("tg://resolve"), from: nil)
        }
        #expect(recorder.alerts.count == 1)
    }

    private func makeLink(_ link: String, isMainFrame: Bool = true) throws -> BrowserAppLink {
        try BrowserAppLink(
            url: #require(URL(string: link)),
            sourceHost: "example.com",
            isMainFrame: isMainFrame
        )
    }

    private func makePage(delegate: BrowserPageDelegate) -> BrowserPage {
        let identifier = UUID()
        return BrowserPage(
            profile: BrowserEngineProfile(identifier: identifier, isPrivate: true),
            configuration: .oraDefault(
                userScripts: [],
                privacySettings: SettingsStore.shared.privacySettings(for: identifier)
            ),
            delegate: delegate
        )
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0 ..< 250 where !condition() {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

private final class PageRecorder: BrowserPageDelegate {
    var links: [BrowserAppLink] = []
    var newTabs: [URL] = []
    var failures: [Error] = []

    func browserPage(_ page: BrowserPage, didRequestOpenAppLink link: BrowserAppLink) {
        links.append(link)
    }

    func browserPage(_ page: BrowserPage, didRequestOpenInNewTab url: URL) {
        newTabs.append(url)
    }

    func browserPage(_ page: BrowserPage, didFailNavigationWith error: Error, failingURL: URL?) {
        failures.append(error)
    }
}

/// Answers the opener's questions; `accepts: nil` leaves them on screen.
@MainActor
private final class OpenerRecorder {
    private(set) var alerts: [NSAlert] = []
    private(set) var opened: [URL] = []
    private(set) var opener: AppLinkOpener!

    init(accepts: Bool?, application: URL? = URL(fileURLWithPath: "/System/Applications/Mail.app")) {
        opener = AppLinkOpener(
            applicationURL: { _ in application },
            openURL: { [unowned self] in opened.append($0) },
            present: { [unowned self] alert, _, completion in
                alerts.append(alert)
                accepts.map(completion)
            }
        )
    }
}
