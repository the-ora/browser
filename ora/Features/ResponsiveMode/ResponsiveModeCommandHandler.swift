import AppKit
import SwiftUI

extension Notification.Name {
    static let toggleResponsiveMode = Notification.Name("ToggleResponsiveMode")
}

struct ResponsiveModeCommandHandler: ViewModifier {
    let tab: Tab
    @State private var window: NSWindow?

    // Toggles the mode of the tab when the menu command targets the tab's window.
    func body(content: Content) -> some View {
        content
            .background(WindowReader(window: $window))
            .onReceive(NotificationCenter.default.publisher(for: .toggleResponsiveMode)) { note in
                guard let page = tab.browserPage, let window, note.object as? NSWindow === window else {
                    return
                }
                ResponsiveModeStore.shared.toggle(tabID: tab.id, page: page)
            }
    }
}

extension View {
    // Lets the Responsive Design Mode command toggle the mode of this tab.
    func responsiveModeCommands(tab: Tab) -> some View {
        modifier(ResponsiveModeCommandHandler(tab: tab))
    }
}
