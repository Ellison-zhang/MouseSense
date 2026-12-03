import CIOKitHID
import Foundation

/// Snapshot of an IOKit HID service used for mouse detection and testability.
public struct HIDServiceSnapshot: Equatable, Sendable {
    public let id: String
    public let product: String
    public let transport: String
    public let vendorID: Int?
    public let productID: Int?
    public let primaryUsagePage: Int?
    public let primaryUsage: Int?
    public let deviceUsagePairs: [[String: Int]]
    public let accelerationType: String?
    public let pointerResolutionFixed: Int64?
    public let hasLinearScalingProperty: Bool
    public let hasMouseAccelerationProperty: Bool

    public init(
        id: String,
        product: String,
        transport: String = "",
        vendorID: Int? = nil,
        productID: Int? = nil,
        primaryUsagePage: Int? = nil,
        primaryUsage: Int? = nil,
        deviceUsagePairs: [[String: Int]] = [],
        accelerationType: String? = nil,
        pointerResolutionFixed: Int64? = nil,
        hasLinearScalingProperty: Bool = false,
        hasMouseAccelerationProperty: Bool = false
    ) {
        self.id = id
        self.product = product
        self.transport = transport
        self.vendorID = vendorID
        self.productID = productID
        self.primaryUsagePage = primaryUsagePage
        self.primaryUsage = primaryUsage
        self.deviceUsagePairs = deviceUsagePairs
        self.accelerationType = accelerationType
        self.pointerResolutionFixed = pointerResolutionFixed
        self.hasLinearScalingProperty = hasLinearScalingProperty
        self.hasMouseAccelerationProperty = hasMouseAccelerationProperty
    }
}

/// Abstraction over IOKit HID client & service operations so controller logic can be unit tested.
public protocol HIDBackend {
    func listServices() -> [HIDServiceSnapshot]
    func getGlobalMouseAccelerationFixed() -> Int64?
    func setGlobalMouseAccelerationFixed(_ value: Int64) -> Bool
    func getGlobalLinearScaling() -> Bool?
    func setGlobalLinearScaling(_ enabled: Bool) -> Bool
    func getLegacyMouseAcceleration() -> Double?
    func setLegacyMouseAcceleration(_ value: Double) -> Bool
    func getServicePointerResolution(serviceID: String) -> Int64?
    func setServicePointerResolution(serviceID: String, value: Int64) -> Bool
    func setServiceLinearScaling(serviceID: String, enabled: Bool) -> Bool
    func setServiceMouseAccelerationFixed(serviceID: String, value: Int64) -> Bool
}

/// Live IOKit backend backed by `CIOKitHID`.
public final class IOKitHIDBackend: HIDBackend {
    private let client: MSHIDClientRef?
    /// Service objects from the last `listServices()` call, keyed by identifier, so per-service
    /// writes during one apply pass avoid re-enumerating every HID service (previously O(n²)).
    private var serviceCache: [String: AnyObject] = [:]

    public init() {
        self.client = mshid_client_create()
    }

    deinit {
        mshid_release_ref(client)
    }

    public func listServices() -> [HIDServiceSnapshot] {
        guard let client, let cfArray = mshid_client_copy_services(client) else {
            return []
        }
        let services = cfArray as [AnyObject]
        var cache: [String: AnyObject] = [:]
        let snapshots = services.enumerated().map { index, obj in
            let serviceRef = Unmanaged.passUnretained(obj).toOpaque()
            let snap = snapshot(for: serviceRef, fallbackIndex: index)
            cache[snap.id] = obj
            return snap
        }
        serviceCache = cache
        return snapshots
    }

    public func getGlobalMouseAccelerationFixed() -> Int64? {
        guard let client,
              let num = mshid_client_copy_property(client, "HIDMouseAcceleration" as CFString) as? NSNumber else {
            return nil
        }
        return num.int64Value
    }

    public func setGlobalMouseAccelerationFixed(_ value: Int64) -> Bool {
        guard let client else { return false }
        let num = NSNumber(value: value)
        return mshid_client_set_property(client, "HIDMouseAcceleration" as CFString, num)
    }

