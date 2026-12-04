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
        public var magicMouse: MagicMouseSettings
        public var activeAppBundleID: String?

        public init(
            masterEnabled: Bool,
            scroll: ScrollSettings,
            buttons: ButtonSettings,
            precision: PrecisionSettings,
            magicMouse: MagicMouseSettings = MagicMouseSettings(),
            activeAppBundleID: String? = nil
        ) {
            self.masterEnabled = masterEnabled
            self.scroll = scroll
            self.buttons = buttons
            self.precision = precision
            self.magicMouse = magicMouse
            self.activeAppBundleID = activeAppBundleID
        }

        /// Builds a configuration from persisted settings.
        public init(settings: MouseSettings, activeAppBundleID: String? = nil) {
            self.init(
                masterEnabled: settings.isEnabled,
                scroll: settings.scroll,
                buttons: settings.buttons,
                precision: settings.precision,
                magicMouse: settings.magicMouse,
                activeAppBundleID: activeAppBundleID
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
            if magicMouse.needsEventTap {
                mask |= CGEventMask(1) << CGEventType.leftMouseDown.rawValue
                mask |= CGEventMask(1) << CGEventType.leftMouseUp.rawValue
                mask |= CGEventMask(1) << CGEventType.leftMouseDragged.rawValue
                mask |= CGEventMask(1) << CGEventType.rightMouseDown.rawValue
                mask |= CGEventMask(1) << CGEventType.rightMouseUp.rawValue
                mask |= CGEventMask(1) << CGEventType.rightMouseDragged.rawValue
            }
            return mask
        }
    }

    private enum PrimaryClickSource {
        case left
        case right
    }

    /// Called on the main queue when precision mode toggles.
    public var onPrecisionChanged: ((Bool) -> Void)?
    /// Provides the current Magic Mouse touch finger count synchronously on the tap thread.
    public var activeMagicMouseFingerCountProvider: (() -> Int)?
    /// Notifies MagicMouseTouchMonitor when a physical click occurs so tap/swipe is suppressed.
    public var onMagicMousePhysicalClick: (() -> Void)?
    /// Optional diagnostic callback invoked on main queue with `(rawDelta, smoothDelta)`.
    public var onScrollDiagnostic: ((Double, Double) -> Void)? {
        didSet {
            if let handler = onScrollDiagnostic {
                smoothScroller.setDiagnosticEmitHandler { emitted in
                    DispatchQueue.main.async {
                        handler(0, emitted)
                    }
                }
            } else {
                smoothScroller.setDiagnosticEmitHandler(nil)
            }
        }
    }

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
    private var remappedClickSource: PrimaryClickSource?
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
        smoothScroller.updateDuration(newConfig.scroll.duration)
        let activeException = newConfig.scroll.exception(forBundleID: newConfig.activeAppBundleID)
        if !newConfig.scroll.smoothScrolling
            || activeException?.mode == .bypassAll
            || activeException?.mode == .disableSmooth {
            smoothScroller.stop()
        }
        if !newConfig.precision.isEnabled || !newConfig.masterEnabled {
            setPrecisionActive(false)
        }
        if !newConfig.magicMouse.needsEventTap || !newConfig.masterEnabled {
            remappedClickSource = nil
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
        remappedClickSource = nil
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
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged,
             .rightMouseDown, .rightMouseUp, .rightMouseDragged:
            return handlePrimaryButton(event, type: type)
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

        let exception = cfg.exception(forBundleID: config.activeAppBundleID)
        if exception?.mode == .bypassAll {
            smoothScroller.stop()
            return Unmanaged.passUnretained(event)
        }

        let lineY = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let lineX = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        let reverse = cfg.reverseDirection && exception?.mode != .disableReverse
        let horizontalHeld = Self.isModifierHeld(cfg.horizontalModifier, in: event.flags)
        let dashHeld = Self.isModifierHeld(cfg.dashModifier, in: event.flags)
        let blockSmoothHeld = Self.isModifierHeld(cfg.blockSmoothModifier, in: event.flags)
        let useSmooth = cfg.smoothScrolling && exception?.mode != .disableSmooth && !blockSmoothHeld

        if blockSmoothHeld {
            smoothScroller.stop()
        }

        let dominant = lineY != 0 ? lineY : lineX
        let accel = cfg.wheelAcceleration
            ? accelerationTracker.factor(delta: dominant, strength: cfg.accelerationStrength)
            : 1.0

        let resolved = ScrollMath.resolveScroll(
            lineX: lineX,
            lineY: lineY,
            reverse: reverse,
            speedMultiplier: cfg.speedMultiplier,
            wheelAccelFactor: accel,
            dashActive: dashHeld,
            dashMultiplier: cfg.dashMultiplier,
            horizontalActive: horizontalHeld
        )

        var consumedFlags: CGEventFlags = []
        if horizontalHeld {
            consumedFlags.insert(Self.cgFlag(for: cfg.horizontalModifier))
        }
        if dashHeld {
            consumedFlags.insert(Self.cgFlag(for: cfg.dashModifier))
        }

        if useSmooth {
            let rawDelta = resolved.dy != 0 ? resolved.dy * cfg.stepSize : resolved.dx * cfg.stepSize
            if let diag = onScrollDiagnostic {
                DispatchQueue.main.async {
                    diag(rawDelta, 0)
                }
            }
            smoothScroller.add(
                dx: resolved.dx * cfg.stepSize,
                dy: resolved.dy * cfg.stepSize,
                clearFlags: consumedFlags
            )
            return nil
        }

        rewriteScrollDeltas(event, resolved: resolved, clearFlags: consumedFlags)
        return Unmanaged.passUnretained(event)
    }

    /// Rewrites vertical and horizontal scroll delta fields on a discrete scroll event in place.
    private func rewriteScrollDeltas(_ event: CGEvent, resolved: ResolvedScrollDelta, clearFlags: CGEventFlags) {
        let origLineY = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let origPointY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let origLineX = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        let origPointX = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)

        let ratioY = abs(origLineY) > 1e-6 ? (origPointY / origLineY) : 10.0
        let ratioX = abs(origLineX) > 1e-6 ? (origPointX / origLineX) : ratioY

        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Self.roundedLineDelta(resolved.dy))
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: resolved.dy)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: resolved.dy * ratioY)

        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: Self.roundedLineDelta(resolved.dx))
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: resolved.dx)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: resolved.dx * ratioX)

        if !clearFlags.isEmpty {
            event.flags.subtract(clearFlags)
        }
    }

    private static func roundedLineDelta(_ delta: Double) -> Int64 {
        if delta == 0 {
            return 0
        }
        if abs(delta) < 1.0 {
            return delta > 0 ? 1 : -1
        }
        return Int64(delta.rounded())
    }

    private func handleButton(_ event: CGEvent, isDown: Bool) -> Unmanaged<CGEvent>? {
        if event.getIntegerValueField(.eventSourceUserData) == mouseSenseSyntheticEventMarker {
            return Unmanaged.passUnretained(event)
        }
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

    private func handlePrimaryButton(_ event: CGEvent, type: CGEventType) -> Unmanaged<CGEvent>? {
        if event.getIntegerValueField(.eventSourceUserData) == mouseSenseSyntheticEventMarker {
            return Unmanaged.passUnretained(event)
        }
        let source: PrimaryClickSource = (type == .leftMouseDown || type == .leftMouseUp || type == .leftMouseDragged)
            ? .left
            : .right

        switch type {
        case .leftMouseDown, .rightMouseDown:
            guard config.magicMouse.needsEventTap,
                  (activeMagicMouseFingerCountProvider?() ?? 0) >= 3 else {
                return Unmanaged.passUnretained(event)
            }
            onMagicMousePhysicalClick?()
            remappedClickSource = source
            ButtonActionPerformer.postMiddleButton(type: .otherMouseDown, location: event.location)
            return nil

        case .leftMouseDragged, .rightMouseDragged:
            guard remappedClickSource == source else {
                return Unmanaged.passUnretained(event)
            }
            ButtonActionPerformer.postMiddleButton(type: .otherMouseDragged, location: event.location)
            return nil

        case .leftMouseUp, .rightMouseUp:
            guard remappedClickSource == source else {
                return Unmanaged.passUnretained(event)
            }
            remappedClickSource = nil
            ButtonActionPerformer.postMiddleButton(type: .otherMouseUp, location: event.location)
            return nil

        default:
            return Unmanaged.passUnretained(event)
        }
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

    private static func isModifierHeld(_ key: ScrollModifierKey, in flags: CGEventFlags) -> Bool {
        let mask = cgFlag(for: key)
        return !mask.isEmpty && flags.contains(mask)
    }

    private static func cgFlag(for key: ScrollModifierKey) -> CGEventFlags {
        switch key {
        case .none: return []
        case .shift: return .maskShift
        case .option: return .maskAlternate
        case .control: return .maskControl
        case .command: return .maskCommand
        case .fn: return .maskSecondaryFn
        }
    }
}
