import Foundation
@testable import Ora
import SwiftData
import Testing

struct HistoryListTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, month: Int = 3) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)))
    }

    // MARK: - Search

    @Test func blankSearchMatchesEverything() {
        #expect(HistoryList.matches(title: "Ora", urlString: "https://ora.dev", query: ""))
        #expect(HistoryList.matches(title: "Ora", urlString: "https://ora.dev", query: "   "))
    }

    @Test func searchMatchesTitleOrURLIgnoringCase() {
        #expect(HistoryList.matches(title: "Swift Forums", urlString: "https://forums.swift.org", query: "forums"))
        #expect(HistoryList.matches(title: "Home", urlString: "https://github.com/the-ora", query: "GITHUB"))
        #expect(HistoryList.matches(title: "Home", urlString: "https://example.com", query: " home "))
        #expect(!HistoryList.matches(title: "Home", urlString: "https://example.com", query: "ora"))
    }

    // MARK: - Grouping

    @Test func groupsByDayNewestFirst() throws {
        let entries = try [date(10, 9), date(12, 8), date(10, 18), date(12, 20), date(11, 0)]

        let sections = HistoryList.groupedByDay(entries, calendar: calendar) { $0 }

        let expectedDays = try [date(12, 0), date(11, 0), date(10, 0)]
        let expectedEntries = try [
            [date(12, 20), date(12, 8)],
            [date(11, 0)],
            [date(10, 18), date(10, 9)]
        ]
        #expect(sections.map(\.day) == expectedDays)
        #expect(sections.map(\.entries) == expectedEntries)
    }

    @Test func groupingUsesTheCalendarTimeZone() throws {
        // 23:00 UTC on the 10th is already the 11th in Tokyo.
        var tokyo = calendar
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let entries = try [date(10, 23), date(10, 1)]

        let sections = HistoryList.groupedByDay(entries, calendar: tokyo) { $0 }

        #expect(sections.count == 2)
    }

    @Test func groupingNothingGivesNoSections() {
        #expect(HistoryList.groupedByDay([Date](), calendar: calendar) { $0 }.isEmpty)
    }

    // MARK: - Titles

    @Test func recentDaysAreNamed() throws {
        let now = try date(12, 15)
        let today = try date(12, 0)
        let yesterday = try date(11, 0)
        #expect(HistoryList.title(forDay: today, now: now, calendar: calendar) == "Today")
        #expect(HistoryList.title(forDay: yesterday, now: now, calendar: calendar) == "Yesterday")
    }

    @Test func olderDaysShowTheirDate() throws {
        let title = try HistoryList.title(
            forDay: date(2, 0),
            now: date(12, 15),
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        #expect(title == "Monday, March 2, 2026")
    }
}

@MainActor
struct HistoryManagerTests {
    private let container: ModelContainer
    private let context: ModelContext
    private let manager: HistoryManager

    init() throws {
        container = try ModelConfiguration.createOraContainer(isPrivate: true)
        context = ModelContext(container)
        manager = HistoryManager(modelContainer: container, modelContext: context)
    }

    private func space(_ name: String) -> TabContainer {
        let space = TabContainer(name: name)
        context.insert(space)
        return space
    }

    private func visit(_ urlString: String, in space: TabContainer) throws {
        let url = try #require(URL(string: urlString))
        manager.record(title: urlString, url: url, faviconURL: url, container: space)
    }

    @Test func deleteRemovesOnlyThatEntry() throws {
        let work = space("Work")
        try visit("https://a.example", in: work)
        try visit("https://b.example", in: work)

        let entry = try #require(manager.search("a.example", activeContainerId: work.id).first)
        manager.delete(entry)

        #expect(manager.search("", activeContainerId: work.id).map(\.urlString) == ["https://b.example"])
    }

    @Test func clearingASpaceKeepsOtherSpacesHistory() throws {
        let work = space("Work")
        let personal = space("Personal")
        try visit("https://a.example", in: work)
        try visit("https://b.example", in: personal)

        manager.clearContainerHistory(work)

        #expect(manager.search("", activeContainerId: work.id).isEmpty)
        #expect(manager.search("", activeContainerId: personal.id).map(\.urlString) == ["https://b.example"])
    }
}
