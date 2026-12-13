import SwiftUI

/// Peek (the-ora/browser#169): a link shown as a card over the current tab,
/// which stays dimmed behind it. Clicking the dimmed tab or pressing Escape
/// closes it; "Open in New Tab" keeps the page as a tab.
struct PeekOverlayView: View {
    @Environment(\.theme) private var theme
    @ObservedObject var session: PeekSession
    let onClose: () -> Void
    let onOpenInNewTab: () -> Void

    @State private var isShown = false

    private let cornerRadius: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.25)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onClose)

                VStack(spacing: 8) {
                    header
                    BrowserPageView(
                        page: session.page,
                        cornerRadius: cornerRadius,
                        onCancelOperation: onClose
                    )
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(theme.border, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.3), radius: 24, x: 0, y: 8)
                }
                .frame(width: proxy.size.width * 0.88, height: proxy.size.height * 0.92)
                .scaleEffect(isShown ? 1 : 0.97)
                .opacity(isShown ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.18)) {
                isShown = true
            }
            // Typing and scrolling go to the peeked page, not to the tab behind.
            DispatchQueue.main.async {
                let contentView = session.page.contentView
                contentView.window?.makeFirstResponder(contentView)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if session.isLoading {
                ProgressView()
                    .controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(session.displayTitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.foreground)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(session.displayHost)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.foreground.opacity(0.6))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 16)

            Button(action: onOpenInNewTab) {
                Label("Open in New Tab", systemImage: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.foreground.opacity(0.8))
            .help("Open in New Tab")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.foreground.opacity(0.6))
            .help("Close (Esc)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(theme.border, lineWidth: 1)
        )
    }
}
