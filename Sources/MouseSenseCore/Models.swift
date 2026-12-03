import Foundation

/// UI language preference.
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case zhHans
    case en

    public var id: String { rawValue }
}

/// Common pointer feel shared by app-specific and device-specific override profiles.
public protocol PointerOverride {
    var sensitivity: Double { get }
    var disableAcceleration: Bool { get }
    var acceleration: Double { get }
}

/// Per-application pointer profile overriding global sensitivity and acceleration when active.
public struct AppProfile: Codable, Identifiable, Equatable, Sendable, PointerOverride {
    public var id: String { bundleID }
    public let bundleID: String
    public var appName: String
    public var sensitivity: Double
    public var disableAcceleration: Bool
    public var acceleration: Double

    public init(
        bundleID: String,
        appName: String,
        sensitivity: Double,
        disableAcceleration: Bool,
        acceleration: Double
    ) {
        self.bundleID = bundleID
        self.appName = appName
        self.sensitivity = SensitivityMath.clampSensitivity(sensitivity)
        self.disableAcceleration = disableAcceleration
        self.acceleration = SensitivityMath.clampAcceleration(acceleration)
    }
}

/// Device-specific pointer profile applied while that mouse is the active connected device.
public struct DeviceProfile: Codable, Identifiable, Equatable, Sendable, PointerOverride {
    public var id: String { deviceKey }
    public let deviceKey: String
    public var deviceName: String
    public var sensitivity: Double
    public var disableAcceleration: Bool
    public var acceleration: Double

    public init(
        deviceKey: String,
        deviceName: String,
        sensitivity: Double,
        disableAcceleration: Bool,
        acceleration: Double
    ) {
        self.deviceKey = deviceKey
        self.deviceName = deviceName
        self.sensitivity = SensitivityMath.clampSensitivity(sensitivity)
        self.disableAcceleration = disableAcceleration
        self.acceleration = SensitivityMath.clampAcceleration(acceleration)
    }
}

/// Optional scroll wheel enhancement settings (requires Accessibility permission when enabled).
public struct ScrollSettings: Codable, Equatable, Sendable {
    public static let speedRange: ClosedRange<Double> = 0.5...5.0
    public static let smoothnessRange: ClosedRange<Double> = 0.2...0.9
    public static let accelerationStrengthRange: ClosedRange<Double> = 0.2...3.0

    public var isEnabled: Bool
    public var reverseDirection: Bool
    public var speedMultiplier: Double
    /// Converts discrete wheel notches into eased pixel scrolling.
    public var smoothScrolling: Bool
    /// Fraction of remaining distance kept per animation frame (higher = longer glide).
    public var smoothness: Double
    /// Enlarges scroll distance when the wheel is spun quickly.
    public var wheelAcceleration: Bool
    public var accelerationStrength: Double

    public init(
        isEnabled: Bool = false,
        reverseDirection: Bool = false,
        speedMultiplier: Double = 1.0,
        smoothScrolling: Bool = false,
        smoothness: Double = 0.6,
        wheelAcceleration: Bool = false,
        accelerationStrength: Double = 1.0
    ) {
        self.isEnabled = isEnabled
        self.reverseDirection = reverseDirection
        self.speedMultiplier = ScrollMath.clampMultiplier(speedMultiplier)
        self.smoothScrolling = smoothScrolling
        self.smoothness = ScrollMath.clamp(smoothness, to: Self.smoothnessRange)
        self.wheelAcceleration = wheelAcceleration
        self.accelerationStrength = ScrollMath.clamp(accelerationStrength, to: Self.accelerationStrengthRange)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false,
            reverseDirection: try c.decodeIfPresent(Bool.self, forKey: .reverseDirection) ?? false,
            speedMultiplier: try c.decodeIfPresent(Double.self, forKey: .speedMultiplier) ?? 1.0,
            smoothScrolling: try c.decodeIfPresent(Bool.self, forKey: .smoothScrolling) ?? false,
            smoothness: try c.decodeIfPresent(Double.self, forKey: .smoothness) ?? 0.6,
            wheelAcceleration: try c.decodeIfPresent(Bool.self, forKey: .wheelAcceleration) ?? false,
            accelerationStrength: try c.decodeIfPresent(Double.self, forKey: .accelerationStrength) ?? 1.0
        )
    }

    /// Whether any option actually requires intercepting scroll events.
    public var needsInterception: Bool {
        isEnabled && (reverseDirection || abs(speedMultiplier - 1.0) > 0.01 || smoothScrolling || wheelAcceleration)
    }
}

