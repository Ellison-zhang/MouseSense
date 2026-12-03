import Foundation
import MouseSenseCore

private var failures = 0

private func expect(_ condition: @autoclosure () -> Bool, _ message: String, file: String = #fileID, line: Int = #line) {
    if !condition() {
        fputs("❌ FAIL [\(file):\(line)] \(message)\n", stderr)
        failures += 1
    }
}

final class MockHIDBackend: HIDBackend {
    var services: [HIDServiceSnapshot]
    var globalAccelFixed: Int64
    var globalLinearScaling: Bool
    var legacyMouseAccel: Double
    var resolutionsByID: [String: Int64] = [:]
    var serviceLinearByID: [String: Bool] = [:]
    var serviceAccelByID: [String: Int64] = [:]
    var failSetResolutionIDs: Set<String> = []
    var lockedResolutionIDs: Set<String> = []

    init(
        services: [HIDServiceSnapshot],
        globalAccelFixed: Int64 = 196608, // 3.0
        globalLinearScaling: Bool = false,
        legacyMouseAccel: Double = 3.0
    ) {
        self.services = services
        self.globalAccelFixed = globalAccelFixed
        self.globalLinearScaling = globalLinearScaling
        self.legacyMouseAccel = legacyMouseAccel
        for svc in services {
            if let res = svc.pointerResolutionFixed {
                resolutionsByID[svc.id] = res
            }
        }
    }

    func listServices() -> [HIDServiceSnapshot] {
        services.map { svc in
            HIDServiceSnapshot(
                id: svc.id,
                product: svc.product,
                transport: svc.transport,
                vendorID: svc.vendorID,
                productID: svc.productID,
                primaryUsagePage: svc.primaryUsagePage,
                primaryUsage: svc.primaryUsage,
                deviceUsagePairs: svc.deviceUsagePairs,
                accelerationType: svc.accelerationType,
                pointerResolutionFixed: resolutionsByID[svc.id] ?? svc.pointerResolutionFixed,
                hasLinearScalingProperty: svc.hasLinearScalingProperty,
                hasMouseAccelerationProperty: svc.hasMouseAccelerationProperty
            )
        }
    }

    func getGlobalMouseAccelerationFixed() -> Int64? { globalAccelFixed }
    func setGlobalMouseAccelerationFixed(_ value: Int64) -> Bool {
        globalAccelFixed = value
        return true
    }

    func getGlobalLinearScaling() -> Bool? { globalLinearScaling }
    func setGlobalLinearScaling(_ enabled: Bool) -> Bool {
        globalLinearScaling = enabled
        return true
    }

    func getLegacyMouseAcceleration() -> Double? { legacyMouseAccel }
    func setLegacyMouseAcceleration(_ value: Double) -> Bool {
        legacyMouseAccel = value
        return true
    }

    func getServicePointerResolution(serviceID: String) -> Int64? {
        resolutionsByID[serviceID]
    }

    func setServicePointerResolution(serviceID: String, value: Int64) -> Bool {
        if failSetResolutionIDs.contains(serviceID) { return false }
        if lockedResolutionIDs.contains(serviceID) { return true }
        resolutionsByID[serviceID] = value
        return true
    }

    func setServiceLinearScaling(serviceID: String, enabled: Bool) -> Bool {
        serviceLinearByID[serviceID] = enabled
        return true
    }

    func setServiceMouseAccelerationFixed(serviceID: String, value: Int64) -> Bool {
        serviceAccelByID[serviceID] = value
        return true
    }
}

func testSensitivityMathNoDrift() {
    expect(SensitivityMath.toFixed16_16(3.0) == 196608, "3.0 in fixed 16.16 should equal 196608")
    expect(SensitivityMath.fromFixed16_16(196608) == 3.0, "196608 from fixed 16.16 should equal 3.0")

    let baseline: Int64 = 104_595_456 // 1596 * 65536
    let twoX = SensitivityMath.targetResolution(baselineFixed: baseline, sensitivity: 2.0)
    expect(twoX == baseline / 2, "2.0x sensitivity should halve HIDPointerResolution")

    let again = SensitivityMath.targetResolution(baselineFixed: baseline, sensitivity: 2.0)
    expect(again == twoX, "Repeated resolution calculation from baseline should not drift")

    let oneX = SensitivityMath.targetResolution(baselineFixed: baseline, sensitivity: 1.0)
    expect(oneX == baseline, "1.0x sensitivity should preserve baseline resolution")

    let superLow = SensitivityMath.targetResolution(baselineFixed: 100 * 65536, sensitivity: 5.0)
    expect(superLow == SensitivityMath.minResolutionFixed, "Should clamp to minimum resolution bound")
    print("✅ testSensitivityMathNoDrift")
}

