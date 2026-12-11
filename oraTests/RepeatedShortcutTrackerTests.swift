@testable import Ora
import SwiftUI
import Testing

/// Pressing an Ora shortcut twice quickly skips the page (the-ora/browser#151).
struct RepeatedShortcutTrackerTests {
    private let commandS = KeyChord(keyEquivalent: "s", modifiers: [.command])
    private let commandD = KeyChord(keyEquivalent: "d", modifiers: [.command])

    @Test func firstPressGoesToThePage() {
        var tracker = RepeatedShortcutTracker()
        let isRepeat = tracker.isRepeat(of: commandS, at: 10)
        #expect(!isRepeat)
    }

    @Test func quickSecondPressSkipsThePage() {
        var tracker = RepeatedShortcutTracker()
        _ = tracker.isRepeat(of: commandS, at: 10)
        let isRepeat = tracker.isRepeat(of: commandS, at: 10.3)
        #expect(isRepeat)
    }

    @Test func slowSecondPressGoesToThePage() {
        var tracker = RepeatedShortcutTracker()
        _ = tracker.isRepeat(of: commandS, at: 10)
        let isRepeat = tracker.isRepeat(of: commandS, at: 11)
        #expect(!isRepeat)
    }

    @Test func differentShortcutIsNotARepeat() {
        var tracker = RepeatedShortcutTracker()
        _ = tracker.isRepeat(of: commandS, at: 10)
        let isRepeat = tracker.isRepeat(of: commandD, at: 10.1)
        #expect(!isRepeat)
    }

    @Test func thirdPressGoesToThePageAgain() {
        var tracker = RepeatedShortcutTracker()
        _ = tracker.isRepeat(of: commandS, at: 10)
        _ = tracker.isRepeat(of: commandS, at: 10.1)
        let isRepeat = tracker.isRepeat(of: commandS, at: 10.2)
        #expect(!isRepeat)
    }

    @Test func shiftedShortcutMatchesItsUppercaseKeyEvent() {
        let stored = KeyChord(keyEquivalent: "d", modifiers: [.command, .shift])
        let pressed = KeyChord(keyEquivalent: "D", modifiers: [.command, .shift])
        #expect(RepeatedShortcutTracker.isSameShortcut(stored, pressed))
    }
}