/// System actions that can be bound to extra mouse buttons.
public enum MouseButtonAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case browserBack
    case browserForward
    case missionControl
    case appWindows
    case spaceLeft
    case spaceRight
    case showDesktop

    public var id: String { rawValue }
}

/// Mapping of middle / back / forward mouse buttons to system actions.
public struct ButtonSettings: Codable, Equatable, Sendable {
    /// CGEvent button numbers: 2 = middle, 3 = back (side), 4 = forward (side).
    public static let middleButton: Int64 = 2
    public static let backButton: Int64 = 3
    public static let forwardButton: Int64 = 4

    public var isEnabled: Bool
    public var middleAction: MouseButtonAction
    public var backAction: MouseButtonAction
    public var forwardAction: MouseButtonAction

    public init(
        isEnabled: Bool = false,
        middleAction: MouseButtonAction = .none,
        backAction: MouseButtonAction = .browserBack,
        forwardAction: MouseButtonAction = .browserForward
    ) {
        self.isEnabled = isEnabled
        self.middleAction = middleAction
        self.backAction = backAction
        self.forwardAction = forwardAction
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false,
            middleAction: try c.decodeIfPresent(MouseButtonAction.self, forKey: .middleAction) ?? .none,
            backAction: try c.decodeIfPresent(MouseButtonAction.self, forKey: .backAction) ?? .browserBack,
            forwardAction: try c.decodeIfPresent(MouseButtonAction.self, forKey: .forwardAction) ?? .browserForward
        )
    }

    /// Returns the bound action for a CGEvent button number (`.none` means pass through).
    public func action(forButtonNumber number: Int64) -> MouseButtonAction {
        guard isEnabled else { return .none }
        switch number {
        case Self.middleButton: return middleAction
        case Self.backButton: return backAction
        case Self.forwardButton: return forwardAction
        default: return .none
        }
    }

    /// Whether at least one button is remapped and interception is required.
    public var needsInterception: Bool {
        isEnabled && [middleAction, backAction, forwardAction].contains { $0 != .none }
    }
}

/// Modifier key that temporarily activates precision (slow pointer) mode while held.
public enum PrecisionModifier: String, Codable, CaseIterable, Identifiable, Sendable {
    case option
    case control
    case shift
    case command
    case fn

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .option: return "⌥"
        case .control: return "⌃"
        case .shift: return "⇧"
        case .command: return "⌘"
        case .fn: return "fn"
        }
    }
}

/// Hold-to-slow precision mode settings (sniping / pixel work).
public struct PrecisionSettings: Codable, Equatable, Sendable {
    public static let scaleRange: ClosedRange<Double> = 0.1...0.9

    public var isEnabled: Bool
    public var modifier: PrecisionModifier
    /// Multiplier applied to the effective sensitivity while the modifier is held.
    public var scale: Double

    public init(isEnabled: Bool = false, modifier: PrecisionModifier = .option, scale: Double = 0.35) {
        self.isEnabled = isEnabled
        self.modifier = modifier
        self.scale = ScrollMath.clamp(scale, to: Self.scaleRange)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false,
            modifier: try c.decodeIfPresent(PrecisionModifier.self, forKey: .modifier) ?? .option,
            scale: try c.decodeIfPresent(Double.self, forKey: .scale) ?? 0.35
        )
    }
}