func testDeviceDetectionAndBaselineRestoration() {
    let trackpad = HIDServiceSnapshot(
        id: "reg:1",
        product: "Apple Internal Keyboard / Trackpad",
        transport: "SPI",
        primaryUsagePage: 13,
        primaryUsage: 12,
        deviceUsagePairs: [["DeviceUsagePage": 1, "DeviceUsage": 2]],
        accelerationType: "HIDTrackpadAcceleration",
        pointerResolutionFixed: 26_214_400
    )
    let magicMouse = HIDServiceSnapshot(
        id: "reg:2",
        product: "Magic Mouse 2",
        transport: "Bluetooth",
        primaryUsagePage: 13,
        primaryUsage: 12,
        deviceUsagePairs: [["DeviceUsagePage": 1, "DeviceUsage": 2]],
        accelerationType: nil,
        pointerResolutionFixed: 104_595_456
    )
    let standardMouse = HIDServiceSnapshot(
        id: "reg:3",
        product: "USB Gaming Mouse",
        transport: "USB",
        primaryUsagePage: 1,
        primaryUsage: 2,
        deviceUsagePairs: [],
        accelerationType: "HIDMouseAcceleration",
        pointerResolutionFixed: 65_536_000
    )

    let backend = MockHIDBackend(services: [trackpad, magicMouse, standardMouse])
    let controller = MouseHIDController(backend: backend)

    let discovered = controller.discoverMouseDevices()
    expect(discovered.map(\.id) == ["reg:2", "reg:3"], "Should detect Magic Mouse 2 and USB Mouse while excluding Trackpad")

    let highLinearSettings = MouseSettings(
        isEnabled: true,
        sensitivity: 2.0,
        disableAcceleration: true,
        acceleration: 6.5,
        restoreOnQuit: true
    )
    let report1 = controller.apply(settings: highLinearSettings)
    expect(report1.warnings.isEmpty, "Apply should succeed with no warnings")
    expect(report1.globalApplied, "Global settings should be applied")
    expect(backend.resolutionsByID["reg:1"] == 26_214_400, "Built-in trackpad resolution must stay untouched")
    expect(backend.resolutionsByID["reg:2"] == 104_595_456, "Linear mode keeps baseline HIDPointerResolution")
    expect(backend.resolutionsByID["reg:3"] == 65_536_000, "Linear mode keeps baseline HIDPointerResolution")
    expect(backend.globalLinearScaling == true, "Linear scaling should be enabled")
    expect(backend.globalAccelFixed == SensitivityMath.toFixed16_16(2.4), "2.0x linear mode should scale HIDMouseAcceleration to 2.4")
    expect(report1.effectiveLinearAcceleration == 2.4, "Report should carry effective linear acceleration 2.4")

    let curvedFast = MouseSettings(
        isEnabled: true,
        sensitivity: 2.0,
        disableAcceleration: false,
        acceleration: 6.5,
        restoreOnQuit: true
    )
    controller.apply(settings: curvedFast)
    expect(backend.globalLinearScaling == false, "Linear scaling should turn off when acceleration is enabled")
    expect(backend.resolutionsByID["reg:2"] == 104_595_456 / 2, "Curved mode halves writable Magic Mouse resolution at 2.0x")
    expect(backend.resolutionsByID["reg:3"] == 65_536_000 / 2, "Curved mode halves writable USB Mouse resolution at 2.0x")
    expect(backend.globalAccelFixed == SensitivityMath.toFixed16_16(6.5), "Acceleration > 3.0 should be written in fixed-point")
    expect(backend.legacyMouseAccel == 6.5, "Legacy acceleration should mirror > 3.0 value")

    controller.restoreSystemDefaults()
    expect(backend.resolutionsByID["reg:2"] == 104_595_456, "Magic Mouse 2 should restore to baseline")
    expect(backend.resolutionsByID["reg:3"] == 65_536_000, "USB Mouse should restore to baseline")
    expect(backend.globalAccelFixed == 196608, "Global acceleration should restore to initial 3.0")
    expect(backend.globalLinearScaling == false, "Linear scaling should restore to initial false")
    print("✅ testDeviceDetectionAndBaselineRestoration")
}

