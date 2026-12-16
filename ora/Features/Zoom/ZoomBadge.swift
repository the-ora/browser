import SwiftUI

/// Shows the page zoom in the address bar when it is not 100%; a click resets it.
struct ZoomBadge: View {
    @ObservedObject var tab: Tab
    let foregroundColor: Color

    var body: some View {
        if !ZoomLevels.isActualSize(tab.pageZoom) {
            let percent = ZoomLevels.percent(tab.pageZoom)
            Button {
                tab.resetZoom()
            } label: {
                Text("\(percent)%")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(foregroundColor)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(Capsule().fill(foregroundColor.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .oraShortcutHelp("Reset Zoom", for: KeyboardShortcuts.Zoom.reset)
            .accessibilityLabel(Text("Zoom \(percent)%. Reset to 100%"))
        }
    }
}