/// Persisted initial system HID baseline so abnormal quits never corrupt restore defaults.
public struct SystemBaseline: Codable, Equatable, Sendable {
    public var initialAccelerationFixed: Int64
    public var initialLinearScaling: Bool
    public var deviceResolutions: [String: Int64]

    public init(
        initialAccelerationFixed: Int64,
        initialLinearScaling: Bool,
        deviceResolutions: [String: Int64] = [:]
    ) {
        self.initialAccelerationFixed = initialAccelerationFixed
        self.initialLinearScaling = initialLinearScaling
        self.deviceResolutions = deviceResolutions
    }
}

/// Persisted user configuration for mouse sensitivity, acceleration, profiles, and scroll.
public struct MouseSettings: Codable, Equatable, Sendable {
    public static let sensitivityRange: ClosedRange<Double> = 0.10...5.0
    public static let accelerationRange: ClosedRange<Double> = 0.0...10.0

    public var isEnabled: Bool
    public var sensitivity: Double
    public var disableAcceleration: Bool
    public var acceleration: Double
    public var restoreOnQuit: Bool
    public var ignoreCompositeKeyboards: Bool
    public var globalHotkeyEnabled: Bool
    public var language: AppLanguage
    public var appProfiles: [AppProfile]
    public var scroll: ScrollSettings
    public var buttons: ButtonSettings
    public var precision: PrecisionSettings
    public var deviceProfiles: [DeviceProfile]
    public var showBatteryInMenuBar: Bool
    public var lowBatteryAlert: Bool

    public init(
        isEnabled: Bool = true,
        sensitivity: Double = 1.0,
        disableAcceleration: Bool = false,
        acceleration: Double = 3.0,
        restoreOnQuit: Bool = true,
        ignoreCompositeKeyboards: Bool = true,
        globalHotkeyEnabled: Bool = true,
        language: AppLanguage = .system,
        appProfiles: [AppProfile] = [],
        scroll: ScrollSettings = ScrollSettings(),
        buttons: ButtonSettings = ButtonSettings(),
        precision: PrecisionSettings = PrecisionSettings(),
        deviceProfiles: [DeviceProfile] = [],
        showBatteryInMenuBar: Bool = true,
        lowBatteryAlert: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.sensitivity = SensitivityMath.clampSensitivity(sensitivity)
        self.disableAcceleration = disableAcceleration
        self.acceleration = SensitivityMath.clampAcceleration(acceleration)
        self.restoreOnQuit = restoreOnQuit
        self.ignoreCompositeKeyboards = ignoreCompositeKeyboards
        self.globalHotkeyEnabled = globalHotkeyEnabled
        self.language = language
        self.appProfiles = appProfiles
        self.scroll = scroll
        self.buttons = buttons
        self.precision = precision
        self.deviceProfiles = deviceProfiles
        self.showBatteryInMenuBar = showBatteryInMenuBar
        self.lowBatteryAlert = lowBatteryAlert
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        let rawSens = try container.decodeIfPresent(Double.self, forKey: .sensitivity) ?? 1.0
        self.sensitivity = SensitivityMath.clampSensitivity(rawSens)
        self.disableAcceleration = try container.decodeIfPresent(Bool.self, forKey: .disableAcceleration) ?? false
        let rawAccel = try container.decodeIfPresent(Double.self, forKey: .acceleration) ?? 3.0
        self.acceleration = SensitivityMath.clampAcceleration(rawAccel)
        self.restoreOnQuit = try container.decodeIfPresent(Bool.self, forKey: .restoreOnQuit) ?? true
        self.ignoreCompositeKeyboards = try container.decodeIfPresent(Bool.self, forKey: .ignoreCompositeKeyboards) ?? true
        self.globalHotkeyEnabled = try container.decodeIfPresent(Bool.self, forKey: .globalHotkeyEnabled) ?? true
        self.language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        self.appProfiles = try container.decodeIfPresent([AppProfile].self, forKey: .appProfiles) ?? []
        self.scroll = try container.decodeIfPresent(ScrollSettings.self, forKey: .scroll) ?? ScrollSettings()
        self.buttons = try container.decodeIfPresent(ButtonSettings.self, forKey: .buttons) ?? ButtonSettings()
        self.precision = try container.decodeIfPresent(PrecisionSettings.self, forKey: .precision) ?? PrecisionSettings()
        self.deviceProfiles = try container.decodeIfPresent([DeviceProfile].self, forKey: .deviceProfiles) ?? []
        self.showBatteryInMenuBar = try container.decodeIfPresent(Bool.self, forKey: .showBatteryInMenuBar) ?? true
        self.lowBatteryAlert = try container.decodeIfPresent(Bool.self, forKey: .lowBatteryAlert) ?? true
    }