func testMagicMouseLockedResolutionFallback() {
    let magicMouseTouch = HIDServiceSnapshot(
        id: "reg:2",
        product: "Magic Mouse 2",
        transport: "Bluetooth",
        primaryUsagePage: 13,
        primaryUsage: 12,
        deviceUsagePairs: [["DeviceUsagePage": 1, "DeviceUsage": 2]],
        pointerResolutionFixed: 104_595_456
    )
    let magicMouseVendor = HIDServiceSnapshot(
        id: "reg:20",
        product: "Magic Mouse 2",
        transport: "Bluetooth",
        primaryUsagePage: 65280,
        primaryUsage: 11,
        hasLinearScalingProperty: true,
        hasMouseAccelerationProperty: true
    )
    let trackpadVendor = HIDServiceSnapshot(
        id: "reg:99",
        product: "Apple Internal Keyboard / Trackpad",
        transport: "SPI",
        primaryUsagePage: 65280,
        primaryUsage: 11,
        hasLinearScalingProperty: true,
        hasMouseAccelerationProperty: true
    )

    let backend = MockHIDBackend(services: [magicMouseTouch, magicMouseVendor, trackpadVendor])
    backend.lockedResolutionIDs.insert("reg:2")
    let controller = MouseHIDController(backend: backend)

    let linearReport = controller.apply(
        settings: MouseSettings(isEnabled: true, sensitivity: 2.0, disableAcceleration: true, acceleration: 1.5)
    )
    expect(linearReport.warnings.isEmpty, "Locked Magic Mouse 2 in linear mode should produce zero warnings")
    expect(backend.globalLinearScaling == true, "Global linear scaling should be enabled")
    expect(backend.globalAccelFixed == SensitivityMath.toFixed16_16(2.4), "Global HIDMouseAcceleration should be 2.4 * 65536")
    expect(backend.serviceAccelByID["reg:20"] == SensitivityMath.toFixed16_16(2.4), "Magic Mouse vendor service should receive 2.4 * 65536")
    expect(backend.serviceLinearByID["reg:20"] == true, "Magic Mouse vendor service should receive linear=true")
    expect(backend.serviceAccelByID["reg:99"] == nil, "Trackpad vendor service must remain untouched")

    let curvedReport = controller.apply(
        settings: MouseSettings(isEnabled: true, sensitivity: 2.0, disableAcceleration: false, acceleration: 3.0)
    )
    expect(curvedReport.warnings.isEmpty, "Locked Magic Mouse 2 curved fallback should produce zero warnings")
    expect(backend.globalLinearScaling == false, "Linear scaling should turn off in curved mode")
    expect(backend.globalAccelFixed == SensitivityMath.toFixed16_16(6.0), "Fallback curved mode should write 6.0 * 65536")
    expect(backend.serviceAccelByID["reg:20"] == SensitivityMath.toFixed16_16(6.0), "Magic Mouse vendor service should receive fallback 6.0 * 65536")

    controller.restoreSystemDefaults()
    expect(backend.globalAccelFixed == 196608, "Global acceleration should restore to 196608")
    expect(backend.serviceAccelByID["reg:20"] == 196608, "Magic Mouse vendor service should restore to 196608")
    expect(backend.serviceLinearByID["reg:20"] == false, "Magic Mouse vendor service linear should restore to false")
    print("✅ testMagicMouseLockedResolutionFallback")
}