    public func getGlobalLinearScaling() -> Bool? {
        guard let client,
              let num = mshid_client_copy_property(client, "HIDUseLinearScalingMouseAcceleration" as CFString) as? NSNumber else {
            return nil
        }
        return num.intValue != 0
    }

    public func setGlobalLinearScaling(_ enabled: Bool) -> Bool {
        guard let client else { return false }
        let num = NSNumber(value: enabled ? 1 : 0)
        return mshid_client_set_property(client, "HIDUseLinearScalingMouseAcceleration" as CFString, num)
    }

    public func getLegacyMouseAcceleration() -> Double? {
        var val: Double = 0
        guard mshid_get_legacy_mouse_acceleration(&val) else { return nil }
        return val
    }

    public func setLegacyMouseAcceleration(_ value: Double) -> Bool {
        mshid_set_legacy_mouse_acceleration(value)
    }

    public func getServicePointerResolution(serviceID: String) -> Int64? {
        withServiceRef(byID: serviceID) { serviceRef in
            guard let num = mshid_service_copy_property(serviceRef, "HIDPointerResolution" as CFString) as? NSNumber else {
                return nil
            }
            return num.int64Value
        } ?? nil
    }

    public func setServicePointerResolution(serviceID: String, value: Int64) -> Bool {
        withServiceRef(byID: serviceID) { serviceRef in
            let num = NSNumber(value: value)
            return mshid_service_set_property(serviceRef, "HIDPointerResolution" as CFString, num)
        } ?? false
    }

    public func setServiceLinearScaling(serviceID: String, enabled: Bool) -> Bool {
        withServiceRef(byID: serviceID) { serviceRef in
            let num = NSNumber(value: enabled ? 1 : 0)
            return mshid_service_set_property(serviceRef, "HIDUseLinearScalingMouseAcceleration" as CFString, num)
        } ?? false
    }

    public func setServiceMouseAccelerationFixed(serviceID: String, value: Int64) -> Bool {
        withServiceRef(byID: serviceID) { serviceRef in
            let num = NSNumber(value: value)
            return mshid_service_set_property(serviceRef, "HIDMouseAcceleration" as CFString, num)
        } ?? false
    }

    // MARK: - Helpers

    private func withServiceRef<T>(byID targetID: String, body: (MSHIDServiceRef) -> T) -> T? {
        if let cached = serviceCache[targetID] {
            return body(UnsafeRawPointer(Unmanaged.passUnretained(cached).toOpaque()))
        }
        guard let client, let cfArray = mshid_client_copy_services(client) else {
            return nil
        }
        let services = cfArray as [AnyObject]
        for (index, obj) in services.enumerated() {
            let serviceRef = UnsafeRawPointer(Unmanaged.passUnretained(obj).toOpaque())
            if serviceIdentifier(for: serviceRef, fallbackIndex: index) == targetID {
                return body(serviceRef)
            }
        }
        return nil
    }

