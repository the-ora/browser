import AppKit
import SwiftUI
import WebKit

/// One toolbar button per installed web extension, shown in the URL bar of
/// non-private windows. Clicking opens the extension's popup (or fires its
/// `action.onClicked`). Renders nothing before macOS 15.4.
struct ExtensionToolbarButtons: View {
    let tab: Tab

    var body: some View {
        if #available(macOS 15.4, *) {
            ExtensionToolbarButtonRow(tab: tab)
        }
    }
}

@available(macOS 15.4, *)
private struct ExtensionToolbarButtonRow: View {
    @ObservedObject private var manager = ExtensionManager.shared
    let tab: Tab

    var body: some View {
        if !manager.installedExtensions.isEmpty {
            HStack(spacing: 4) {
                ForEach(manager.installedExtensions) { installed in
                    ExtensionActionButton(installed: installed, tab: tab, manager: manager)
                        .frame(width: 30, height: 30)
                }
            }
        }
    }
}

/// AppKit button so the popup has a real `NSView` to anchor its popover to.
@available(macOS 15.4, *)
private struct ExtensionActionButton: NSViewRepresentable {
    let installed: InstalledWebExtension
    let tab: Tab
    let manager: ExtensionManager

    private static let iconSize = NSSize(width: 18, height: 18)

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.imageScaling = .scaleProportionallyDown
        button.target = context.coordinator
        button.action = #selector(Coordinator.clicked(_:))
        configure(button)
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.parent = self
        configure(nsView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    private func configure(_ button: NSButton) {
        let action = manager.action(for: installed, tab: tab)
        button.image = action?.icon(for: Self.iconSize) ?? installed.webExtension.icon(for: Self.iconSize)
        let label = action?.label ?? ""
        button.toolTip = label.isEmpty ? installed.displayName : label
        button.isEnabled = action?.isEnabled ?? true
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: ExtensionActionButton

        init(parent: ExtensionActionButton) {
            self.parent = parent
        }

        @objc func clicked(_ sender: NSButton) {
            parent.manager.performAction(for: parent.installed, tab: parent.tab, anchor: sender)
        }
    }
}