func testCompositeKeyboardFiltering() {
    let gamingKB = HIDServiceSnapshot(
        id: "reg:10",
        product: "Gaming KB ",
        transport: "USB",
        primaryUsagePage: 1,
        primaryUsage: 2,
        deviceUsagePairs: [["DeviceUsagePage": 1, "DeviceUsage": 2]],
        pointerResolutionFixed: 26_214_400
    )
    let magicMouse = HIDServiceSnapshot(
        id: "reg:11",
        product: "Magic Mouse 2",
        transport: "Bluetooth",
        primaryUsagePage: 13,
        primaryUsage: 12,
        deviceUsagePairs: [["DeviceUsagePage": 1, "DeviceUsage": 2]],
        pointerResolutionFixed: 104_595_456
    )

    let backend = MockHIDBackend(services: [gamingKB, magicMouse])
    let controller = MouseHIDController(backend: backend)

    let filtered = controller.discoverMouseDevices(ignoreCompositeKeyboards: true)
    expect(filtered.map(\.id) == ["reg:11"], "Gaming KB should be excluded when ignoreCompositeKeyboards=true")

    let unfiltered = controller.discoverMouseDevices(ignoreCompositeKeyboards: false)
    expect(unfiltered.map(\.id) == ["reg:10", "reg:11"], "Gaming KB should be included when ignoreCompositeKeyboards=false")
    print("✅ testCompositeKeyboardFiltering")
}

func testPersistedBaselineAndAppProfileOverride() {
    let suiteName = "com.mousesense.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = SettingsStore(userDefaults: defaults)
    let originalBaseline = SystemBaseline(
        initialAccelerationFixed: 196608, // 3.0
        initialLinearScaling: false,
        deviceResolutions: ["reg:2": 104_595_456]
    )
    store.saveBaseline(originalBaseline)

    // Simulate dirty state left behind after a crash / SIGKILL
    let dirtyBackend = MockHIDBackend(
        services: [
            HIDServiceSnapshot(
                id: "reg:2",
                product: "Magic Mouse 2",
                transport: "Bluetooth",
                primaryUsagePage: 13,
                primaryUsage: 12,
                deviceUsagePairs: [["DeviceUsagePage": 1, "DeviceUsage": 2]],
                pointerResolutionFixed: 52_297_728
            )
        ],
        globalAccelFixed: 393216, // dirty 6.0
        globalLinearScaling: true,
        legacyMouseAccel: 6.0
    )

    let loadedBaseline = store.loadBaseline()
    let controller = MouseHIDController(backend: dirtyBackend, persistedBaseline: loadedBaseline)

    let settings = MouseSettings(isEnabled: true, sensitivity: 2.0, disableAcceleration: true, acceleration: 1.5)
    let figmaProfile = AppProfile(
        bundleID: "com.figma.Desktop",
        appName: "Figma",
        sensitivity: 0.75,
        disableAcceleration: false,
        acceleration: 2.0
    )

    controller.apply(settings: settings, activeAppProfile: figmaProfile)
    expect(dirtyBackend.globalLinearScaling == false, "Per-app profile should override disableAcceleration to false")
    expect(dirtyBackend.globalAccelFixed == SensitivityMath.toFixed16_16(2.0), "Per-app profile should override acceleration to 2.0")

    controller.apply(settings: settings, activeAppProfile: nil)
    expect(dirtyBackend.globalLinearScaling == true, "Returning to global settings should restore linear=true")
    expect(dirtyBackend.globalAccelFixed == SensitivityMath.toFixed16_16(2.4), "Returning to global settings should apply 2.0x linear")

    controller.restoreSystemDefaults()
    expect(dirtyBackend.globalAccelFixed == 196608, "Restore must revert to persisted 3.0 baseline despite dirty launch")
    expect(dirtyBackend.globalLinearScaling == false, "Restore must revert to persisted linear=false")
    expect(dirtyBackend.resolutionsByID["reg:2"] == 104_595_456, "Restore must revert to persisted device resolution")
    print("✅ testPersistedBaselineAndAppProfileOverride")
}

func testBackwardCompatibleDecodingAndScrollMath() {
    let v1Json = #"{"restoreOnQuit":true,"sensitivity":2,"acceleration":1.5,"isEnabled":true,"disableAcceleration":true}"#
    let decoded = try? JSONDecoder().decode(MouseSettings.self, from: Data(v1Json.utf8))
    expect(decoded != nil, "v1.0 JSON must decode cleanly into v1.1 MouseSettings")
    expect(decoded?.sensitivity == 2.0, "v1.0 sensitivity preserved")
    expect(decoded?.ignoreCompositeKeyboards == true, "Default ignoreCompositeKeyboards should be true")
    expect(decoded?.globalHotkeyEnabled == true, "Default globalHotkeyEnabled should be true")
    expect(decoded?.scroll.isEnabled == false, "Default scroll enhancer should be disabled")

    expect(ScrollMath.transform(delta: 4.0, reverse: true, multiplier: 2.5) == -10.0, "Reverse + 2.5x scroll math")
    expect(ScrollMath.transform(delta: 2.0, reverse: false, multiplier: 9.0) == 10.0, "Scroll multiplier should clamp to 5.0")
    print("✅ testBackwardCompatibleDecodingAndScrollMath")
}

