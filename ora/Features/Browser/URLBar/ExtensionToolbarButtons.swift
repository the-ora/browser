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
        if !manager.enabledExtensions.isEmpty {
            HStack(spacing: 4) {
                ForEach(manager.enabledExtensions) { installed in
                    ExtensionActionButton(installed: installed, tab: tab, manager: manager)
                        .frame(width: 30, height: 30)
                        .overlay(alignment: .topTrailing) {
                            badge(for: manager.action(for: installed, tab: tab)?.badgeText ?? "")
                        }
                }
            }
        }
    }

    /// The extension's badge (e.g. a blocked-request count), drawn over its button.
    @ViewBuilder
    private func badge(for text: String) -> some View {
        if !text.isEmpty {
            Text(text)
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 3)
                .frame(minWidth: 14, minHeight: 12)
                .foregroundStyle(.white)
                .background(Capsule().fill(Color.red))
                .offset(x: 2, y: -2)
                .allowsHitTesting(false)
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
        manager.registerToolbarButton(button, for: installed)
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
        let icon = action?.icon(for: Self.iconSize) ?? installed.webExtension.icon(for: Self.iconSize)
        button.image = icon.map(Self.sized)
        let label = action?.label ?? ""
        button.toolTip = label.isEmpty ? installed.displayName : label
        button.isEnabled = action?.isEnabled ?? true
    }

    /// WebKit can return an icon at its pixel size (a 38 px image is 38 pt),
    /// which the button would draw larger than the others. Every icon is
    /// drawn at the same point size; the copy keeps WebKit's image untouched.
    private static func sized(_ icon: NSImage) -> NSImage {
        guard icon.size != iconSize, let copy = icon.copy() as? NSImage else { return icon }
        copy.size = iconSize
        return copy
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
