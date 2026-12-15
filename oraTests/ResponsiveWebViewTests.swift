import AppKit
@testable import Ora
import SwiftUI
import Testing
import WebKit

@MainActor
struct ResponsiveWebViewTests {
    private static let html = "<html><head><meta name=viewport content='width=device-width'></head><body></body></html>"

    @Test func iPhonePresetGivesThePageTheDeviceViewportAndUserAgentAndLeavingRestoresThem() async throws {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makePage()
        let webView = page.engineWebView
        let desktopAgent = webView.customUserAgent
        let window = makeWindow(tabID: tabID, page: page)
        defer { window.close() }
        try await load(webView)

        store.set(.preset(.iPhone), tabID: tabID, page: page)
        #expect(await store.waitUntilApplied(tabID: tabID, page: page))
        try await reload(webView)
        let fit = try #require(store.fit(for: tabID))
        #expect(fit.zoom < 1)
        #expect(webView.frame.size == fit.frameSize)
        #expect(try await evaluate("innerWidth", in: webView) as? Int == 390)
        #expect(try await evaluate("innerHeight", in: webView) as? Int == 844)
        #expect(try await evaluate("navigator.userAgent", in: webView) as? String == DevicePreset.iPhoneUserAgent)
        #expect(abs(ViewportMapping.pageScale(pageZoom: webView.pageZoom, magnification: webView.magnification) - fit.zoom) < 0.0001)

        store.set(nil, tabID: tabID, page: page)
        #expect(await store.waitUntilApplied(tabID: tabID, page: page))
        try await reload(webView)
        #expect(webView.pageZoom == 1)
        #expect(webView.customUserAgent == desktopAgent)
        #expect(try await evaluate("innerWidth", in: webView) as? Int == 640)
        #expect(try await evaluate("navigator.userAgent", in: webView) as? String == desktopAgent)
        #expect(store.mode(for: tabID) == nil)
    }

    @Test func landscapeResponsiveSizeKeepsTheDesktopUserAgent() async throws {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makePage()
        let webView = page.engineWebView
        let desktopAgent = webView.customUserAgent
        let window = makeWindow(tabID: tabID, page: page)
        defer { window.close() }
        try await load(webView)

        let mode = ResponsiveMode.preset(.responsive).withViewportSize(DeviceSize(width: 1280, height: 720))
        store.set(mode, tabID: tabID, page: page)
        #expect(await store.waitUntilApplied(tabID: tabID, page: page))
        try await reload(webView)
        #expect(try await evaluate("[innerWidth, innerHeight].join('x')", in: webView) as? String == "1280x720")
        #expect(webView.customUserAgent == desktopAgent)
        store.set(nil, tabID: tabID, page: page)
    }

    // Creates a private page with Ora's default configuration and no privacy rules that change the page.
    private func makePage() -> BrowserPage {
        let profile = BrowserEngine.shared.makeProfile(identifier: UUID(), isPrivate: true)
        let privacy = SpacePrivacySettings(blockFingerprinting: false, adBlocking: false)
        let configuration = BrowserPageConfiguration.oraDefault(userScripts: [], privacySettings: privacy)
        return BrowserEngine.shared.makePage(profile: profile, configuration: configuration, delegate: nil)
    }

    // Shows the page in the responsive frame inside an offscreen window of 640x480 points.
    private func makeWindow(tabID: UUID, page: BrowserPage) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ResponsivePageFrame(tabID: tabID, page: page) {
            PageViewHost(page: page)
        })
        window.layoutIfNeeded()
        return window
    }

    // Loads the test page and waits for it.
    private func load(_ webView: WKWebView) async throws {
        webView.loadHTMLString(Self.html, baseURL: URL(string: "https://responsive.test/"))
        try await waitForLoad(webView)
    }

    // Reloads the page and waits for it.
    private func reload(_ webView: WKWebView) async throws {
        webView.reload()
        try await waitForLoad(webView)
    }

    // Waits up to 5 s until the web view stops loading.
    private func waitForLoad(_ webView: WKWebView) async throws {
        try await Task.sleep(nanoseconds: 20_000_000)
        for _ in 0 ..< 250 where webView.isLoading {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try await Task.sleep(nanoseconds: 50_000_000)
    }

    // Runs a script in the page.
    private func evaluate(_ script: String, in webView: WKWebView) async throws -> Any? {
        try await webView.evaluateJavaScript(script)
    }
}

private struct PageViewHost: NSViewRepresentable {
    let page: BrowserPage

    // Returns the page's web view.
    func makeNSView(context: Context) -> NSView {
        page.contentView
    }

    // Leaves the web view as it is.
    func updateNSView(_ nsView: NSView, context: Context) {}
}
