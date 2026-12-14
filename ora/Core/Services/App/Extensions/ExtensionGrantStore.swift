import Foundation

/// Access an extension was given while running (optional permissions and
/// sites the user allowed when asked), kept so the user isn't asked again
/// after a relaunch. WebKit doesn't persist these grants itself.
struct ExtensionGrantStore {
    struct Grants: Codable, Equatable {
        var permissions: Set<String> = []
        /// Match-pattern strings, e.g. `https://example.com/*`.
        var matchPatterns: Set<String> = []
    }

    private static let keyPrefix = "extensions.runtimeGrants."
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// - Parameter extensionID: The extension context's unique identifier.
    func grants(for extensionID: String) -> Grants {
        guard let data = defaults.data(forKey: Self.keyPrefix + extensionID),
              let grants = try? JSONDecoder().decode(Grants.self, from: data)
        else {
            return Grants()
        }
        return grants
    }

    func add(permissions: Set<String> = [], matchPatterns: Set<String> = [], for extensionID: String) {
        var grants = grants(for: extensionID)
        grants.permissions.formUnion(permissions)
        grants.matchPatterns.formUnion(matchPatterns)
        if let data = try? JSONEncoder().encode(grants) {
            defaults.set(data, forKey: Self.keyPrefix + extensionID)
        }
    }

    func removeAll(for extensionID: String) {
        defaults.removeObject(forKey: Self.keyPrefix + extensionID)
    }

    /// The pattern that covers a URL the user allowed: its scheme and host, any path.
    static func matchPattern(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host?.lowercased(), !host.isEmpty
        else {
            return nil
        }
        return "\(scheme)://\(host)/*"
    }
}
