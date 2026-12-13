import Foundation
@testable import Ora
import SwiftData
import Testing

struct HistoryListTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, month: Int = 3) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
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

    @Test func groupsByDayNewestFirst() {
        let entries = [date(10, 9), date(12, 8), date(10, 18), date(12, 20), date(11, 0)]

        let sections = HistoryList.groupedByDay(entries, calendar: calendar) { $0 }

        #expect(sections.map(\.day) == [date(12, 0), date(11, 0), date(10, 0)])
        #expect(sections.map(\.entries) == [
            [date(12, 20), date(12, 8)],
            [date(11, 0)],
            [date(10, 18), date(10, 9)]
        ])
    }

    @Test func groupingUsesTheCalendarTimeZone() {
        // 23:00 UTC on the 10th is already the 11th in Tokyo.
        var tokyo = calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!

        let sections = HistoryList.groupedByDay([date(10, 23), date(10, 1)], calendar: tokyo) { $0 }

        #expect(sections.count == 2)
    }

    @Test func groupingNothingGivesNoSections() {
        #expect(HistoryList.groupedByDay([Date](), calendar: calendar) { $0 }.isEmpty)
    }

    // MARK: - Titles

    @Test func recentDaysAreNamed() {
        let now = date(12, 15)
        #expect(HistoryList.title(forDay: date(12, 0), now: now, calendar: calendar) == "Today")
        #expect(HistoryList.title(forDay: date(11, 0), now: now, calendar: calendar) == "Yesterday")
    }

    @Test func olderDaysShowTheirDate() {
        let title = HistoryList.title(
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

    private func visit(_ urlString: String, in space: TabContainer) {
        let url = URL(string: urlString)!
        manager.record(title: urlString, url: url, faviconURL: url, container: space)
    }

    @Test func deleteRemovesOnlyThatEntry() throws {
        let work = space("Work")
        visit("https://a.example", in: work)
        visit("https://b.example", in: work)

        let entry = try #require(manager.search("a.example", activeContainerId: work.id).first)
        manager.delete(entry)

        #expect(manager.search("", activeContainerId: work.id).map(\.urlString) == ["https://b.example"])
    }

    @Test func clearingASpaceKeepsOtherSpacesHistory() {
        let work = space("Work")
        let personal = space("Personal")
        visit("https://a.example", in: work)
        visit("https://b.example", in: personal)

        manager.clearContainerHistory(work)

        #expect(manager.search("", activeContainerId: work.id).isEmpty)
        #expect(manager.search("", activeContainerId: personal.id).map(\.urlString) == ["https://b.example"])
    }
}
