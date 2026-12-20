import Foundation
@testable import Ora
import Testing
import WebKit

struct BrowserUserAgentTests {
    @Test func userAgentNamesTheGivenSafariVersion() {
        #expect(BrowserUserAgent.make(safariVersion: "27.2") ==
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 "
            + "(KHTML, like Gecko) Version/27.2 Safari/605.1.15")
    }

    @Test func userAgentMatchesTheInstalledSafari() throws {
        let version = try #require(BrowserUserAgent.installedSafariVersion())
        #expect(BrowserUserAgent.safari.contains("Version/\(version) Safari/"))
    }

    @Test func onlyDottedNumbersAreAcceptedAsVersions() {
        #expect(BrowserUserAgent.isValidVersion("27.2"))
        #expect(BrowserUserAgent.isValidVersion("26.0.1"))
        #expect(!BrowserUserAgent.isValidVersion(""))
        #expect(!BrowserUserAgent.isValidVersion("27..2"))
        #expect(!BrowserUserAgent.isValidVersion("27.2 beta"))
        #expect(!BrowserUserAgent.isValidVersion("1.2.3.4"))
    }

    @Test func aMissingSafariGivesNoVersion() {
        let missing = URL(fileURLWithPath: "/nonexistent/Safari.app/Contents/Info.plist")
        #expect(BrowserUserAgent.installedSafariVersion(infoPlist: missing) == nil)
    }
}

@MainActor
struct FingerprintingSignInTests {
    private static let probe = "String(Object.getOwnPropertyDescriptor(Navigator.prototype, 'platform').get)"

    @Test func signInPagesKeepTheRealBrowserValues() async throws {
        let getter = try await platformGetter(onPageAt: "https://accounts.google.com/signin")
        #expect(getter.contains("[native code]"))
    }

    @Test func otherPagesStillGetTheProtection() async throws {
        let getter = try await platformGetter(onPageAt: "https://example.com/")
        #expect(!getter.contains("[native code]"))
    }

    /// Loads a blank page at the URL with the protection script and returns the source of the platform getter.
    private func platformGetter(onPageAt url: String) async throws -> String {
        let configuration = WKWebViewConfiguration()
        let script = WKUserScript(
            source: BrowserPrivacyService.fingerprintingProtectionScriptSource(),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        configuration.userContentController.addUserScript(script)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.loadHTMLString("<html><body></body></html>", baseURL: URL(string: url))
        for _ in 0 ..< 250 where webView.isLoading || webView.url == nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        return try await webView.evaluateJavaScript(Self.probe) as? String ?? ""
    }
}