func testSettingsStoreRoundTrip() {
    let suiteName = "com.mousesense.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = SettingsStore(userDefaults: defaults)
    expect(store.hasSavedSettings() == false, "New store should not have saved settings")
    expect(store.load() == nil, "New store should return nil")

    let expected = MouseSettings(
        isEnabled: true,
        sensitivity: 2.25,
        disableAcceleration: true,
        acceleration: 4.5,
        restoreOnQuit: false,
        ignoreCompositeKeyboards: true,
        globalHotkeyEnabled: false,
        language: .en,
        appProfiles: [AppProfile(bundleID: "com.apple.Safari", appName: "Safari", sensitivity: 1.5, disableAcceleration: true, acceleration: 1.5)],
        scroll: ScrollSettings(isEnabled: true, reverseDirection: true, speedMultiplier: 2.0)
    )
    store.save(expected)
    expect(store.hasSavedSettings() == true, "Store should report saved settings")
    expect(store.load() == expected, "Loaded settings should match saved settings")

    store.reset()
    expect(store.hasSavedSettings() == false, "Reset should clear saved settings")
    print("✅ testSettingsStoreRoundTrip")
}

func testLaunchAgentLifecycle() {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("mousesense-launchagent-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let manager = LaunchAgentManager(
        launchAgentsDirectory: tempDir,
        executablePathProvider: { "/Applications/MouseSense.app/Contents/MacOS/MouseSense" }
    )

    expect(manager.isEnabled() == false, "LaunchAgent should initially be disabled")
    do {
        let enabledResult = try manager.setEnabled(true)
        expect(enabledResult == true, "setEnabled(true) should succeed")
        expect(manager.isEnabled() == true, "LaunchAgent plist should exist after enabling")

        let plistData = try Data(contentsOf: manager.plistURL)
        let dict = try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        expect(dict?["Label"] as? String == LaunchAgentManager.bundleLabel, "Plist label should match")
        expect(dict?["RunAtLoad"] as? Bool == true, "RunAtLoad should be true")

        let disabledResult = try manager.setEnabled(false)
        expect(disabledResult == true, "setEnabled(false) should succeed")
        expect(manager.isEnabled() == false, "LaunchAgent plist should be removed after disabling")
    } catch {
        expect(false, "LaunchAgent test threw error: \(error)")
    }
    print("✅ testLaunchAgentLifecycle")
}

