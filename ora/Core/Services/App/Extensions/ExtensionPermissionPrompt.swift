import AppKit
import WebKit

/// Asks the user before an extension is installed or gets more access.
@available(macOS 15.4, *)
@MainActor
enum ExtensionPermissionPrompt {
    /// Shows what the extension's manifest asks for. Returns whether to install it.
    static func confirmInstall(of webExtension: WKWebExtension) -> Bool {
        let patterns = webExtension.allRequestedMatchPatterns
        let lines = ExtensionPermissionSummary.lines(
            permissions: Set(webExtension.requestedPermissions.map(\.rawValue)),
            hosts: Set(patterns.compactMap(\.host)),
            allHosts: patterns.contains(where: \.matchesAllURLs)
        )
        let name = displayName(of: webExtension)
        let message = lines.isEmpty
            ? "It doesn't ask for any special access."
            : "It will be able to:\n" + bulleted(lines)
        return confirm(title: "Add “\(name)”?", message: message, confirmTitle: "Add Extension")
    }

    /// Asks about access an installed extension requests while running.
    /// Returns whether to grant all of it.
    static func confirmRequest(
        from webExtension: WKWebExtension,
        permissions: Set<String>,
        hosts: Set<String>,
        allHosts: Bool = false
    ) -> Bool {
        var lines = ExtensionPermissionSummary.lines(permissions: permissions, hosts: hosts, allHosts: allHosts)
        if lines.isEmpty {
            // Nothing sensitive by our list, but still name what was asked for.
            lines = permissions.sorted()
        }
        guard !lines.isEmpty else { return false }
        let name = displayName(of: webExtension)
        return confirm(
            title: "“\(name)” wants additional access",
            message: "Allow it to:\n" + bulleted(lines),
            confirmTitle: "Allow"
        )
    }

    private static func displayName(of webExtension: WKWebExtension) -> String {
        webExtension.displayName ?? "This extension"
    }

    private static func bulleted(_ lines: [String]) -> String {
        lines.map { "• \($0)" }.joined(separator: "\n")
    }

    private static func confirm(title: String, message: String, confirmTitle: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .informational
        alert.addButton(withTitle: confirmTitle)
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
