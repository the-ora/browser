import AppKit

/// Makes Command+= zoom in, as Command++ does, without a second item in the View menu.
final class ZoomInEqualsKeyMonitor {
    static let shared = ZoomInEqualsKeyMonitor()

    private var monitor: Any?

    /// Starts listening for key presses in this app.
    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard Self.isZoomInKey(characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags) else {
                return event
            }
            NotificationCenter.default.post(name: .zoomIn, object: NSApp.keyWindow)
            return nil
        }
    }

    /// Returns true for Command+= while Zoom In still has its default shortcut.
    static func isZoomInKey(characters: String?, modifiers: NSEvent.ModifierFlags) -> Bool {
        let zoomIn = KeyboardShortcuts.Zoom.zoomIn
        guard zoomIn.currentChord == zoomIn.defaultChord else { return false }
        let pressed = modifiers.intersection([.command, .shift, .option, .control])
        return characters == "=" && pressed == .command
    }
}