func verifyLiveHID() {
    let backend = IOKitHIDBackend()
    let controller = MouseHIDController(backend: backend)

    let initialAccelFixed = backend.getGlobalMouseAccelerationFixed()
    let initialLinear = backend.getGlobalLinearScaling()
    let initialDevices = controller.discoverMouseDevices(ignoreCompositeKeyboards: true)

    print("Initial HIDMouseAcceleration fixed: \(String(describing: initialAccelFixed))")
    print("Initial HIDUseLinearScalingMouseAcceleration: \(String(describing: initialLinear))")
    print("Discovered filtered mouse devices (\(initialDevices.count)):")
    for dev in initialDevices {
        print("  - \(dev.name) [\(dev.transport)] id=\(dev.id) baseline=\(dev.baselineResolutionFixed)")
    }

    expect(!initialDevices.isEmpty, "Expected at least 1 connected mouse pointer device")
    let targetDev = initialDevices.first

    defer {
        let restored = controller.restoreSystemDefaults()
        let restoredAccel = backend.getGlobalMouseAccelerationFixed()
        let restoredLinear = backend.getGlobalLinearScaling()
        print("Restored HIDMouseAcceleration fixed: \(String(describing: restoredAccel))")
        print("Restored HIDUseLinearScalingMouseAcceleration: \(String(describing: restoredLinear))")
        for dev in restored.appliedDevices {
            print("  - Restored \(dev.name): \(dev.currentResolutionFixed) (baseline \(dev.baselineResolutionFixed))")
        }
    }

    let testA = MouseSettings(
        isEnabled: true,
        sensitivity: 2.0,
        disableAcceleration: true,
        acceleration: 1.5,
        restoreOnQuit: true
    )
    let reportA = controller.apply(settings: testA)
    print("Report A warnings: \(reportA.warnings), effectiveLinearAcceleration: \(String(describing: reportA.effectiveLinearAcceleration))")
    expect(reportA.warnings.isEmpty, "Live HID apply A should have no warnings: \(reportA.warnings)")
    expect(backend.getGlobalLinearScaling() == true, "HIDUseLinearScalingMouseAcceleration should read back true")
    let readLinearAccel = backend.getGlobalMouseAccelerationFixed()
    print("Readback linear HIDMouseAcceleration fixed for 2.0x: \(String(describing: readLinearAccel)) (expected \(SensitivityMath.toFixed16_16(2.4)))")
    expect(readLinearAccel == SensitivityMath.toFixed16_16(2.4), "Linear 2.0x should read back HIDMouseAcceleration = 157286")
    if let magicDev = initialDevices.first(where: { $0.name.localizedCaseInsensitiveContains("Magic Mouse") }) ?? targetDev {
        let actualRes = backend.getServicePointerResolution(serviceID: magicDev.id)
        print("Device \(magicDev.name) readback=\(String(describing: actualRes)) (baseline=\(magicDev.baselineResolutionFixed))")
    }

    let testB = MouseSettings(
        isEnabled: true,
        sensitivity: 1.0,
        disableAcceleration: false,
        acceleration: 4.0,
        restoreOnQuit: true
    )
    let reportB = controller.apply(settings: testB)
    print("Report B warnings: \(reportB.warnings)")
    expect(reportB.warnings.isEmpty, "Live HID apply B should have no warnings: \(reportB.warnings)")
    expect(backend.getGlobalLinearScaling() == false, "HIDUseLinearScalingMouseAcceleration should read back false")
    let readAccel = backend.getGlobalMouseAccelerationFixed()
    print("Readback HIDMouseAcceleration fixed for 4.0: \(String(describing: readAccel)) (expected \(SensitivityMath.toFixed16_16(4.0)))")
    expect(readAccel == SensitivityMath.toFixed16_16(4.0), "HIDMouseAcceleration should read back 4.0 fixed-point")
}