    private func snapshot(for service: MSHIDServiceRef, fallbackIndex: Int) -> HIDServiceSnapshot {
        let product = (mshid_service_copy_property(service, "Product" as CFString) as? String) ?? "Unknown Mouse"
        let transport = (mshid_service_copy_property(service, "Transport" as CFString) as? String) ?? ""
        let vendorID = (mshid_service_copy_property(service, "VendorID" as CFString) as? NSNumber)?.intValue
        let productID = (mshid_service_copy_property(service, "ProductID" as CFString) as? NSNumber)?.intValue
        let primaryUsagePage = (mshid_service_copy_property(service, "PrimaryUsagePage" as CFString) as? NSNumber)?.intValue
        let primaryUsage = (mshid_service_copy_property(service, "PrimaryUsage" as CFString) as? NSNumber)?.intValue
        let accelType = mshid_service_copy_property(service, "HIDPointerAccelerationType" as CFString) as? String
        let resolution = (mshid_service_copy_property(service, "HIDPointerResolution" as CFString) as? NSNumber)?.int64Value
        let hasLinear = mshid_service_copy_property(service, "HIDUseLinearScalingMouseAcceleration" as CFString) != nil
        let hasMouseAccel = mshid_service_copy_property(service, "HIDMouseAcceleration" as CFString) != nil

        var pairs: [[String: Int]] = []
        if let rawPairs = mshid_service_copy_property(service, "DeviceUsagePairs" as CFString) as? [[String: Any]] {
            pairs = rawPairs.compactMap { dict in
                var mapped: [String: Int] = [:]
                if let p = (dict["DeviceUsagePage"] as? NSNumber)?.intValue {
                    mapped["DeviceUsagePage"] = p
                }
                if let u = (dict["DeviceUsage"] as? NSNumber)?.intValue {
                    mapped["DeviceUsage"] = u
                }
                return mapped.isEmpty ? nil : mapped
            }
        }

        let id = serviceIdentifier(for: service, fallbackIndex: fallbackIndex)
        return HIDServiceSnapshot(
            id: id,
            product: product,
            transport: transport,
            vendorID: vendorID,
            productID: productID,
            primaryUsagePage: primaryUsagePage,
            primaryUsage: primaryUsage,
            deviceUsagePairs: pairs,
            accelerationType: accelType,
            pointerResolutionFixed: resolution,
            hasLinearScalingProperty: hasLinear,
            hasMouseAccelerationProperty: hasMouseAccel
        )
    }

    private func serviceIdentifier(for service: MSHIDServiceRef, fallbackIndex: Int) -> String {
        if let regID = mshid_service_get_registry_id(service)?.takeUnretainedValue() as? NSNumber {
            return "reg:\(regID.uint64Value)"
        }
        let vendor = (mshid_service_copy_property(service, "VendorID" as CFString) as? NSNumber)?.intValue ?? 0
        let productID = (mshid_service_copy_property(service, "ProductID" as CFString) as? NSNumber)?.intValue ?? 0
        let product = (mshid_service_copy_property(service, "Product" as CFString) as? String) ?? "unknown"
        return "dev:\(vendor):\(productID):\(product):\(fallbackIndex)"
    }
}

/// Manages detection, baseline preservation, and live application of mouse HID settings.
public final class MouseHIDController {
    private let backend: HIDBackend
    private var deviceBaselines: [String: Int64] = [:]
    public private(set) var initialSystemAccelerationFixed: Int64
    public private(set) var initialLinearScaling: Bool

    public init(backend: HIDBackend = IOKitHIDBackend(), persistedBaseline: SystemBaseline? = nil) {
        self.backend = backend
        if let baseline = persistedBaseline {
            self.initialSystemAccelerationFixed = baseline.initialAccelerationFixed
            self.initialLinearScaling = baseline.initialLinearScaling
            self.deviceBaselines = baseline.deviceResolutions
        } else {
            self.initialSystemAccelerationFixed = backend.getGlobalMouseAccelerationFixed()
                ?? SensitivityMath.toFixed16_16(backend.getLegacyMouseAcceleration() ?? 3.0)
            self.initialLinearScaling = backend.getGlobalLinearScaling() ?? false
        }
    }

    public func exportBaseline() -> SystemBaseline {
        SystemBaseline(
            initialAccelerationFixed: initialSystemAccelerationFixed,
            initialLinearScaling: initialLinearScaling,
            deviceResolutions: deviceBaselines
        )
    }

    public func resetCapturedBaseline() {
        deviceBaselines.removeAll()
        initialSystemAccelerationFixed = backend.getGlobalMouseAccelerationFixed()
            ?? SensitivityMath.toFixed16_16(backend.getLegacyMouseAcceleration() ?? 3.0)
        initialLinearScaling = backend.getGlobalLinearScaling() ?? false
    }

