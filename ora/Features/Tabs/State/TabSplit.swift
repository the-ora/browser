import CoreGraphics
import Foundation

/// Two tabs shown side by side in one window (the-ora/browser#167).
///
/// One pane is focused at a time: its tab is `TabManager.activeTab`, so the URL
/// bar, navigation and shortcuts act on it. The split only lives in memory, per
/// window; it is not restored on relaunch.
struct TabSplit: Equatable {
    /// Narrowest a pane gets while dragging the divider, in points.
    static let minimumPaneWidth: CGFloat = 320

    let leftID: UUID
    let rightID: UUID
    private(set) var focusedID: UUID
    /// Share of the width taken by the left pane.
    var fraction: CGFloat

    /// A split of the tab in front (left) and another tab (right), which gets
    /// the focus. Nil if both are the same tab.
    init?(leftID: UUID, rightID: UUID, fraction: CGFloat = 0.5) {
        guard leftID != rightID else {
            return nil
        }
        self.leftID = leftID
        self.rightID = rightID
        focusedID = rightID
        self.fraction = fraction
    }

    func contains(_ id: UUID) -> Bool {
        id == leftID || id == rightID
    }

    /// The split once `id` became the active tab: focus moves to its pane, and
    /// any other tab (or none) ends the split, since only the two split tabs
    /// are on screen.
    func activeTabChanged(to id: UUID?) -> TabSplit? {
        guard let id, contains(id) else {
            return nil
        }
        var split = self
        split.focusedID = id
        return split
    }

    /// The split once `id` was closed (or moved away): with one tab left there
    /// is nothing to split.
    func removingTab(_ id: UUID) -> TabSplit? {
        contains(id) ? nil : self
    }

    /// Whether going from `previousID` to `newID` only moves focus between the
    /// two panes, so both pages stay on screen.
    func isFocusChange(from previousID: UUID?, to newID: UUID) -> Bool {
        guard let previousID else {
            return false
        }
        return contains(previousID) && contains(newID)
    }

    /// Smallest share of `width` either pane may take, so that each keeps at
    /// least `minimumPaneWidth`, or half of a window too narrow for that.
    static func minimumFraction(forWidth width: CGFloat) -> CGFloat {
        guard width > 0 else {
            return 0.5
        }
        return min(0.5, minimumPaneWidth / width)
    }

    /// `fraction` kept within the minimum pane width on both sides.
    static func clampedFraction(_ fraction: CGFloat, width: CGFloat) -> CGFloat {
        let minimum = minimumFraction(forWidth: width)
        guard fraction.isFinite else {
            return 0.5
        }
        return min(1 - minimum, max(minimum, fraction))
    }
}
