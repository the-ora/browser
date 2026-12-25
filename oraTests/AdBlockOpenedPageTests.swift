import Foundation
@testable import Ora
import Testing
import WebKit

/// The ad blocker filters what a page loads, never the page the user opens
/// (such as ads.telegram.org).
@MainActor
struct AdBlockOpenedPageTests {
    @Test func openedPageLoadsWhileItsAdsStayBlockedAndHidden() async throws {
        let server = try await LocalPageServer { Self.respond(to: $0) }
        defer { server.stop() }
        let webView = try await makeWebView(filters: ["/ads/", "##.banner"])

        webView.load(URLRequest(url: server.url(path: "/ads/page")))
        try await waitUntil { webView.title == "done" }

        #expect(webView.title == "done")
        let state = try await webView.evaluateJavaScript(
            """
            [window.adLoaded, window.contentLoaded,
            getComputedStyle(document.querySelector('.banner')).display].join()
            """
        ) as? String
        #expect(state == "false,true,none")
    }

    @Test func framesInsideAPageAreStillBlocked() async throws {
        let server = try await LocalPageServer { Self.respond(to: $0) }
        defer { server.stop() }
        let webView = try await makeWebView(filters: ["/ads/"])

        webView.load(URLRequest(url: server.url(path: "/article")))
        try await waitUntil { webView.title == "done" }
        try await Task.sleep(nanoseconds: 300_000_000)

        #expect(webView.title == "done")
        #expect(!server.requestedPaths.contains("/ads/frame"))
        #expect(server.requestedPaths.contains("/frame"))
    }

    @Test func exceptionsStillAllowRequests() async throws {
        let server = try await LocalPageServer { Self.respond(to: $0) }
        defer { server.stop() }
        let webView = try await makeWebView(filters: ["/ads/", "@@/ads/script.js"])

        webView.load(URLRequest(url: server.url(path: "/article")))
        try await waitUntil { webView.title == "done" }

        #expect(try await webView.evaluateJavaScript("window.adLoaded") as? Bool == true)
    }

    @Test func listsCompiledByAnOlderOraAreOutdated() {
        #expect(ContentBlockerArtifactStore.isOutdated(revision: "4c7c4ba7271c934e"))
        #expect(!ContentBlockerArtifactStore.isOutdated(
            revision: ContentBlockerArtifactStore.shared.revisionHash(for: "/ads/")
        ))
    }

    private func makeWebView(filters: [String]) async throws -> WKWebView {
        let record = FilterListRecord(
            id: "test", name: "Test", summary: "", sourceKind: .custom, sourceURL: "https://example.com",
            isRecommended: false, enabledByDefault: false, status: .idle
        )
        let artifacts = try ContentBlockerCompileService().compile(
            record: record,
            rawText: filters.joined(separator: "\n")
        )
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: storeURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: storeURL) }
        let store = try #require(WKContentRuleListStore(url: storeURL))
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        for (index, shard) in artifacts.jsonShards.enumerated() {
            let list = try await store.compileContentRuleList(
                forIdentifier: "test-\(index)",
                encodedContentRuleList: shard
            )
            try configuration.userContentController.add(#require(list))
        }
        return WKWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0 ..< 250 where !condition() {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private nonisolated static func respond(to path: String) -> LocalPageServer.Response {
        switch path {
        case "/ads/script.js": .init(body: "window.adLoaded = true", contentType: "text/javascript")
        case "/content.js": .init(body: "window.contentLoaded = true", contentType: "text/javascript")
        default: .init(body: page)
        }
    }

    private nonisolated static let page = """
    <script>window.adLoaded = false; window.contentLoaded = false;</script>
    <script src="/ads/script.js"></script><script src="/content.js"></script>
    <div class="banner">ad</div>
    <script>
    if (window === top) {
        for (const path of ['/ads/frame', '/frame']) {
            document.body.appendChild(document.createElement('iframe')).src = path;
        }
        document.title = 'done';
    }
    </script>
    """
}
