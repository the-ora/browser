import AppKit
@testable import Ora
import Testing

struct PeekLinkTriggerTests {
    private let link = URL(string: "https://example.com/article")

    @Test func shiftClickingAWebLinkPeeks() {
        #expect(PeekLinkTrigger.shouldPeek(modifierFlags: .shift, isLinkActivation: true, url: link))
        #expect(PeekLinkTrigger.shouldPeek(
            modifierFlags: .shift,
            isLinkActivation: true,
            url: URL(string: "http://example.com")
        ))
    }

    @Test func aPlainClickNavigatesTheTab() {
        #expect(!PeekLinkTrigger.shouldPeek(modifierFlags: [], isLinkActivation: true, url: link))
    }

    /// Cmd and Cmd+Shift keep opening a new tab; other combinations keep
    /// whatever they did before.
    @Test func shiftWithAnotherModifierDoesNotPeek() {
        for extra: NSEvent.ModifierFlags in [.command, .option, .control] {
            #expect(!PeekLinkTrigger.shouldPeek(
                modifierFlags: [.shift, extra],
                isLinkActivation: true,
                url: link
            ))
        }
    }

    @Test func capsLockDoesNotGetInTheWay() {
        #expect(PeekLinkTrigger.shouldPeek(modifierFlags: [.shift, .capsLock], isLinkActivation: true, url: link))
    }

    /// Form submissions, reloads and script navigations with Shift held are
    /// not link clicks.
    @Test func onlyLinkClicksPeek() {
        #expect(!PeekLinkTrigger.shouldPeek(modifierFlags: .shift, isLinkActivation: false, url: link))
    }

    @Test func linksWithoutAWebPageDoNotPeek() {
        for string in ["mailto:someone@example.com", "javascript:void(0)", "file:///tmp/a.html", "about:blank"] {
            #expect(!PeekLinkTrigger.shouldPeek(
                modifierFlags: .shift,
                isLinkActivation: true,
                url: URL(string: string)
            ))
        }
        #expect(!PeekLinkTrigger.shouldPeek(modifierFlags: .shift, isLinkActivation: true, url: nil))
    }
}

@MainActor
struct PeekControllerTests {
    private let spaceID = UUID()

    private func blankURL() throws -> URL {
        try #require(URL(string: "about:blank"))
    }

    /// Records the pages Peek tears down.
    private final class Disposals {
        var pages: [BrowserPage] = []
    }

    private func makeController(_ disposals: Disposals) -> PeekController {
        PeekController(
            makePage: { spaceID, isPrivate in
                Tab.makeBrowserPage(spaceID: spaceID, isPrivate: isPrivate)
            },
            disposePage: { page in
                disposals.pages.append(page)
                page.teardown()
            }
        )
    }

    @Test func openingShowsTheLinkInTheTabsSpaceAndPrivacyMode() throws {
        let url = try blankURL()
        let controller = makeController(Disposals())

        let session = controller.open(url: url, spaceID: spaceID, isPrivate: true, sourceTab: nil)

        #expect(controller.session === session)
        #expect(controller.isPresented)
        #expect(session.url == url)
        #expect(session.spaceID == spaceID)
        #expect(session.isPrivate)
        #expect(session.page.delegate === session.pageDelegate)
        controller.close()
    }

    @Test func openingAnotherLinkReplacesThePeekAndTearsItDown() throws {
        let url = try blankURL()
        let disposals = Disposals()
        let controller = makeController(disposals)

        let first = controller.open(url: url, spaceID: spaceID, isPrivate: true, sourceTab: nil)
        let second = controller.open(url: url, spaceID: spaceID, isPrivate: true, sourceTab: nil)

        #expect(controller.session === second)
        #expect(disposals.pages.count == 1)
        #expect(disposals.pages.first === first.page)
        controller.close()
    }

    @Test func closingTearsThePageDown() throws {
        let url = try blankURL()
        let disposals = Disposals()
        let controller = makeController(disposals)
        let session = controller.open(url: url, spaceID: spaceID, isPrivate: true, sourceTab: nil)

        controller.close()

        #expect(controller.session == nil)
        #expect(!controller.isPresented)
        #expect(disposals.pages.count == 1)
        #expect(disposals.pages.first === session.page)
        #expect(session.page.delegate == nil)
    }

    @Test func closingWithoutAPeekDoesNothing() {
        let disposals = Disposals()
        let controller = makeController(disposals)

        controller.close()

        #expect(controller.session == nil)
        #expect(disposals.pages.isEmpty)
    }

    /// "Open in New Tab" keeps the page: it must not be torn down, and Peek
    /// must stop receiving its events.
    @Test func detachingKeepsThePageAlive() throws {
        let url = try blankURL()
        let disposals = Disposals()
        let controller = makeController(disposals)
        let session = controller.open(url: url, spaceID: spaceID, isPrivate: true, sourceTab: nil)

        let detached = controller.detachSession()

        #expect(detached === session)
        #expect(controller.session == nil)
        #expect(disposals.pages.isEmpty)
        #expect(session.page.delegate == nil)
        #expect(controller.detachSession() == nil)
        session.page.teardown()
    }

    @Test func navigationUpdatesTheHeader() throws {
        let url = try blankURL()
        let controller = makeController(Disposals())
        let session = controller.open(url: url, spaceID: spaceID, isPrivate: true, sourceTab: nil)
        let destination = try #require(URL(string: "https://www.example.com/story"))

        session.pageDelegate?.browserPage(
            session.page,
            didUpdateNavigation: BrowserNavigationEvent(
                phase: .finished,
                url: destination,
                title: "A story",
                progress: 100,
                isLoading: false
            )
        )

        #expect(session.url == destination)
        #expect(session.displayTitle == "A story")
        #expect(session.displayHost == "example.com")
        #expect(!session.isLoading)
        controller.close()
    }

    @Test func theHostStandsInForAMissingTitle() throws {
        let url = try blankURL()
        let controller = makeController(Disposals())
        let session = controller.open(url: url, spaceID: spaceID, isPrivate: true, sourceTab: nil)
        session.url = try #require(URL(string: "https://www.example.com/a"))

        #expect(session.displayTitle == "example.com")
        controller.close()
    }
}
