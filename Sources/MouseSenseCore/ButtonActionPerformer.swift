import AppKit
import ApplicationServices
import Foundation

/// Executes `MouseButtonAction`s by synthesizing standard macOS keyboard shortcuts.
enum ButtonActionPerformer {
    private struct KeyStroke {
        let keyCode: CGKeyCode
        let flags: CGEventFlags
    }

    // Virtual key codes (Carbon kVK_*).
    private static let keyLeftBracket: CGKeyCode = 0x21
    private static let keyRightBracket: CGKeyCode = 0x1E
    private static let keyLeftArrow: CGKeyCode = 0x7B
    private static let keyRightArrow: CGKeyCode = 0x7C
    private static let keyDownArrow: CGKeyCode = 0x7D
    private static let keyUpArrow: CGKeyCode = 0x7E
    private static let keyF11: CGKeyCode = 0x67

    /// Arrow keys carry fn + numeric-pad flags on real keyboards; Dock shortcuts expect them.
    private static let arrowFlags: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskNumericPad]

    /// Performs the given action. `.none` is a no-op.
    static func perform(_ action: MouseButtonAction) {
        guard let stroke = keyStroke(for: action) else { return }
        post(stroke)
    }

    private static func keyStroke(for action: MouseButtonAction) -> KeyStroke? {
        switch action {
        case .none: return nil
        case .browserBack: return KeyStroke(keyCode: keyLeftBracket, flags: .maskCommand)
        case .browserForward: return KeyStroke(keyCode: keyRightBracket, flags: .maskCommand)
        case .missionControl: return KeyStroke(keyCode: keyUpArrow, flags: arrowFlags)
        case .appWindows: return KeyStroke(keyCode: keyDownArrow, flags: arrowFlags)
        case .spaceLeft: return KeyStroke(keyCode: keyLeftArrow, flags: arrowFlags)
        case .spaceRight: return KeyStroke(keyCode: keyRightArrow, flags: arrowFlags)
        case .showDesktop: return KeyStroke(keyCode: keyF11, flags: .maskSecondaryFn)
        }
    }

    private static func post(_ stroke: KeyStroke) {
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: isDown) else { continue }
            event.flags = stroke.flags
            event.setIntegerValueField(.eventSourceUserData, value: mouseSenseSyntheticEventMarker)
            event.post(tap: .cghidEventTap)
        }
    }
}
