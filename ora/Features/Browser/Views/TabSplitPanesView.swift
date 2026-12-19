import SwiftUI

/// Two tabs side by side, with a draggable divider (the-ora/browser#167).
///
/// Both pages are front pages (visible and clickable); clicking into one makes
/// its tab the active tab, which the URL bar and shortcuts act on.
struct TabSplitPanesView: View {
    @Environment(\.theme) private var theme
    @EnvironmentObject private var tabManager: TabManager
    let left: Tab
    let right: Tab

    private let paneCornerRadius: CGFloat = 6
    private let paneSpacing: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let minimumFraction = TabSplit.minimumFraction(forWidth: width)
            HSplit(left: { pane(for: left) }, right: { pane(for: right) })
                .splitter { Splitter(color: .clear, inset: 0, visibleThickness: paneSpacing) }
                .fraction(fractionHolder(width: width))
                .constraints(minPFraction: minimumFraction, minSFraction: minimumFraction)
        }
    }

    private func pane(for tab: Tab) -> some View {
        let isFocused = tabManager.isActive(tab)
        return BrowserTabLayer(
            tab: tab,
            isActive: true,
            isFocused: isFocused,
            onMouseDown: { focus(tab) }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Pages report their own clicks (a gesture over them could delay
        // them); this covers the loading and error views, which are not pages.
        .simultaneousGesture(
            TapGesture().onEnded { focus(tab) },
            including: showsPage(tab) ? .subviews : .all
        )
        .clipShape(RoundedRectangle(cornerRadius: paneCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: paneCornerRadius, style: .continuous)
                .strokeBorder(theme.accent.opacity(isFocused ? 0.6 : 0), lineWidth: 2)
                .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }

    private func showsPage(_ tab: Tab) -> Bool {
        tab.isWebViewReady && !tab.hasNavigationError && tab.browserPage != nil
    }

    private func focus(_ tab: Tab) {
        guard tabManager.isInSplit(tab), !tabManager.isActive(tab) else {
            return
        }
        tabManager.activateTab(tab)
    }

    /// The split keeps its divider position in `TabManager`, written when a
    /// drag ends.
    private func fractionHolder(width: CGFloat) -> FractionHolder {
        let tabManager = tabManager
        return FractionHolder(
            TabSplit.clampedFraction(tabManager.split?.fraction ?? 0.5, width: width),
            setter: { fraction in
                MainActor.assumeIsolated {
                    tabManager.setSplitFraction(fraction)
                }
            }
        )
    }
}
