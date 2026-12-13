import Foundation

/// Plain-language description of what a web extension asks to do, shown
/// before it is installed and when it requests more access later.
///
/// Works on raw permission names and match-pattern hosts (no WebKit types),
/// so it can be unit tested on any macOS version.
enum ExtensionPermissionSummary {
    /// How many sites are listed by name before the rest are counted.
    static let maxListedHosts = 5

    /// Permissions worth telling the user about, most sensitive first.
    /// Anything not listed here (storage, alarms, menus…) is not shown.
    private static let describedPermissions: [(name: String, text: String)] = [
        ("nativeMessaging", "Communicate with other apps on your Mac"),
        ("history", "Read and change your browsing history"),
        ("tabs", "See the address and title of your open tabs"),
        ("webNavigation", "See which pages you visit"),
        ("cookies", "Read and change cookies on the sites it can access"),
        ("webRequest", "Block or change network requests"),
        ("declarativeNetRequest", "Block or change network requests"),
        ("declarativeNetRequestWithHostAccess", "Block or change network requests"),
        ("clipboardRead", "Read what you copy"),
        ("bookmarks", "Read and change your bookmarks"),
        ("downloads", "Manage your downloads"),
        ("geolocation", "Know your location"),
        ("notifications", "Show notifications"),
    ]

    /// - Parameters:
    ///   - permissions: Raw API permission names, e.g. `tabs`, `cookies`.
    ///   - hosts: Hosts from the extension's match patterns, e.g. `*.example.com`.
    ///   - allHosts: Whether any pattern matches every site (`<all_urls>`, `*://*/*`).
    static func lines(permissions: Set<String>, hosts: Set<String>, allHosts: Bool) -> [String] {
        var lines: [String] = []
        if let siteLine = siteAccessLine(hosts: hosts, allHosts: allHosts) {
            lines.append(siteLine)
        }
        for entry in describedPermissions where permissions.contains(entry.name) {
            if !lines.contains(entry.text) {
                lines.append(entry.text)
            }
        }
        return lines
    }

    /// Whether a match-pattern host means "every site".
    static func isAllHosts(_ host: String?) -> Bool {
        host == "*"
    }

    private static func siteAccessLine(hosts: Set<String>, allHosts: Bool) -> String? {
        if allHosts || hosts.contains(where: isAllHosts) {
            return "Read and change your data on all websites"
        }
        let names = Set(hosts.map(displayName)).filter { !$0.isEmpty }.sorted()
        guard !names.isEmpty else { return nil }
        let listed = names.prefix(maxListedHosts).joined(separator: ", ")
        let remaining = names.count - maxListedHosts
        let suffix = remaining > 0 ? " and \(remaining) more" : ""
        return "Read and change your data on \(listed)\(suffix)"
    }

    /// `*.example.com` → `example.com`: subdomain wildcards read as the site itself.
    private static func displayName(_ host: String) -> String {
        host.hasPrefix("*.") ? String(host.dropFirst(2)) : host
    }
}
