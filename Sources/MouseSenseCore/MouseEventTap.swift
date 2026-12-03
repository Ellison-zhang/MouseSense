import ApplicationServices
import Foundation

/// Single CGEventTap powering scroll enhancement, smooth scrolling, button remapping and
/// hold-to-slow precision mode. It subscribes only to the event types the current
/// configuration needs and is fully removed when nothing requires interception.
public final class MouseEventTap {
    /// Everything that influences which events are intercepted and how.
    public struct Configuration: Equatable {
        public var masterEnabled: Bool
        public var scroll: ScrollSettings
        public var buttons: ButtonSettings
        public var precision: PrecisionSettings

        public init(masterEnabled: Bool, scroll: ScrollSettings, buttons: ButtonSettings, precision: PrecisionSettings) {
            self.masterEnabled = masterEnabled
            self.scroll = scroll
            self.buttons = buttons
            self.precision = precision
        }

        /// Builds a configuration from persisted settings.
        public init(settings: MouseSettings) {
            self.init(
                masterEnabled: settings.isEnabled,
                scroll: settings.scroll,
                buttons: settings.buttons,
                precision: settings.precision
            )
        }

        /// Minimal event mask for the enabled features (0 = no tap needed).
        var eventMask: CGEventMask {
            guard masterEnabled else { return 0 }
            var mask: CGEventMask = 0
            if scroll.needsInterception {
                mask |= CGEventMask(1) << CGEventType.scrollWheel.rawValue
            }
            if buttons.needsInterception {
                mask |= CGEventMask(1) << CGEventType.otherMouseDown.rawValue
                mask |= CGEventMask(1) << CGEventType.otherMouseUp.rawValue
            }
            if precision.isEnabled {
                mask |= CGEventMask(1) << CGEventType.flagsChanged.rawValue
            }
            return mask
        }
    }

    /// Pixels emitted per wheel line when smooth scrolling converts notches into pixel deltas.
    private static let pixelsPerLine: Double = 40

    /// Called on the main queue when precision mode toggles.
    public var onPrecisionChanged: ((Bool) -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var activeMask: CGEventMask = 0
    private var config = Configuration(
        masterEnabled: false,
        scroll: ScrollSettings(),
        buttons: ButtonSettings(),
        precision: PrecisionSettings()
    )
    private let smoothScroller = SmoothScroller()
    private let accelerationTracker = WheelAccelerationTracker()
    private var swallowedButtons: Set<Int64> = []
    public private(set) var isPrecisionActive = false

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

    /// Starts, updates or stops the tap. Returns `false` if Accessibility permission is missing.
    @discardableResult
    public func configure(_ newConfig: Configuration) -> Bool {
        config = newConfig
        smoothScroller.smoothness = newConfig.scroll.smoothness
        if !newConfig.scroll.smoothScrolling {
            smoothScroller.stop()
        }
        if !newConfig.precision.isEnabled || !newConfig.masterEnabled {
            setPrecisionActive(false)
        }

        let mask = newConfig.eventMask
        if mask == 0 {
            stop()
            return true
        }
        if eventTap != nil && mask == activeMask {
            return true
        }
        stop()
        guard Self.isAccessibilityTrusted(prompt: false) else {
            return false
        }
        return startTap(mask: mask)
    }

    public func stop() {
        smoothScroller.stop()
        swallowedButtons.removeAll()
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        activeMask = 0
    }

    // MARK: - Tap lifecycle

    private func startTap(mask: CGEventMask) -> Bool {
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<MouseEventTap>.fromOpaque(refcon).takeUnretainedValue()
            return tap.handle(type: type, event: event)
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
        eventTap = tap
        runLoopSource = source
        activeMask = mask
        return true
    }

    // MARK: - Event dispatch

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        case .scrollWheel:
            return handleScroll(event)
        case .otherMouseDown, .otherMouseUp:
            return handleButton(event, isDown: type == .otherMouseDown)
        case .flagsChanged:
            handleFlags(event.flags)
            return Unmanaged.passUnretained(event)
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func handleScroll(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let cfg = config.scroll
        guard cfg.needsInterception,
              event.getIntegerValueField(.eventSourceUserData) != mouseSenseSyntheticEventMarker,
              // Only discrete mouse wheel events; continuous Trackpad/Magic Mouse touch scrolls stay native.
              event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else {
            return Unmanaged.passUnretained(event)
        }

        let lineY = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let lineX = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        let dominant = lineY != 0 ? lineY : lineX
        let accel = cfg.wheelAcceleration
            ? accelerationTracker.factor(delta: dominant, strength: cfg.accelerationStrength)
            : 1.0
        let multiplier = cfg.speedMultiplier * accel

        if cfg.smoothScrolling {
            let dy = ScrollMath.transform(delta: lineY, reverse: cfg.reverseDirection, multiplier: 1.0) * multiplier
            let dx = lineX * multiplier
            smoothScroller.add(dx: dx * Self.pixelsPerLine, dy: dy * Self.pixelsPerLine)
            return nil
        }

        rewriteVerticalDeltas(event, reverse: cfg.reverseDirection, multiplier: multiplier)
        return Unmanaged.passUnretained(event)
    }

    /// Scales/reverses the vertical delta fields of a discrete scroll event in place.
    private func rewriteVerticalDeltas(_ event: CGEvent, reverse: Bool, multiplier: Double) {
        let sign = reverse ? -1.0 : 1.0
        let fixedDelta = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) * sign * multiplier
        let pointDelta = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) * sign * multiplier
        let rawDelta = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1)) * sign * multiplier

        let roundedRaw: Int64
        if rawDelta == 0 {
            roundedRaw = 0
        } else if abs(rawDelta) < 1.0 {
            roundedRaw = rawDelta > 0 ? 1 : -1
        } else {
            roundedRaw = Int64(rawDelta.rounded())
        }

        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: roundedRaw)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: fixedDelta)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: pointDelta)
    }

    private func handleButton(_ event: CGEvent, isDown: Bool) -> Unmanaged<CGEvent>? {
        let button = event.getIntegerValueField(.mouseEventButtonNumber)
        if isDown {
            let action = config.buttons.action(forButtonNumber: button)
            guard action != .none else { return Unmanaged.passUnretained(event) }
            swallowedButtons.insert(button)
            ButtonActionPerformer.perform(action)
            return nil
        }
        // Swallow the matching mouse-up so apps never see half a click.
        if swallowedButtons.remove(button) != nil {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleFlags(_ flags: CGEventFlags) {
        guard config.precision.isEnabled else { return }
        setPrecisionActive(flags.contains(Self.flag(for: config.precision.modifier)))
    }

    private func setPrecisionActive(_ active: Bool) {
        guard active != isPrecisionActive else { return }
        isPrecisionActive = active
        let callback = onPrecisionChanged
        // Defer HID writes off the tap callback so input delivery is never delayed.
        DispatchQueue.main.async {
            callback?(active)
        }
    }

    private static func flag(for modifier: PrecisionModifier) -> CGEventFlags {
        switch modifier {
        case .option: return .maskAlternate
        case .control: return .maskControl
        case .shift: return .maskShift
        case .command: return .maskCommand
        case .fn: return .maskSecondaryFn
        }
    }
}
