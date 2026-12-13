import AppKit

/// Decides whether a link opens in Peek, the card shown over the current tab
/// (the-ora/browser#169).
///
/// Shift+click is the trigger. Ora has no behavior of its own for it: without
/// Peek the link just navigates the current tab, like a plain click. Any
/// other modifier keeps its current behavior (Cmd and Cmd+Shift open a new
/// tab), so Peek only takes Shift on its own.
enum PeekLinkTrigger {
    static func shouldPeek(
        modifierFlags: NSEvent.ModifierFlags,
        isLinkActivation: Bool,
        url: URL?
    ) -> Bool {
        // Caps Lock, the numeric keypad and Fn don't change what a click means.
        let modifiers = modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        guard isLinkActivation,
              modifiers == .shift,
              let scheme = url?.scheme?.lowercased()
        else {
            return false
        }
        // mailto:, javascript: and the like have no page to show.
        return scheme == "http" || scheme == "https"
    }
}
