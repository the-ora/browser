import SwiftUI

struct ResponsiveSizeField: View {
    @Environment(\.theme) private var theme
    @FocusState private var isFocused: Bool
    @State private var text = ""
    let label: String
    let value: Int
    let isEditable: Bool
    let onCommit: (Int) -> Void

    var body: some View {
        Group {
            if isEditable {
                TextField(label, text: $text)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .onSubmit(commit)
                    .onChange(of: isFocused) { _, focused in
                        if !focused { commit() }
                    }
            } else {
                Text(String(value))
                    .foregroundColor(theme.mutedForeground)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .monospacedDigit()
        .multilineTextAlignment(.center)
        .frame(width: 52, height: 22)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isEditable ? theme.mutedBackground : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(isFocused ? theme.foreground.opacity(0.2) : theme.border, lineWidth: 1)
        )
        .accessibilityLabel(Text(label))
        .onAppear { text = String(value) }
        .onChange(of: value) { _, newValue in text = String(newValue) }
    }

    // Sends the typed number, limited to the allowed range, or puts the current value back.
    private func commit() {
        guard let number = Int(text.trimmingCharacters(in: .whitespaces)) else {
            text = String(value)
            return
        }
        let side = DeviceSize.clampedSide(number)
        text = String(side)
        if side != value { onCommit(side) }
    }
}
