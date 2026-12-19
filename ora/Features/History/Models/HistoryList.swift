import Foundation

/// Pure helpers behind the History view (the-ora/browser#185): filtering and
/// grouping entries by day, kept apart from SwiftData and SwiftUI so they can
/// be unit tested.
enum HistoryList {
    struct DaySection<Entry> {
        /// Start of the day, in the calendar used to group.
        let day: Date
        /// Newest first.
        let entries: [Entry]
    }

    /// Whether an entry matches the search text, on its title or its URL.
    /// Empty or blank text matches everything.
    static func matches(title: String, urlString: String, query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else {
            return true
        }
        return title.localizedStandardContains(query) || urlString.localizedStandardContains(query)
    }

    /// Groups entries by the day of `date`, newest day first and newest entry
    /// first within a day, whatever the order they come in.
    static func groupedByDay<Entry>(
        _ entries: [Entry],
        calendar: Calendar = .current,
        date: (Entry) -> Date
    ) -> [DaySection<Entry>] {
        let sorted = entries.sorted { date($0) > date($1) }
        var sections: [DaySection<Entry>] = []
        var currentDay: Date?
        var currentEntries: [Entry] = []

        for entry in sorted {
            let day = calendar.startOfDay(for: date(entry))
            if day != currentDay {
                if let currentDay {
                    sections.append(DaySection(day: currentDay, entries: currentEntries))
                }
                currentDay = day
                currentEntries = []
            }
            currentEntries.append(entry)
        }
        if let currentDay {
            sections.append(DaySection(day: currentDay, entries: currentEntries))
        }
        return sections
    }

    /// "Today", "Yesterday", or the full date for older days.
    static func title(
        forDay day: Date,
        now: Date = Date(),
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        if calendar.isDate(day, inSameDayAs: now) {
            return "Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(day, inSameDayAs: yesterday)
        {
            return "Yesterday"
        }
        var style = Date.FormatStyle(date: .complete, time: .omitted, locale: locale, calendar: calendar)
        style.timeZone = calendar.timeZone
        return day.formatted(style)
    }
}
