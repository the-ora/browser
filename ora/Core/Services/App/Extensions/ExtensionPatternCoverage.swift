import Foundation

/// Site-access patterns to grant an extension without overlap.
///
/// WebKit runs an extension's content scripts once per granted pattern
/// that matches the page. Granting both `*://*.example.com/*` and
/// `*://www.example.com/*` makes every content script run twice on
/// www.example.com. Chrome runs them once. Extensions keep state in their
/// content scripts, so two copies can fight each other; for example, two
/// MutationObservers each rewriting what the other wrote, which freezes
/// the page.
enum ExtensionPatternCoverage {
    /// The smallest subset of `patterns` that still covers all of them:
    /// a pattern is dropped when another one already matches everything it
    /// matches. Broader patterns are kept over narrower ones.
    ///
    /// - Parameter covers: Whether the first pattern matches everything the second does.
    static func minimalCover<Pattern>(_ patterns: [Pattern], covers: (Pattern, Pattern) -> Bool) -> [Pattern] {
        let breadth = patterns.map { pattern in patterns.filter { covers(pattern, $0) }.count }
        let broadestFirst = patterns.indices
            .sorted { breadth[$0] != breadth[$1] ? breadth[$0] > breadth[$1] : $0 < $1 }
            .map { patterns[$0] }
        var chosen: [Pattern] = []
        for candidate in broadestFirst where !chosen.contains(where: { covers($0, candidate) }) {
            chosen.append(candidate)
        }
        return chosen
    }
}
