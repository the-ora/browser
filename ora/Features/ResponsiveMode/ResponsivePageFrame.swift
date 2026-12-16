import SwiftUI

struct ResponsivePageFrame<Content: View>: View {
    @ObservedObject private var store = ResponsiveModeStore.shared
    @Environment(\.theme) private var theme
    let tabID: UUID
    let page: BrowserPage
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            let mode = store.mode(for: tabID)
            let fit = mode.map { ResponsiveLayout.fit(viewport: $0.viewportSize, content: proxy.size) }
            let frame = ResponsiveLayout.centredFrame(fit?.frameSize ?? proxy.size, in: proxy.size)
            let key = LayoutKey(mode: mode, fit: fit, frame: frame, page: ObjectIdentifier(page))
            content()
                .frame(width: frame.width, height: frame.height)
                .background {
                    if mode != nil {
                        Rectangle().fill(theme.border).padding(-1)
                    }
                }
                .position(x: frame.midX, y: frame.midY)
                .onAppear { report(key) }
                .onChange(of: key) { _, newKey in report(newKey) }
        }
        .background(store.mode(for: tabID) == nil ? Color.clear : theme.solidWindowBackgroundColor)
    }

    // Tells the store which mode and frame the page is shown with.
    private func report(_ key: LayoutKey) {
        store.didLayout(tabID: tabID, page: page, mode: key.mode, fit: key.fit, frameSize: key.frame.size)
    }

    private struct LayoutKey: Equatable {
        let mode: ResponsiveMode?
        let fit: DeviceFit?
        let frame: CGRect
        let page: ObjectIdentifier
    }
}
