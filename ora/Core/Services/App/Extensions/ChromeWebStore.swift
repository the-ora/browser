import Foundation

/// Installing extensions from the Chrome Web Store: which pages count as the
/// store, how to read an extension ID, and where its `.crx` is downloaded from.
///
/// Pure logic with no WebKit dependency, so it can be unit tested.
enum ChromeWebStore {
    static let host = "chromewebstore.google.com"

    /// Name of the script message the store page sends to ask for an install.
    static let messageName = "chromeWebStore"

    /// Chrome version reported to the update server. Extensions that need a
    /// newer Chrome than this are refused by the server, so keep it recent.
    static let reportedChromeVersion = "138.0"

    /// A Chrome extension ID: 32 characters from `a` to `p`.
    static func isValidExtensionID(_ candidate: String) -> Bool {
        candidate.count == 32 && candidate.allSatisfy { ("a" ... "p").contains($0) }
    }

    /// Whether a frame belongs to the store: `https://chromewebstore.google.com`
    /// on the default port.
    static func isStoreOrigin(scheme: String?, host: String?, port: Int?) -> Bool {
        scheme == "https" && host == Self.host && (port == nil || port == 0 || port == 443)
    }

    /// The extension a store detail page is about: `/detail/<slug>/<id>` or
    /// `/detail/<id>`, ignoring any trailing path or query.
    static func extensionID(fromStorePage url: URL) -> String? {
        guard url.scheme == "https", url.host == host else { return nil }
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.first == "detail" else { return nil }
        return components.dropFirst().prefix(2).first(where: isValidExtensionID)
    }

    /// The ID in a `{ "action": "install", "id": "…" }` message from the page.
    static func installRequestID(from body: Any?) -> String? {
        guard let message = body as? [String: Any],
              message["action"] as? String == "install",
              let id = message["id"] as? String,
              isValidExtensionID(id)
        else {
            return nil
        }
        return id
    }

    /// Google's public update endpoint, which redirects to the extension's latest `.crx`.
    static func downloadURL(forExtensionID id: String) -> URL? {
        guard isValidExtensionID(id) else { return nil }
        // `x` is itself a query string, so its `=` and `&` must stay encoded;
        // URLComponents would leave them as-is.
        let query = "response=redirect&prodversion=\(reportedChromeVersion)&acceptformat=crx2,crx3"
            + "&x=id%3D\(id)%26uc"
        return URL(string: "https://clients2.google.com/service/update2/crx?\(query)")
    }
}
