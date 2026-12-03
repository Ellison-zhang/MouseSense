import AppKit
import Foundation
import IOKit.hid

/// Monitors mouse hot-plug events and macOS wake notifications to re-apply pointer settings.
public final class HIDDeviceMonitor {
    private var hidManager: IOHIDManager?
    private var wakeObserver: NSObjectProtocol?
    private var debounceWorkItem: DispatchWorkItem?
    private let debounceInterval: TimeInterval
    private let onTopologyOrWakeChange: () -> Void

    public init(debounceInterval: TimeInterval = 0.8, onChange: @escaping () -> Void) {
        self.debounceInterval = debounceInterval
        self.onTopologyOrWakeChange = onChange
    }

    deinit {
        stop()
    }

    public func start() {
        stop()

        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let criteria: [[String: Any]] = [
            [
                kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
                kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse
            ],
            [
                kIOHIDDeviceUsagePageKey: kHIDPage_Digitizer,
                kIOHIDDeviceUsageKey: kHIDUsage_Dig_TouchPad
            ]
        ]
        IOHIDManagerSetDeviceMatchingMultiple(manager, criteria as CFArray)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, _ in
            guard let ctx else { return }
            let monitor = Unmanaged<HIDDeviceMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.scheduleNotification()
        }, context)

        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, _ in
            guard let ctx else { return }
            let monitor = Unmanaged<HIDDeviceMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.scheduleNotification()
        }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        self.hidManager = manager

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleNotification()
        }
    }

    public func stop() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil

        if let manager = hidManager {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            hidManager = nil
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    private func scheduleNotification() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.debounceWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.onTopologyOrWakeChange()
            }
            self.debounceWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + self.debounceInterval, execute: item)
        }
    }
}
