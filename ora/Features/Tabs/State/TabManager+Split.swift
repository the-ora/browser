import Foundation

// MARK: - Split View (the-ora/browser#167)

extension TabManager {
    /// The two split tabs, left then right, when this window shows a split.
    var splitTabs: (left: Tab, right: Tab)? {
        guard let split, let activeTab else {
            return nil
        }
        let candidates = [activeTab] + activeTab.container.tabs
        guard let left = candidates.first(where: { $0.id == split.leftID }),
              let right = candidates.first(where: { $0.id == split.rightID })
        else {
            return nil
        }
        return (left, right)
    }

    func isInSplit(_ tab: Tab) -> Bool {
        split?.contains(tab.id) ?? false
    }

    /// Shows `tab` on the right of the active tab, and focuses it.
    func openInSplitView(_ tab: Tab) {
        guard let activeTab,
              let newSplit = TabSplit(leftID: activeTab.id, rightID: tab.id, fraction: split?.fraction ?? 0.5)
        else {
            return
        }
        updateSplit(newSplit)
        activateTab(tab)
    }

    /// Back to a single page: the focused tab stays in front.
    func closeSplitView() {
        updateSplit(nil)
    }

    func setSplitFraction(_ fraction: CGFloat) {
        guard var newSplit = split else {
            return
        }
        newSplit.fraction = fraction
        updateSplit(newSplit)
    }

    /// The active tab and the other split tab are both visible: background
    /// cleanup must leave them alone.
    func isOnScreen(_ tab: Tab) -> Bool {
        tab.id == activeTab?.id || isInSplit(tab)
    }
}
