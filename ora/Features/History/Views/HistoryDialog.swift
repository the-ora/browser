import SwiftData
import SwiftUI

/// Browsing history of one space, shown over the browser window with the
/// dialog manager (the-ora/browser#185). In the window rather than in a
/// window of its own so it knows which space is active and opens entries in
/// that window's tabs.
struct HistoryDialog: View {
    let container: TabContainer
    let dismiss: () -> Void

    @Environment(\.theme) private var theme
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject var historyManager: HistoryManager
    @EnvironmentObject var downloadManager: DownloadManager
    @EnvironmentObject var privacyMode: PrivacyMode
    @EnvironmentObject var dialogManager: DialogManager
    @EnvironmentObject var toastManager: ToastManager

    /// A query rather than a fetch so the list follows visits recorded,
    /// and entries deleted, while it is open.
    @Query private var entries: [History]
    @State private var searchText = ""

    init(container: TabContainer, dismiss: @escaping () -> Void) {
        self.container = container
        self.dismiss = dismiss
        let containerId = container.id
        _entries = Query(
            filter: #Predicate<History> { $0.container?.id == containerId },
            sort: \.lastAccessedAt,
            order: .reverse
        )
    }

    private var sections: [HistoryList.DaySection<History>] {
        let matching = entries.filter { entry in
            HistoryList.matches(title: entry.title, urlString: entry.urlString, query: searchText)
        }
        return HistoryList.groupedByDay(matching) { $0.lastAccessedAt }
    }

    var body: some View {
        // Outer frame
        VStack(alignment: .leading, spacing: 0) {
            // Inner content
            VStack(alignment: .leading, spacing: 0) {
                header
                OraInput(
                    text: $searchText,
                    placeholder: "Search history...",
                    size: .md,
                    leadingIcon: "magnifyingglass"
                )
                .padding(.bottom, 8)
                content
            }
            .frame(width: 620, height: 560)
            .padding(12)
            .background(theme.popoverMutedBackground)
            .cornerRadius(11)
            .overlay {
                ConditionallyConcentricRectangle(cornerRadius: 11)
                    .stroke(theme.border, lineWidth: 0.5)
            }
        }
        .padding(3)
        .background(theme.popoverBackground)
        .cornerRadius(14)
        .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("History")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(theme.foreground)
                Text("\(container.emoji) \(container.name)")
                    .font(.system(size: 13))
                    .foregroundColor(theme.mutedForeground)
                    .lineLimit(1)
            }

            Spacer()

            OraButton(
                label: "Clear History",
                variant: .destructive,
                size: .sm,
                isDisabled: entries.isEmpty,
                action: confirmClearHistory
            )
        }
        .padding(.bottom, 16)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        let sections = sections

        if entries.isEmpty {
            placeholder("No History", detail: "Pages you visit in this space will appear here")
        } else if sections.isEmpty {
            placeholder("No results for \u{201C}\(searchText)\u{201D}", detail: nil)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(sections, id: \.day) { section in
                        Text(HistoryList.title(forDay: section.day))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.top, 10)
                            .padding(.bottom, 4)

                        ForEach(section.entries) { entry in
                            HistoryRow(
                                entry: entry,
                                onOpen: { open(entry, inNewTab: true) },
                                onOpenInCurrentTab: { open(entry, inNewTab: false) },
                                onDelete: { delete(entry) }
                            )
                        }
                    }
                }
            }
        }
    }

    private func placeholder(_ title: String, detail: String?) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(theme.foreground)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundColor(theme.mutedForeground)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private func open(_ entry: History, inNewTab: Bool) {
        if !inNewTab, let activeTab = tabManager.activeTab {
            activeTab.loadURL(entry.url.absoluteString)
        } else {
            tabManager.openTab(
                url: entry.url,
                historyManager: historyManager,
                downloadManager: downloadManager,
                isPrivate: privacyMode.isPrivate
            )
        }
        dismiss()
    }

    private func delete(_ entry: History) {
        withAnimation(.easeOut(duration: 0.2)) {
            historyManager.delete(entry)
        }
    }

    private func confirmClearHistory() {
        let container = container
        dialogManager.confirm(
            title: "Clear History?",
            message: "This removes every page visited in \(container.name). It can\u{2019}t be undone.",
            icon: .brush1,
            confirmLabel: "Clear History",
            variant: .destructive,
            onConfirm: { [historyManager, toastManager] in
                historyManager.clearContainerHistory(container)
                toastManager.show("History cleared", icon: .system("trash"))
            }
        )
    }
}
