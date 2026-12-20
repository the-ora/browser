import Foundation

/// Builds Ora's user agent so it matches the Safari that ships with this Mac.
///
/// Ora runs on the system's WebKit, the same engine as the installed Safari. Sign-in pages such as
/// Google's compare the Safari version in the user agent with what the engine can actually do, and
/// reject a browser whose user agent names an older Safari than the engine it runs on.
enum BrowserUserAgent {
    /// Used when the Safari version can't be read.
    static let fallbackSafariVersion = "26.0.1"

    static let safari: String = make(safariVersion: installedSafariVersion() ?? fallbackSafariVersion)

    static func make(safariVersion: String) -> String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 "
            + "(KHTML, like Gecko) Version/\(safariVersion) Safari/605.1.15"
    }

    /// Returns the installed Safari's version, such as "27.2".
    static func installedSafariVersion(
        infoPlist: URL = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")
    ) -> String? {
        guard let info = NSDictionary(contentsOf: infoPlist),
              let version = info["CFBundleShortVersionString"] as? String
        else { return nil }
        return isValidVersion(version) ? version : nil
    }

    /// Tells whether a version is dotted numbers, such as "27.2" or "26.0.1".
    static func isValidVersion(_ version: String) -> Bool {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        return (1 ... 3).contains(parts.count) && parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber }
        }
    }
}
