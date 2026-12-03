import Foundation

/// UI language preference.
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case zhHans
    case en

    public var id: String { rawValue }
}

/// Per-application pointer profile overriding global sensitivity and acceleration when active.
public struct AppProfile: Codable, Identifiable, Equatable, Sendable {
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

/// Optional scroll wheel enhancement settings (requires Accessibility permission when enabled).
public struct ScrollSettings: Codable, Equatable, Sendable {
    public static let speedRange: ClosedRange<Double> = 0.5...5.0

    public var isEnabled: Bool
    public var reverseDirection: Bool
    public var speedMultiplier: Double

    public init(
        isEnabled: Bool = false,
        reverseDirection: Bool = false,
        speedMultiplier: Double = 1.0
    ) {
        self.isEnabled = isEnabled
        self.reverseDirection = reverseDirection
        self.speedMultiplier = ScrollMath.clampMultiplier(speedMultiplier)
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
        scroll: ScrollSettings = ScrollSettings()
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

    public init(
        id: String,
        name: String,
        transport: String,
        baselineResolutionFixed: Int64,
        currentResolutionFixed: Int64
    ) {
        self.id = id
        self.name = name
        self.transport = transport
        self.baselineResolutionFixed = baselineResolutionFixed
        self.currentResolutionFixed = currentResolutionFixed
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
}
