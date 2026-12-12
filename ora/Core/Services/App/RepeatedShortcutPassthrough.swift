import AppKit
import SwiftUI
import WebKit

/// Pages get a key equivalent before the app menu, so a page that handles
/// one of Ora's shortcuts itself (Discord and ⌘S, for example) keeps Ora
/// from ever seeing it (the-ora/browser#151). As in Arc, pressing the same
/// shortcut again quickly skips the page and runs Ora's command.
@MainActor
final class RepeatedShortcutPassthrough {
    static let shared = RepeatedShortcutPassthrough()

    private var tracker = RepeatedShortcutTracker()
    private var monitor: Any?

    private init() {}

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard !event.isARepeat,
              let chord = KeyChord(fromEvent: event),
              chord.modifiers.contains(.command),
              !RepeatedShortcutTracker.isEditingShortcut(chord),
              Self.isOraShortcut(chord),
              Self.pageHasKeyboardFocus(in: event.window),
              tracker.isRepeat(of: chord, at: event.timestamp)
        else {
            return event
        }

        if NSApp.mainMenu?.performKeyEquivalent(with: event) == true {
            return nil
        }
        return event
    }

    private static func isOraShortcut(_ chord: KeyChord) -> Bool {
        KeyboardShortcuts.allShortcuts.contains {
            RepeatedShortcutTracker.isSameShortcut($0.currentChord, chord)
        }
    }

    private static func pageHasKeyboardFocus(in window: NSWindow?) -> Bool {
        var responder = window?.firstResponder as? NSView
        while let view = responder {
            if view is WKWebView {
                return true
            }
            responder = view.superview
        }
        return false
    }
}

/// Tells whether a shortcut press repeats the previous one quickly enough to
/// skip the page.
struct RepeatedShortcutTracker {
    static let repeatInterval: TimeInterval = 0.5

    private var lastPress: (chord: KeyChord, time: TimeInterval)?

    /// Records a press and tells whether it repeats the previous one. A
    /// repeat starts over, so a third press goes to the page again.
    mutating func isRepeat(of chord: KeyChord, at time: TimeInterval) -> Bool {
        if let lastPress,
           Self.isSameShortcut(lastPress.chord, chord),
           time - lastPress.time <= Self.repeatInterval
        {
            self.lastPress = nil
            return true
        }
        lastPress = (chord, time)
        return false
    }

    /// Undo, redo, cut, copy, paste, paste and match style, and select all.
    /// These always go to the page, even when a custom Ora shortcut uses one
    /// (Close Tab on ⌘Z, say), so pressing them fast in a web editor never
    /// runs an Ora command.
    static let editingShortcuts: [KeyChord] = [
        KeyChord(keyEquivalent: "z", modifiers: [.command]),
        KeyChord(keyEquivalent: "z", modifiers: [.command, .shift]),
        KeyChord(keyEquivalent: "x", modifiers: [.command]),
        KeyChord(keyEquivalent: "c", modifiers: [.command]),
        KeyChord(keyEquivalent: "v", modifiers: [.command]),
        KeyChord(keyEquivalent: "v", modifiers: [.command, .option, .shift]),
        KeyChord(keyEquivalent: "a", modifiers: [.command])
    ]

    static func isEditingShortcut(_ chord: KeyChord) -> Bool {
        editingShortcuts.contains { isSameShortcut($0, chord) }
    }

    /// Shortcuts with ⇧ are stored with a lowercase key, while key events
    /// report it uppercase.
    static func isSameShortcut(_ lhs: KeyChord, _ rhs: KeyChord) -> Bool {
        lhs.modifiers == rhs.modifiers
            && String(lhs.keyEquivalent.character).lowercased() == String(rhs.keyEquivalent.character).lowercased()
    }
}
