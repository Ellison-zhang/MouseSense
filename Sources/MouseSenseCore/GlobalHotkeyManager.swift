import Carbon.HIToolbox
import Foundation

/// Registers a system-wide Carbon shortcut (`⌥⌘M`) without requiring Accessibility permissions.
public final class GlobalHotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?

    public init() {}

    deinit {
        stop()
    }

    @discardableResult
    public func start(onTrigger: @escaping () -> Void) -> Bool {
        stop()
        self.onTrigger = onTrigger

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        let statusHandler = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, refcon -> OSStatus in
                guard let refcon, let event else { return noErr }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if err == noErr && hotKeyID.id == 1 {
                    let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                    manager.onTrigger?()
                }
                return noErr
            },
            1,
            &eventType,
            userInfo,
            &eventHandlerRef
        )

        guard statusHandler == noErr else {
            stop()
            return false
        }

        let hotKeyID = EventHotKeyID(signature: 0x4D534E53, id: 1) // 'MSNS'
        let statusKey = RegisterEventHotKey(
            UInt32(kVK_ANSI_M),
            UInt32(optionKey | cmdKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if statusKey != noErr {
            stop()
            return false
        }
        return true
    }

    public func stop() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        onTrigger = nil
    }
}
