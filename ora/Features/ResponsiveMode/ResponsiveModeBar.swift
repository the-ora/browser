import SwiftUI

struct ResponsiveModeBar: View {
    @ObservedObject private var store = ResponsiveModeStore.shared
    @Environment(\.theme) private var theme
    let tab: Tab

    var body: some View {
        if let mode = store.mode(for: tab.id), let page = tab.browserPage {
            HStack(spacing: 8) {
                devicePicker(mode: mode, page: page)
                sizeFields(mode: mode, page: page)
                URLBarButton(systemName: "rotate.right", isEnabled: true, foregroundColor: theme.foreground) {
                    store.change(to: mode.rotated(), tabID: tab.id, page: page)
                }
                .help("Rotate")
                Text(store.fit(for: tab.id).map { "\($0.percent)%" } ?? "")
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(theme.mutedForeground)
                    .frame(minWidth: 40, alignment: .leading)
                Spacer(minLength: 0)
                URLBarButton(systemName: "xmark", isEnabled: true, foregroundColor: theme.foreground) {
                    store.change(to: nil, tabID: tab.id, page: page)
                }
                .oraShortcutHelp("Close Responsive Design Mode", for: KeyboardShortcuts.Developer.responsiveDesignMode)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(theme.background)
            .overlay(alignment: .bottom) {
                Rectangle().fill(theme.border).frame(height: 1)
            }
        }
    }

    // Builds the menu that picks a device preset.
    private func devicePicker(mode: ResponsiveMode, page: BrowserPage) -> some View {
        Picker("Device", selection: Binding(
            get: { mode.preset },
            set: { store.change(to: mode.switched(to: $0), tabID: tab.id, page: page) }
        )) {
            ForEach(DevicePreset.allCases) { preset in
                Text(preset.title).tag(preset)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
    }

    // Builds the width and height fields, editable only for Responsive.
    private func sizeFields(mode: ResponsiveMode, page: BrowserPage) -> some View {
        let size = mode.viewportSize
        let isEditable = mode.preset.hasCustomSize
        return HStack(spacing: 4) {
            ResponsiveSizeField(label: "Width", value: size.width, isEditable: isEditable) { width in
                let resized = mode.withViewportSize(DeviceSize(width: width, height: size.height))
                store.change(to: resized, tabID: tab.id, page: page)
            }
            Text("×")
                .font(.system(size: 13))
                .foregroundColor(theme.mutedForeground)
            ResponsiveSizeField(label: "Height", value: size.height, isEditable: isEditable) { height in
                let resized = mode.withViewportSize(DeviceSize(width: size.width, height: height))
                store.change(to: resized, tabID: tab.id, page: page)
            }
        }
    }
}
