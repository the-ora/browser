import AppKit
@testable import Ora
import Testing

/// Links opened in other apps always end up in a regular browser window.
@MainActor
struct IncomingLinkRouterTests {
    private let link = URL(string: "https://example.com/page")!

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test func linkOpensInTheBrowserWindowUsedLast() {
        let router = IncomingLinkRouter()
        let (first, second) = (makeWindow(), makeWindow())
        defer { [first, second].forEach { $0.close() } }
        var opened: [String] = []
        router.openBrowserWindow = { opened.append("new window") }
        router.register(first) { _ in opened.append("first") }
        router.register(second) { _ in opened.append("second") }

        router.open([link])
        router.register(first) { _ in opened.append("first") }
        router.open([link])
        router.unregister(first)
        router.open([link])

        #expect(opened == ["second", "first", "second"])
    }

    @Test func linksWaitForOneNewWindowWhenNoneIsOpen() async throws {
        let router = IncomingLinkRouter()
        let window = makeWindow()
        defer { window.close() }
        var windowsOpened = 0
        var opened: [URL] = []
        router.openBrowserWindow = { windowsOpened += 1 }
        router.applicationDidLaunch(windowGracePeriod: 0)
        try await Task.sleep(nanoseconds: 100_000_000)

        router.open([link])
        router.open([link])
        #expect(windowsOpened == 1)
        router.register(window) { opened.append($0) }

        #expect(opened == [link, link])
    }

    @Test func linkThatLaunchesTheAppUsesTheLaunchWindow() async throws {
        let router = IncomingLinkRouter()
        let window = makeWindow()
        defer { window.close() }
        var windowsOpened = 0
        var opened: [URL] = []
        router.openBrowserWindow = { windowsOpened += 1 }

        router.open([link])
        router.applicationDidLaunch(windowGracePeriod: 0.05)
        router.register(window) { opened.append($0) }
        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(windowsOpened == 0)
        #expect(opened == [link])
    }
}