    /// Reads the current system mouse acceleration scalar (e.g. `3.0`).
    public func currentSystemAcceleration() -> Double {
        if let fixed = backend.getGlobalMouseAccelerationFixed() {
            return SensitivityMath.fromFixed16_16(fixed)
        }
        return backend.getLegacyMouseAcceleration() ?? 3.0
    }

    /// Returns whether a service appears to be a composite keyboard exposing a virtual pointer interface.
    public static func isCompositeKeyboard(_ service: HIDServiceSnapshot) -> Bool {
        let name = service.product.lowercased()
        if name.contains("mouse") || name.contains("trackball") {
            return false
        }
        if name.contains("keyboard") || name.contains("keypad") || name.contains("keychron") || name.contains("hhkb") {
            return true
        }
        let tokens = name.split { !$0.isLetter && !$0.isNumber }
        if tokens.contains("kb") {
            return true
        }
        return service.deviceUsagePairs.contains { pair in
            pair["DeviceUsagePage"] == 1 && pair["DeviceUsage"] == 6
        }
    }

    /// Returns whether a service snapshot represents a mouse pointer device (excluding built-in trackpads and optionally composite keyboards).
    public static func isMousePointerService(_ service: HIDServiceSnapshot, ignoreCompositeKeyboards: Bool = true) -> Bool {
        guard service.pointerResolutionFixed != nil else { return false }
        if isExcludedTrackpad(service) {
            return false
        }
        if ignoreCompositeKeyboards && isCompositeKeyboard(service) {
            return false
        }
        if service.primaryUsagePage == 1 && service.primaryUsage == 2 {
            return true
        }
        return service.deviceUsagePairs.contains { pair in
            pair["DeviceUsagePage"] == 1 && pair["DeviceUsage"] == 2
        }
    }

    /// Discovers connected mouse pointer devices and captures their original baseline resolution.
    public func discoverMouseDevices(ignoreCompositeKeyboards: Bool = true) -> [MouseDeviceInfo] {
        let services = backend.listServices().filter {
            Self.isMousePointerService($0, ignoreCompositeKeyboards: ignoreCompositeKeyboards)
        }
        return services.compactMap { service in
            guard let currentRes = service.pointerResolutionFixed else { return nil }
            let baseline = deviceBaselines[service.id] ?? currentRes
            if deviceBaselines[service.id] == nil {
                deviceBaselines[service.id] = currentRes
            }
            return Self.deviceInfo(service, baseline: baseline, current: currentRes)
        }
    }

    /// Builds a `MouseDeviceInfo` for a service with the given baseline and read-back resolution.
    private static func deviceInfo(_ service: HIDServiceSnapshot, baseline: Int64, current: Int64) -> MouseDeviceInfo {
        MouseDeviceInfo(
            id: service.id,
            name: service.product,
            transport: service.transport,
            baselineResolutionFixed: baseline,
            currentResolutionFixed: current,
            vendorID: service.vendorID,
            productID: service.productID
        )
    }

    private static func isExcludedTrackpad(_ service: HIDServiceSnapshot) -> Bool {
        if service.accelerationType == "HIDTrackpadAcceleration" {
            return true
        }
        let name = service.product.lowercased()
        return name.contains("trackpad") && !name.contains("mouse")
    }

    private func writeGlobalAndServiceAcceleration(_ accelDouble: Double, warnings: inout [String]) -> Bool {
        let accelFixed = SensitivityMath.toFixed16_16(accelDouble)
        let accelClientSuccess = backend.setGlobalMouseAccelerationFixed(accelFixed)
        let accelLegacySuccess = backend.setLegacyMouseAcceleration(accelDouble)
        if !accelClientSuccess && !accelLegacySuccess {
            warnings.append("未能写入鼠标加速度参数（HIDMouseAcceleration）。")
        }
        return accelClientSuccess || accelLegacySuccess
    }

