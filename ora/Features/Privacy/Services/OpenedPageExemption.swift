import Foundation

/// Keeps the ad blocker away from the page the user opens.
///
/// Filter rules such as `://ads.` also match the address of an opened page (ads.telegram.org), and WebKit then
/// refuses to load it. Only what a page loads, frames included, should be filtered.
enum OpenedPageExemption {
    /// Splits a converted rule list in two: one that hides elements, and one that blocks requests but ends by
    /// allowing opened pages.
    ///
    /// They must be separate lists: `ignore-previous-rules` cancels every earlier rule of its own list, so in a
    /// single list the exemption would also bring back the page's hidden ads. Exceptions go in both lists.
    static func apply(to encodedRules: String) throws -> [String] {
        guard let rules = try JSONSerialization.jsonObject(with: Data(encodedRules.utf8)) as? [[String: Any]] else {
            return [encodedRules]
        }
        let hiding = rules.filter { [hideAction, ignoreAction].contains(actionType(of: $0)) }
        let blocking = rules.filter { actionType(of: $0) != hideAction }

        var lists: [[[String: Any]]] = []
        if hiding.contains(where: { actionType(of: $0) == hideAction }) {
            lists.append(hiding)
        }
        if blocking.contains(where: { actionType(of: $0) != ignoreAction }) {
            lists.append(blocking + [allowOpenedPages])
        }
        return try lists.map { list in
            try String(data: JSONSerialization.data(withJSONObject: list), encoding: .utf8) ?? "[]"
        }
    }

    private static let hideAction = "css-display-none"
    private static let ignoreAction = "ignore-previous-rules"

    private static let allowOpenedPages: [String: Any] = [
        "trigger": ["url-filter": ".*", "resource-type": ["document"], "load-context": ["top-frame"]],
        "action": ["type": ignoreAction]
    ]

    private static func actionType(of rule: [String: Any]) -> String {
        (rule["action"] as? [String: Any])?["type"] as? String ?? ""
    }
}