func testV12FeaturesModelsAndMath() {
    // v1.1 JSON (no buttons / precision / device profiles / new scroll keys) must still decode.
    let v11Json = #"{"sensitivity":1.5,"scroll":{"isEnabled":true,"reverseDirection":true,"speedMultiplier":2}}"#
    let decoded = try? JSONDecoder().decode(MouseSettings.self, from: Data(v11Json.utf8))
    expect(decoded != nil, "v1.1 JSON must decode into v1.2 MouseSettings")
    expect(decoded?.scroll.speedMultiplier == 2.0, "v1.1 scroll multiplier preserved")
    expect(decoded?.scroll.smoothScrolling == false, "Smooth scrolling defaults off")
    expect(decoded?.buttons.isEnabled == false, "Button mapping defaults off")
    expect(decoded?.precision.scale == 0.35, "Precision scale default 0.35")
    expect(decoded?.deviceProfiles.isEmpty == true, "No device profiles by default")
    expect(decoded?.showBatteryInMenuBar == true, "Battery display defaults on")

    // Round trip of new fields.
    var settings = MouseSettings()
    settings.buttons = ButtonSettings(isEnabled: true, middleAction: .missionControl)
    settings.precision = PrecisionSettings(isEnabled: true, modifier: .fn, scale: 0.05)
    settings.deviceProfiles = [DeviceProfile(deviceKey: "76:617:Magic Mouse 2", deviceName: "Magic Mouse 2", sensitivity: 9, disableAcceleration: true, acceleration: 1)]
    let data = try! JSONEncoder().encode(settings)
    let back = try! JSONDecoder().decode(MouseSettings.self, from: data)
    expect(back == settings, "v1.2 settings round trip")
    expect(back.precision.scale == 0.1, "Precision scale clamps to 0.1")
    expect(back.deviceProfiles.first?.sensitivity == 5.0, "Device profile sensitivity clamps")

    // Button mapping lookup.
    let buttons = ButtonSettings(isEnabled: true, middleAction: .none, backAction: .spaceLeft, forwardAction: .browserForward)
    expect(buttons.action(forButtonNumber: 3) == .spaceLeft, "Back button maps to configured action")
    expect(buttons.action(forButtonNumber: 2) == .none, "Middle passes through")
    expect(buttons.action(forButtonNumber: 0) == .none, "Left click never remapped")
    expect(ButtonSettings(isEnabled: false).action(forButtonNumber: 3) == .none, "Disabled mapping passes through")
    expect(ButtonSettings(isEnabled: true, middleAction: .none, backAction: .none, forwardAction: .none).needsInterception == false, "All-none mapping needs no tap")

    // Event tap requirement.
    var tapSettings = MouseSettings()
    expect(tapSettings.needsEventTap == false, "Defaults need no event tap")
    tapSettings.precision.isEnabled = true
    expect(tapSettings.needsEventTap == true, "Precision mode needs the event tap")
    tapSettings.isEnabled = false
    expect(tapSettings.needsEventTap == false, "Paused app needs no event tap")
    expect(ScrollSettings(isEnabled: true, smoothScrolling: true).needsInterception, "Smooth scrolling alone needs interception")

    // Scroll math.
    expect(ScrollMath.accelerationFactor(streak: 0, strength: 1.0) == 1.0, "No streak, no acceleration")
    expect(abs(ScrollMath.accelerationFactor(streak: 50, strength: 1.0) - 2.5) < 1e-9, "Streak caps at 10")
    let step = ScrollMath.smoothStep(remaining: 100, smoothness: 0.6)
    expect(abs(step.emit - 40) < 1e-9 && abs(step.remaining - 60) < 1e-9, "Smooth step emits (1 - smoothness)")
    expect(ScrollMath.smoothStep(remaining: 0.3, smoothness: 0.6) == (0.3, 0), "Sub-pixel remainder flushes")
    expect(ScrollMath.accumulate(remaining: 30, impulse: 10) == 40, "Same direction accumulates")
    expect(ScrollMath.accumulate(remaining: 30, impulse: -10) == -10, "Reversal cancels glide")

    // Precision scale and device override in the controller.
    let backend = MockHIDBackend(services: [
        HIDServiceSnapshot(
            id: "reg:7", product: "Magic Mouse 2", transport: "Bluetooth", vendorID: 76, productID: 617,
            primaryUsagePage: 1, primaryUsage: 2, pointerResolutionFixed: 104_595_456
        )
    ])
    let controller = MouseHIDController(backend: backend)
    let linear = MouseSettings(isEnabled: true, sensitivity: 2.0, disableAcceleration: true)
    let report = controller.apply(settings: linear, activeAppProfile: nil, sensitivityScale: 0.5)
    expect(backend.globalAccelFixed == SensitivityMath.toFixed16_16(1.2), "Precision 0.5x of 2.0 linear => 1.2 gain")
    expect(report.appliedDevices.first?.stableKey == "76:617:Magic Mouse 2", "Stable key from vendor/product/name")
    let deviceProfile = DeviceProfile(deviceKey: "76:617:Magic Mouse 2", deviceName: "Magic Mouse 2", sensitivity: 3.0, disableAcceleration: true, acceleration: 1)
    controller.apply(settings: linear, activeAppProfile: deviceProfile)
    expect(backend.globalAccelFixed == SensitivityMath.toFixed16_16(3.6), "Device profile override applies 3.0x linear")

    expect(BatteryReader.isPointingDevice(name: "Magic Mouse 2"), "Magic Mouse is a pointing device")
    expect(!BatteryReader.isPointingDevice(name: "Magic Keyboard"), "Keyboards excluded from battery list")
    print("✅ testV12FeaturesModelsAndMath")
}

if CommandLine.arguments.contains("--verify-live-hid") {
    print("Running non-destructive live HID verification...")
    verifyLiveHID()
} else {
    testSensitivityMathNoDrift()
    testDeviceDetectionAndBaselineRestoration()
    testMagicMouseLockedResolutionFallback()
    testCompositeKeyboardFiltering()
    testPersistedBaselineAndAppProfileOverride()
    testBackwardCompatibleDecodingAndScrollMath()
    testSettingsStoreRoundTrip()
    testLaunchAgentLifecycle()
    testV12FeaturesModelsAndMath()
}

if failures > 0 {
    fputs("\n\(failures) check(s) failed.\n", stderr)
    exit(1)
}
print("\nAll checks passed!")