    private func applyServiceProperties(
        allServices: [HIDServiceSnapshot],
        linearScaling: Bool,
        mouseAccelerationFixed: Int64
    ) {
        for service in allServices where !Self.isExcludedTrackpad(service) {
            if service.hasLinearScalingProperty {
                _ = backend.setServiceLinearScaling(serviceID: service.id, enabled: linearScaling)
            }
            if service.hasMouseAccelerationProperty {
                _ = backend.setServiceMouseAccelerationFixed(serviceID: service.id, value: mouseAccelerationFixed)
            }
        }
    }

    /// Applies the given settings (optionally overridden by an active app profile) to global mouse acceleration and detected mouse devices.
    @discardableResult
    /// - Parameters:
    ///   - activeAppProfile: App- or device-specific override (app profiles take priority upstream).
    ///   - sensitivityScale: Temporary multiplier, e.g. hold-to-slow precision mode.
    public func apply(
        settings: MouseSettings,
        activeAppProfile: (any PointerOverride)? = nil,
        sensitivityScale: Double = 1.0
    ) -> ApplyReport {
        var warnings: [String] = []
        let allServices = backend.listServices()
        let mouseServices = allServices.filter {
            Self.isMousePointerService($0, ignoreCompositeKeyboards: settings.ignoreCompositeKeyboards)
        }

        // Capture any newly plugged-in mouse baseline before modifying its resolution.
        for service in mouseServices {
            if deviceBaselines[service.id] == nil, let res = service.pointerResolutionFixed {
                deviceBaselines[service.id] = res
            }
        }

        // Restore any previously tracked services that are now filtered out (e.g. newly ignored composite keyboard).
        let activeIDs = Set(mouseServices.map(\.id))
        for (trackedID, baseline) in deviceBaselines where !activeIDs.contains(trackedID) {
            _ = backend.setServicePointerResolution(serviceID: trackedID, value: baseline)
        }

        let effectiveSensitivity = SensitivityMath.clampSensitivity(
            (activeAppProfile?.sensitivity ?? settings.sensitivity) * sensitivityScale
        )
        let effectiveDisableAccel = activeAppProfile?.disableAcceleration ?? settings.disableAcceleration
        let effectiveAccelSetting = activeAppProfile?.acceleration ?? settings.acceleration

        var appliedDevices: [MouseDeviceInfo] = []
        var globalApplied = false
        var effectiveLinearAccel: Double?

        if !settings.isEnabled {
            let linearSuccess = backend.setGlobalLinearScaling(initialLinearScaling)
            let initialAccelDouble = SensitivityMath.fromFixed16_16(initialSystemAccelerationFixed)
            let accelSuccess = writeGlobalAndServiceAcceleration(initialAccelDouble, warnings: &warnings)
            globalApplied = linearSuccess && accelSuccess
            applyServiceProperties(
                allServices: allServices,
                linearScaling: initialLinearScaling,
                mouseAccelerationFixed: initialSystemAccelerationFixed
            )
            for service in mouseServices {
                guard let baseline = deviceBaselines[service.id] ?? service.pointerResolutionFixed else { continue }
                _ = backend.setServicePointerResolution(serviceID: service.id, value: baseline)
                let readback = backend.getServicePointerResolution(serviceID: service.id) ?? baseline
                appliedDevices.append(Self.deviceInfo(service, baseline: baseline, current: readback))
            }
            return ApplyReport(
                appliedDevices: appliedDevices,
                warnings: warnings,
                globalApplied: globalApplied,
                effectiveLinearAcceleration: nil
            )
        }

        let linearSuccess = backend.setGlobalLinearScaling(effectiveDisableAccel)
        if !linearSuccess {
            warnings.append("未能写入线性加速度开关（HIDUseLinearScalingMouseAcceleration）。")
        }

        if effectiveDisableAccel {
            // Linear Mode: scale HIDMouseAcceleration linearly so both Magic Mouse 2 and USB mice respond uniformly
            let baseAccel = SensitivityMath.fromFixed16_16(initialSystemAccelerationFixed)
            let targetLinearAccel = SensitivityMath.linearAcceleration(
                baselineAccel: baseAccel,
                sensitivity: effectiveSensitivity
            )
            effectiveLinearAccel = targetLinearAccel
            let accelFixed = SensitivityMath.toFixed16_16(targetLinearAccel)
            let accelSuccess = writeGlobalAndServiceAcceleration(targetLinearAccel, warnings: &warnings)
            globalApplied = linearSuccess && accelSuccess
            applyServiceProperties(
                allServices: allServices,
                linearScaling: true,
                mouseAccelerationFixed: accelFixed
            )

            // Keep HIDPointerResolution at baseline so devices don't get double-scaled (sensitivity^2)
            for service in mouseServices {
                guard let baseline = deviceBaselines[service.id] ?? service.pointerResolutionFixed else { continue }
                _ = backend.setServicePointerResolution(serviceID: service.id, value: baseline)
                let readback = backend.getServicePointerResolution(serviceID: service.id) ?? baseline
                appliedDevices.append(Self.deviceInfo(service, baseline: baseline, current: readback))
            }
        } else {
            // Curved Mode: try HIDPointerResolution first; fall back to HIDMouseAcceleration if any device locks resolution
            var anyResolutionLocked = mouseServices.isEmpty
            var provisionalDevices: [(service: HIDServiceSnapshot, baseline: Int64, target: Int64, readback: Int64)] = []

            for service in mouseServices {
                guard let baseline = deviceBaselines[service.id] ?? service.pointerResolutionFixed else { continue }
                let targetRes = SensitivityMath.targetResolution(baselineFixed: baseline, sensitivity: effectiveSensitivity)
                let setOk = backend.setServicePointerResolution(serviceID: service.id, value: targetRes)
                let readback = backend.getServicePointerResolution(serviceID: service.id) ?? baseline
                if !setOk || (targetRes != baseline && abs(readback - targetRes) > 1024) {
                    anyResolutionLocked = true
                }
                provisionalDevices.append((service, baseline, targetRes, readback))
            }

            let targetAccel: Double
            if anyResolutionLocked {
                // Restore any writable devices to baseline so they don't get double-scaled
                for item in provisionalDevices {
                    _ = backend.setServicePointerResolution(serviceID: item.service.id, value: item.baseline)
                    let readback = backend.getServicePointerResolution(serviceID: item.service.id) ?? item.baseline
                    appliedDevices.append(Self.deviceInfo(item.service, baseline: item.baseline, current: readback))
                }
                let clampedAccel = SensitivityMath.clampAcceleration(effectiveAccelSetting)
                let clampedSens = SensitivityMath.clampSensitivity(effectiveSensitivity)
                targetAccel = min(max(clampedAccel * clampedSens, 0.0), SensitivityMath.maxLinearAcceleration)
            } else {
                for item in provisionalDevices {
                    appliedDevices.append(Self.deviceInfo(item.service, baseline: item.baseline, current: item.readback))
                }
                targetAccel = SensitivityMath.clampAcceleration(effectiveAccelSetting)
            }

            let accelFixed = SensitivityMath.toFixed16_16(targetAccel)
            let accelSuccess = writeGlobalAndServiceAcceleration(targetAccel, warnings: &warnings)
            globalApplied = linearSuccess && accelSuccess
            applyServiceProperties(
                allServices: allServices,
                linearScaling: false,
                mouseAccelerationFixed: accelFixed
            )
        }

        return ApplyReport(
            appliedDevices: appliedDevices,
            warnings: warnings,
            globalApplied: globalApplied,
            effectiveLinearAcceleration: effectiveLinearAccel
        )
    }

    /// Restores every touched device and global property back to the initial system defaults.
    @discardableResult
    public func restoreSystemDefaults() -> ApplyReport {
        var disabledSettings = MouseSettings(
            isEnabled: false,
            sensitivity: 1.0,
            disableAcceleration: initialLinearScaling,
            acceleration: SensitivityMath.clampAcceleration(
                SensitivityMath.fromFixed16_16(initialSystemAccelerationFixed)
            ),
            restoreOnQuit: true
        )
        disabledSettings.isEnabled = false
        return apply(settings: disabledSettings)
    }
}