    /// Whether any feature needs the CGEventTap (and therefore Accessibility permission).
    public var needsEventTap: Bool {
        isEnabled && (scroll.needsInterception || buttons.needsInterception || precision.isEnabled)
    }
}

/// Quick presets matching common pointer feel preferences.
public enum MousePreset: String, CaseIterable, Identifiable, Sendable {
    case native
    case windowsLinear
    case fastCurved
    case ultraLinear

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .native: return "原生"
        case .windowsLinear: return "跟手线性"
        case .fastCurved: return "高速灵敏"
        case .ultraLinear: return "极速大屏"
        }
    }

    public var sensitivity: Double {
        switch self {
        case .native: return 1.0
        case .windowsLinear: return 2.0
        case .fastCurved: return 1.5
        case .ultraLinear: return 3.0
        }
    }

    public var disableAcceleration: Bool {
        switch self {
        case .native: return false
        case .windowsLinear: return true
        case .fastCurved: return false
        case .ultraLinear: return true
        }
    }

    public var acceleration: Double {
        switch self {
        case .native: return 1.5
        case .windowsLinear: return 1.5
        case .fastCurved: return 3.5
        case .ultraLinear: return 1.5
        }
    }

    public func matches(_ settings: MouseSettings) -> Bool {
        guard settings.isEnabled else { return false }
        let sensMatch = abs(settings.sensitivity - sensitivity) < 0.01
        let linearMatch = settings.disableAcceleration == disableAcceleration
        if disableAcceleration {
            return sensMatch && linearMatch
        }
        return sensMatch && linearMatch && abs(settings.acceleration - acceleration) < 0.05
    }
}

/// Information about a detected pointing mouse service.
public struct MouseDeviceInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let transport: String
    public let baselineResolutionFixed: Int64
    public let currentResolutionFixed: Int64
    /// Reconnect-stable identity (vendor:product:name); registry IDs change on every reconnect.
    public let stableKey: String

    public init(
        id: String,
        name: String,
        transport: String,
        baselineResolutionFixed: Int64,
        currentResolutionFixed: Int64,
        vendorID: Int? = nil,
        productID: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.transport = transport
        self.baselineResolutionFixed = baselineResolutionFixed
        self.currentResolutionFixed = currentResolutionFixed
        self.stableKey = Self.makeStableKey(vendorID: vendorID, productID: productID, name: name)
    }

    /// Builds the reconnect-stable device key used by `DeviceProfile`.
    public static func makeStableKey(vendorID: Int?, productID: Int?, name: String) -> String {
        "\(vendorID ?? 0):\(productID ?? 0):\(name)"
    }

    public var effectiveSensitivity: Double {
        guard currentResolutionFixed > 0 else { return 1.0 }
        return Double(baselineResolutionFixed) / Double(currentResolutionFixed)
    }
}

