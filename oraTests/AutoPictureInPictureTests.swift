import Foundation
@testable import Ora
import Testing

struct AutoPictureInPictureTests {
    private let current = UUID()
    private let previous = UUID()

    @Test func switchingTabsFloatsThePreviousTabsVideo() {
        let commands = AutoPictureInPicture.commands(
            newTabID: current, previousTabID: previous, previousTabIsClosing: false, isEnabled: true
        )
        #expect(commands == [current: .exit, previous: .enter])
    }

    @Test func closingTheActiveTabDoesNotStartPictureInPictureForIt() {
        let commands = AutoPictureInPicture.commands(
            newTabID: current, previousTabID: previous, previousTabIsClosing: true, isEnabled: true
        )
        #expect(commands == [current: .exit])
    }

    @Test func nothingHappensWhenAutoPictureInPictureIsOff() {
        let commands = AutoPictureInPicture.commands(
            newTabID: current, previousTabID: previous, previousTabIsClosing: false, isEnabled: false
        )
        #expect(commands.isEmpty)
    }

    @Test func reactivatingTheSameTabChangesNothing() {
        let commands = AutoPictureInPicture.commands(
            newTabID: current, previousTabID: current, previousTabIsClosing: false, isEnabled: true
        )
        #expect(commands.isEmpty)
    }
}
