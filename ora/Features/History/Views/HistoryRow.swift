import AppKit
import SwiftUI

struct HistoryRow: View {
    let entry: History
    let onOpen: () -> Void
    let onOpenInCurrentTab: () -> Void
    let onDelete: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            FavIcon(
                isWebViewReady: true,
                favicon: entry.faviconURL,
                faviconLocalFile: entry.faviconLocalFile,
                textColor: Color(.secondaryLabelColor)
            )
            .frame(width: 16, height: 16)

            Text(entry.title.isEmpty ? entry.urlString : entry.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(theme.foreground)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)

            Text(displayHost)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 8)

            if isHovered {
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove from History")
            } else {
                Text(entry.lastAccessedAt.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .monospacedDigit()
                    .frame(minWidth: 20, alignment: .trailing)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 30)
        .background(
            ConditionallyConcentricRectangle(cornerRadius: 8)
                .fill(isHovered ? theme.mutedBackground.opacity(0.5) : .clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onOpen)
        .help(entry.urlString)
        .contextMenu {
            Button("Open in New Tab", action: onOpen)
            Button("Open in Current Tab", action: onOpenInCurrentTab)

            Divider()

            Button("Copy Link") {
                ClipboardUtils.copyToClipboard(entry.urlString)
            }

            Divider()

            Button("Remove from History", role: .destructive, action: onDelete)
        }
    }

    private var displayHost: String {
        guard let host = entry.url.host else {
            return entry.urlString
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
