import AppKit
import ApplicationServices
import CIOKitHID
import Foundation

/// Executes `MouseButtonAction`s and synthesizes middle-mouse events.
public enum ButtonActionPerformer {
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
    public static func perform(_ action: MouseButtonAction) {
        switch action {
        case .missionControl:
            if mshid_send_dock_notification("com.apple.expose.awake" as CFString) { return }
        case .appWindows:
            if mshid_send_dock_notification("com.apple.expose.front.awake" as CFString) { return }
        case .showDesktop:
            if mshid_send_dock_notification("com.apple.showdesktop.awake" as CFString) { return }
        default:
            break
        }
        guard let stroke = keyStroke(for: action) else { return }
        post(stroke)
    }

    /// Synthesizes a complete middle-mouse click at the current cursor position.
    public static func postMiddleClick() {
        let location = CGEvent(source: nil)?.location ?? .zero
        postMiddleButton(type: .otherMouseDown, location: location, clickState: 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) {
            postMiddleButton(type: .otherMouseUp, location: location, clickState: 1)
        }
    }

    /// Posts a middle-mouse event (down, dragged, or up) at the given Quartz screen coordinates.
    public static func postMiddleButton(type: CGEventType, location: CGPoint, clickState: Int64 = 1) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(
            mouseEventSource: source,
            mouseType: type,
            mouseCursorPosition: location,
            mouseButton: .center
        ) else { return }
        event.setIntegerValueField(.mouseEventButtonNumber, value: ButtonSettings.middleButton)
        if type == .otherMouseDown || type == .otherMouseUp {
            event.setIntegerValueField(.mouseEventClickState, value: clickState)
        }
        event.setIntegerValueField(.eventSourceUserData, value: mouseSenseSyntheticEventMarker)
        event.post(tap: .cghidEventTap)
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
