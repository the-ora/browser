import AppKit
@testable import Ora
import SwiftUI
import Testing

@MainActor
struct ResponsiveWebViewTests {
    private static let html = "<html><head><meta name=viewport content='width=device-width'></head><body></body></html>"

    @Test func iPhonePresetGivesThePageTheDeviceViewportAndUserAgentAndLeavingRestoresThem() async throws {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makePage()
        let desktopAgent = page.customUserAgent
        let window = makeWindow(tabID: tabID, page: page)
        defer { window.close() }
        try await load(page)

        store.set(.preset(.iPhone), tabID: tabID, page: page)
        #expect(await store.waitUntilApplied(tabID: tabID, page: page))
        try await reload(page)
        let fit = try #require(store.fit(for: tabID))
        #expect(fit.zoom < 1)
        #expect(page.frameSize == fit.frameSize)
        #expect(try await evaluate("innerWidth", in: page) as? Int == 390)
        #expect(try await evaluate("innerHeight", in: page) as? Int == 844)
        #expect(try await evaluate("navigator.userAgent", in: page) as? String == DevicePreset.iPhoneUserAgent)
        #expect(abs(ViewportMapping.pageScale(pageZoom: page.pageZoom, magnification: 1) - fit.zoom) < 0.0001)

        store.set(nil, tabID: tabID, page: page)
        #expect(await store.waitUntilApplied(tabID: tabID, page: page))
        try await reload(page)
        #expect(page.pageZoom == 1)
        #expect(page.customUserAgent == desktopAgent)
        #expect(try await evaluate("innerWidth", in: page) as? Int == 640)
        #expect(try await evaluate("navigator.userAgent", in: page) as? String == desktopAgent)
        #expect(store.mode(for: tabID) == nil)
    }

    @Test func landscapeResponsiveSizeKeepsTheDesktopUserAgent() async throws {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makePage()
        let desktopAgent = page.customUserAgent
        let window = makeWindow(tabID: tabID, page: page)
        defer { window.close() }
        try await load(page)

        let mode = ResponsiveMode.preset(.responsive).withViewportSize(DeviceSize(width: 1280, height: 720))
        store.set(mode, tabID: tabID, page: page)
        #expect(await store.waitUntilApplied(tabID: tabID, page: page))
        try await reload(page)
        #expect(try await evaluate("[innerWidth, innerHeight].join('x')", in: page) as? String == "1280x720")
        #expect(page.customUserAgent == desktopAgent)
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
    private func load(_ page: BrowserPage) async throws {
        let encoded = Self.html.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        page.load(URLRequest(url: URL(string: "data:text/html;charset=utf-8,\(encoded)")!))
        try await waitForLoad(page)
    }

    // Reloads the page and waits for it.
    private func reload(_ page: BrowserPage) async throws {
        page.reload()
        try await waitForLoad(page)
    }

    // Waits up to 5 s until the page stops loading.
    private func waitForLoad(_ page: BrowserPage) async throws {
        try await Task.sleep(nanoseconds: 20_000_000)
        for _ in 0 ..< 250 where page.isLoading {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try await Task.sleep(nanoseconds: 50_000_000)
    }

    // Runs a script in the page.
    private func evaluate(_ script: String, in page: BrowserPage) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            page.evaluateJavaScript(script) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result)
                }
            }
        }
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
