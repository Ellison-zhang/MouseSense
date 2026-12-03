import ApplicationServices
import Foundation

/// Optional CGEventTap-based discrete mouse scroll wheel enhancer (leaves trackpad untouched).
public final class ScrollEventTap {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var settings: ScrollSettings = ScrollSettings()

    public init() {}

    deinit {
        stop()
    }

    public static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        if prompt {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    public var isRunning: Bool {
        eventTap != nil
    }

    /// Starts or updates the scroll event tap. Returns `false` if Accessibility permission is missing.
    @discardableResult
    public func configure(settings: ScrollSettings, masterEnabled: Bool) -> Bool {
        self.settings = settings
        let shouldRun = masterEnabled && settings.isEnabled && (settings.reverseDirection || abs(settings.speedMultiplier - 1.0) > 0.01)
        if !shouldRun {
            stop()
            return true
        }
        if eventTap != nil {
            return true
        }
        guard Self.isAccessibilityTrusted(prompt: false) else {
            return false
        }
        return startTap()
    }

    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            eventTap = nil
        }
    }

    private func startTap() -> Bool {
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let controller = Unmanaged<ScrollEventTap>.fromOpaque(refcon).takeUnretainedValue()

            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = controller.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }

            guard type == .scrollWheel else {
                return Unmanaged.passUnretained(event)
            }

            // Only modify discrete mouse wheel events; keep continuous Trackpad/Magic Mouse touch scrolls native.
            let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous)
            guard isContinuous == 0 else {
                return Unmanaged.passUnretained(event)
            }

            let cfg = controller.settings
            let fixedDelta = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
            let pointDelta = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
            let rawDelta = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))

            let newFixed = ScrollMath.transform(delta: fixedDelta, reverse: cfg.reverseDirection, multiplier: cfg.speedMultiplier)
            let newPoint = ScrollMath.transform(delta: pointDelta, reverse: cfg.reverseDirection, multiplier: cfg.speedMultiplier)
            let newRaw = ScrollMath.transform(delta: rawDelta, reverse: cfg.reverseDirection, multiplier: cfg.speedMultiplier)

            let roundedRaw: Int64
            if newRaw == 0 {
                roundedRaw = 0
            } else if abs(newRaw) < 1.0 {
                roundedRaw = newRaw > 0 ? 1 : -1
            } else {
                roundedRaw = Int64(newRaw.rounded())
            }

            event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: roundedRaw)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: newFixed)
            event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: newPoint)

            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = source
        return true
    }
}