/// Result summary after applying mouse settings to the HID subsystem.
public struct ApplyReport: Equatable, Sendable {
    public let appliedDevices: [MouseDeviceInfo]
    public let warnings: [String]
    public let globalApplied: Bool
    public let effectiveLinearAcceleration: Double?

    public init(
        appliedDevices: [MouseDeviceInfo],
        warnings: [String],
        globalApplied: Bool,
        effectiveLinearAcceleration: Double? = nil
    ) {
        self.appliedDevices = appliedDevices
        self.warnings = warnings
        self.globalApplied = globalApplied
        self.effectiveLinearAcceleration = effectiveLinearAcceleration
    }
}

/// Pure fixed-point and sensitivity conversion helpers for IOKit HID properties.
public enum SensitivityMath {
    public static let fixedScale: Double = 65536.0
    public static let minResolutionFixed: Int64 = 50 * 65536
    public static let maxResolutionFixed: Int64 = 16000 * 65536
    public static let maxLinearAcceleration: Double = 10.0

    public static func clampSensitivity(_ value: Double) -> Double {
        min(max(value, MouseSettings.sensitivityRange.lowerBound), MouseSettings.sensitivityRange.upperBound)
    }

    public static func clampAcceleration(_ value: Double) -> Double {
        min(max(value, MouseSettings.accelerationRange.lowerBound), MouseSettings.accelerationRange.upperBound)
    }

    public static func linearAcceleration(baselineAccel: Double, sensitivity: Double) -> Double {
        _ = baselineAccel
        return min(max(1.2 * clampSensitivity(sensitivity), 0.10), maxLinearAcceleration)
    }

    public static func toFixed16_16(_ value: Double) -> Int64 {
        Int64((value * fixedScale).rounded())
    }

    public static func fromFixed16_16(_ fixed: Int64) -> Double {
        Double(fixed) / fixedScale
    }

    /// Computes target `HIDPointerResolution` from the device's original baseline resolution.
    /// Lower HIDPointerResolution produces higher cursor sensitivity.
    public static func targetResolution(baselineFixed: Int64, sensitivity: Double) -> Int64 {
        let clampedSens = clampSensitivity(sensitivity)
        let raw = Int64((Double(baselineFixed) / clampedSens).rounded())
        return min(max(raw, minResolutionFixed), maxResolutionFixed)
    }
}

/// Pure scroll delta math helper.
public enum ScrollMath {
    public static func clampMultiplier(_ value: Double) -> Double {
        min(max(value, ScrollSettings.speedRange.lowerBound), ScrollSettings.speedRange.upperBound)
    }

    public static func transform(delta: Double, reverse: Bool, multiplier: Double) -> Double {
        let sign = reverse ? -1.0 : 1.0
        return delta * sign * clampMultiplier(multiplier)
    }

    /// Clamps a value into a closed range.
    public static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// Wheel acceleration factor: grows with the number of rapid consecutive notches (streak).
    public static func accelerationFactor(streak: Int, strength: Double) -> Double {
        let cappedStreak = Double(min(max(streak, 0), 10))
        return 1.0 + clamp(strength, to: ScrollSettings.accelerationStrengthRange) * cappedStreak * 0.15
    }

    /// One easing frame of smooth scrolling: returns the distance to emit now and what remains.
    /// Remaining distance below half a pixel is flushed entirely so the animation terminates.
    public static func smoothStep(remaining: Double, smoothness: Double) -> (emit: Double, remaining: Double) {
        guard abs(remaining) >= 0.5 else { return (remaining, 0) }
        let keep = clamp(smoothness, to: ScrollSettings.smoothnessRange)
        let emit = remaining * (1.0 - keep)
        return (emit, remaining - emit)
    }

    /// Adds a new wheel impulse to the pending distance; reversing direction cancels leftover glide.
    public static func accumulate(remaining: Double, impulse: Double) -> Double {
        if remaining != 0 && impulse != 0 && (remaining > 0) != (impulse > 0) {
            return impulse
        }
        return remaining + impulse
    }
}
