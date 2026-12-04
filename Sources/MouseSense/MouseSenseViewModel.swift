import AppKit
import Foundation
import MouseSenseCore
import SwiftUI

enum PopoverTab: String, CaseIterable, Identifiable {
    case pointer
    case buttons
    case appsAndScroll
    case settings

    var id: String { rawValue }
}

/// Everything that determines the HID output; identical signatures skip redundant HID writes.
private struct ApplySignature: Equatable {
    let isEnabled: Bool
    let sensitivity: Double
    let disableAcceleration: Bool
    let acceleration: Double
    let ignoreCompositeKeyboards: Bool
    let sensitivityScale: Double
    let deviceIDs: [String]
}

@MainActor
final class MouseSenseViewModel: ObservableObject {
    private static let applyDebounce: TimeInterval = 0.03
    private static let saveDebounce: TimeInterval = 0.5
    private static let batteryPollInterval: TimeInterval = 300
    private static let lowBatteryThreshold = 15
    private static let lowBatteryRearmThreshold = 25

    @Published var selectedTab: PopoverTab = .pointer
    @Published var showScrollHotkeys: Bool = false
    @Published var showScrollExceptions: Bool = false
    @Published var showMagicMouseSwipes: Bool = false
    @Published var appsScrollContentHeight: CGFloat = 0
    @Published var buttonsTabContentHeight: CGFloat = 0
    @Published var settings: MouseSettings {
        didSet {
            guard !isBootstrapping else { return }
            scheduleSave()
            if oldValue.globalHotkeyEnabled != settings.globalHotkeyEnabled {
                syncHotkeyMonitor()
            }
            if oldValue.isEnabled != settings.isEnabled || oldValue.magicMouse != settings.magicMouse {
                syncMagicMouseMonitor()
            }
            if MouseEventTap.Configuration(settings: oldValue, activeAppBundleID: frontmostApp?.bundleID)
                != MouseEventTap.Configuration(settings: settings, activeAppBundleID: frontmostApp?.bundleID) {
                syncEventTap()
            }
            scheduleApply()
        }
    }

    @Published var launchAtLogin: Bool = false
    @Published private(set) var devices: [MouseDeviceInfo] = []
    @Published private(set) var batteries: [MouseBatteryInfo] = []
    @Published private(set) var lastReport: ApplyReport?
    @Published private(set) var frontmostApp: (bundleID: String, appName: String)?
    @Published private(set) var isAccessibilityTrusted: Bool = false
    @Published private(set) var isPrecisionActive: Bool = false
    @Published private(set) var magicMouseTouchDeviceCount: Int = 0
    @Published private(set) var liveMagicMouseFingers: Int = 0
    @Published private(set) var lastMagicMouseGestureLabel: String?
    @Published var launchAgentError: String?
    @Published var tapPermissionWarning: String?

    private let hidController: MouseHIDController
    private let store: SettingsStore
    private let launchAgentManager: LaunchAgentManager
    private let hotkeyManager: GlobalHotkeyManager
    private let eventTap: MouseEventTap
    private let magicMouseMonitor: MagicMouseTouchMonitor
    private let hudToast: HUDToastController
    private var deviceMonitor: HIDDeviceMonitor?
    private var appMonitor: ActiveAppMonitor?
    private var batteryTimer: Timer?
    private var isBootstrapping = true
    private var lastAppliedSignature: ApplySignature?
    private var pendingApply: DispatchWorkItem?
    private var pendingSave: DispatchWorkItem?
    private var pendingGestureBadgeClear: DispatchWorkItem?
    /// Most recently connected mouse; its device profile wins when several profiled mice are present.
    private var preferredDeviceKey: String?
    private var lowBatteryAlerted: Set<String> = []

    init(
        hidController: MouseHIDController? = nil,
        store: SettingsStore = SettingsStore(),
        launchAgentManager: LaunchAgentManager = LaunchAgentManager(),
        enableSystemMonitors: Bool = true
    ) {
        self.store = store
        self.launchAgentManager = launchAgentManager
        self.hotkeyManager = GlobalHotkeyManager()
        self.eventTap = MouseEventTap()
        self.magicMouseMonitor = MagicMouseTouchMonitor()
        self.hudToast = HUDToastController()

        let persistedBaseline = store.loadBaseline()
        let controller = hidController ?? MouseHIDController(persistedBaseline: persistedBaseline)
        self.hidController = controller

        if let saved = store.load() {
            self.settings = saved
        } else {
            let sysAccel = SensitivityMath.clampAcceleration(controller.currentSystemAcceleration())
            self.settings = MouseSettings(
                isEnabled: true,
                sensitivity: 1.0,
                disableAcceleration: false,
                acceleration: sysAccel,
                restoreOnQuit: true
            )
        }

        self.launchAtLogin = launchAgentManager.isEnabled()
        self.isAccessibilityTrusted = enableSystemMonitors ? MouseEventTap.isAccessibilityTrusted(prompt: false) : false
        self.isBootstrapping = false

        refreshDevices()
        if persistedBaseline == nil {
            store.saveBaseline(controller.exportBaseline())
        }

        if enableSystemMonitors {
            startSystemMonitors()
        }

        if store.hasSavedSettings() {
            applyCurrentSettings(force: true)
        }
    }

    var l10n: L10n {
        L10n(language: settings.language)
    }

    // MARK: - Effective profile resolution

    var activeMatchedProfile: AppProfile? {
        guard settings.isEnabled, let bundleID = frontmostApp?.bundleID else { return nil }
        return settings.appProfiles.first { $0.bundleID == bundleID }
    }

    /// Device profile of the preferred (latest connected) mouse, else of any connected profiled mouse.
    var activeDeviceProfile: DeviceProfile? {
        guard settings.isEnabled, !settings.deviceProfiles.isEmpty else { return nil }
        let connected = Set(devices.map(\.stableKey))
        if let preferred = preferredDeviceKey, connected.contains(preferred),
           let profile = settings.deviceProfiles.first(where: { $0.deviceKey == preferred }) {
            return profile
        }
        return settings.deviceProfiles.first { connected.contains($0.deviceKey) }
    }

    /// App profiles take priority over device profiles.
    var activeOverride: (any PointerOverride)? {
        activeMatchedProfile ?? activeDeviceProfile
    }

    var effectiveSensitivity: Double {
        activeOverride?.sensitivity ?? settings.sensitivity
    }

    var effectiveDisableAcceleration: Bool {
        activeOverride?.disableAcceleration ?? settings.disableAcceleration
    }

    private var sensitivityScale: Double {
        isPrecisionActive ? settings.precision.scale : 1.0
    }

    // MARK: - Devices & battery

    var activeDeviceSummary: String {
        if let primary = devices.first(where: { $0.name.localizedCaseInsensitiveContains("mouse") }) ?? devices.first {
            if devices.count > 1 {
                return l10n.moreDevices(primary.name, count: devices.count)
            }
            return primary.name
        }
        return l10n.noMouseDetected
    }

    var hasDetectedMouse: Bool {
        !devices.isEmpty
    }

    /// Lowest battery among connected mice (falls back to any reporting mouse).
    var primaryBattery: MouseBatteryInfo? {
        let matched = devices.compactMap { BatteryReader.match($0, in: batteries) }
        return (matched.isEmpty ? batteries : matched).min { $0.percent < $1.percent }
    }

    func battery(for device: MouseDeviceInfo) -> MouseBatteryInfo? {
        BatteryReader.match(device, in: batteries)
    }

    func refreshDevices() {
        updateDevices(hidController.discoverMouseDevices(ignoreCompositeKeyboards: settings.ignoreCompositeKeyboards))
        store.saveBaseline(hidController.exportBaseline())
        magicMouseTouchDeviceCount = MagicMouseTouchMonitor.connectedMagicMouseCount
        refreshBatteries()
    }

    func refreshBatteries() {
        batteries = BatteryReader.readMouseBatteries()
        checkLowBattery()
    }

    // MARK: - Applying

    /// Applies settings to HID, skipping the write when nothing relevant changed unless `force` is set.
    func applyCurrentSettings(force: Bool = false) {
        pendingApply?.cancel()
        pendingApply = nil
        let override = activeOverride
        let signature = ApplySignature(
            isEnabled: settings.isEnabled,
            sensitivity: override?.sensitivity ?? settings.sensitivity,
            disableAcceleration: override?.disableAcceleration ?? settings.disableAcceleration,
            acceleration: override?.acceleration ?? settings.acceleration,
            ignoreCompositeKeyboards: settings.ignoreCompositeKeyboards,
            sensitivityScale: sensitivityScale,
            deviceIDs: devices.map(\.id)
        )
        if !force && signature == lastAppliedSignature {
            return
        }
        let report = hidController.apply(settings: settings, activeAppProfile: override, sensitivityScale: sensitivityScale)
        lastReport = report
        updateDevices(report.appliedDevices)
        lastAppliedSignature = signature
        store.saveBaseline(hidController.exportBaseline())
    }

    func applyPreset(_ preset: MousePreset, showHUD: Bool = false) {
        var updated = settings
        updated.isEnabled = true
        updated.sensitivity = preset.sensitivity
        updated.disableAcceleration = preset.disableAcceleration
        if !preset.disableAcceleration {
            updated.acceleration = preset.acceleration
        }
        settings = updated
        if showHUD {
            hudToast.show(message: l10n.hudPresetSwitched(preset))
        }
    }

    func cycleNextPreset(showHUD: Bool = true) {
        let presets = MousePreset.allCases
        let currentIndex = presets.firstIndex { $0.matches(settings) } ?? -1
        let next = presets[(currentIndex + 1) % presets.count]
        applyPreset(next, showHUD: showHUD)
    }

    // MARK: - Per-App Profiles

    func saveProfileForCurrentApp() {
        guard let current = frontmostApp ?? ActiveAppMonitor.currentFrontmostApp() else { return }
        var updated = settings
        let profile = AppProfile(
            bundleID: current.bundleID,
            appName: current.appName,
            sensitivity: settings.sensitivity,
            disableAcceleration: settings.disableAcceleration,
            acceleration: settings.acceleration
        )
        if let idx = updated.appProfiles.firstIndex(where: { $0.bundleID == current.bundleID }) {
            updated.appProfiles[idx] = profile
        } else {
            updated.appProfiles.append(profile)
        }
        settings = updated
    }

    func removeProfile(bundleID: String) {
        var updated = settings
        updated.appProfiles.removeAll { $0.bundleID == bundleID }
        settings = updated
    }

    // MARK: - Per-App Scroll Exceptions

    var activeScrollException: ScrollAppException? {
        guard settings.scroll.isEnabled else { return nil }
        return settings.scroll.exception(forBundleID: frontmostApp?.bundleID)
    }

    func addScrollExceptionForCurrentApp(mode: ScrollExceptionMode = .disableSmooth) {
        guard let current = frontmostApp ?? ActiveAppMonitor.currentFrontmostApp() else { return }
        var updated = settings
        let entry = ScrollAppException(bundleID: current.bundleID, appName: current.appName, mode: mode)
        if let idx = updated.scroll.appExceptions.firstIndex(where: { $0.bundleID == current.bundleID }) {
            updated.scroll.appExceptions[idx] = entry
        } else {
            updated.scroll.appExceptions.append(entry)
        }
        settings = updated
    }

    func updateScrollExceptionMode(bundleID: String, mode: ScrollExceptionMode) {
        var updated = settings
        guard let idx = updated.scroll.appExceptions.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        updated.scroll.appExceptions[idx].mode = mode
        settings = updated
    }

    func removeScrollException(bundleID: String) {
        var updated = settings
        updated.scroll.appExceptions.removeAll { $0.bundleID == bundleID }
        settings = updated
    }

    // MARK: - Per-Device Profiles

    func deviceProfile(for device: MouseDeviceInfo) -> DeviceProfile? {
        settings.deviceProfiles.first { $0.deviceKey == device.stableKey }
    }

    /// Stores the current global feel as this mouse's profile (replacing any existing one).
    func saveProfile(for device: MouseDeviceInfo) {
        var updated = settings
        let profile = DeviceProfile(
            deviceKey: device.stableKey,
            deviceName: device.name,
            sensitivity: settings.sensitivity,
            disableAcceleration: settings.disableAcceleration,
            acceleration: settings.acceleration
        )
        updated.deviceProfiles.removeAll { $0.deviceKey == device.stableKey }
        updated.deviceProfiles.append(profile)
        preferredDeviceKey = device.stableKey
        settings = updated
    }

    func removeDeviceProfile(deviceKey: String) {
        var updated = settings
        updated.deviceProfiles.removeAll { $0.deviceKey == deviceKey }
        settings = updated
    }

    // MARK: - Accessibility & Event Tap

    func refreshAccessibilityStatus() {
        isAccessibilityTrusted = MouseEventTap.isAccessibilityTrusted(prompt: false)
        syncMagicMouseMonitor(forceRestart: true)
        syncEventTap()
    }

    func requestAccessibilityPermission() {
        isAccessibilityTrusted = MouseEventTap.isAccessibilityTrusted(prompt: true)
        syncEventTap()
    }

    // MARK: - LaunchAgent & Baseline

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAgentError = nil
        do {
            let ok = try launchAgentManager.setEnabled(enabled)
            launchAtLogin = launchAgentManager.isEnabled()
            if !ok {
                launchAgentError = "无法获取应用可执行路径，未能设置开机自启。"
            }
        } catch {
            launchAgentError = "设置开机自启失败：\(error.localizedDescription)"
            launchAtLogin = launchAgentManager.isEnabled()
        }
    }

    func resetToDefaults() {
        let report = hidController.restoreSystemDefaults()
        let sysAccel = SensitivityMath.clampAcceleration(
            SensitivityMath.fromFixed16_16(hidController.initialSystemAccelerationFixed)
        )
        isBootstrapping = true
        settings.isEnabled = true
        settings.sensitivity = 1.0
        settings.disableAcceleration = hidController.initialLinearScaling
        settings.acceleration = sysAccel
        settings.scroll.isEnabled = false
        settings.buttons.isEnabled = false
        settings.precision.isEnabled = false
        settings.magicMouse.isEnabled = false
        isBootstrapping = false
        flushSave()
        syncMagicMouseMonitor()
        syncEventTap()
        lastReport = report
        lastAppliedSignature = nil
        updateDevices(report.appliedDevices)
    }

    func recaptureBaseline() {
        var updated = settings
        updated.isEnabled = false
        _ = hidController.apply(settings: updated, activeAppProfile: nil)
        hidController.resetCapturedBaseline()
        _ = hidController.discoverMouseDevices(ignoreCompositeKeyboards: settings.ignoreCompositeKeyboards)
        store.saveBaseline(hidController.exportBaseline())
        applyCurrentSettings(force: true)
    }

    func handleQuit() {
        flushSave()
        hotkeyManager.stop()
        appMonitor?.stop()
        deviceMonitor?.stop()
        magicMouseMonitor.stop()
        eventTap.stop()
        batteryTimer?.invalidate()
        if settings.restoreOnQuit {
            _ = hidController.restoreSystemDefaults()
        }
    }

    func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Private: monitors

    private func startSystemMonitors() {
        let appMon = ActiveAppMonitor { [weak self] bundleID, appName in
            Task { @MainActor in
                self?.handleFrontmostAppChanged(bundleID: bundleID, appName: appName)
            }
        }
        appMon.start()
        appMonitor = appMon

        let devMon = HIDDeviceMonitor { [weak self] in
            Task { @MainActor in
                self?.handleTopologyOrWake()
            }
        }
        devMon.start()
        deviceMonitor = devMon

        eventTap.onPrecisionChanged = { [weak self] active in
            Task { @MainActor in
                self?.handlePrecisionChanged(active)
            }
        }
        eventTap.activeMagicMouseFingerCountProvider = { [weak self] in
            self?.magicMouseMonitor.activeFingerCount ?? 0
        }
        eventTap.onMagicMousePhysicalClick = { [weak self] in
            self?.magicMouseMonitor.markPhysicalClick()
        }
        magicMouseMonitor.onGesture = { [weak self] gesture in
            Task { @MainActor in
                self?.handleMagicMouseGesture(gesture)
            }
        }
        magicMouseMonitor.onFingerCountChanged = { [weak self] count in
            Task { @MainActor in
                self?.liveMagicMouseFingers = count
            }
        }

        let timer = Timer.scheduledTimer(withTimeInterval: Self.batteryPollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshBatteries()
            }
        }
        timer.tolerance = 30
        batteryTimer = timer

        syncHotkeyMonitor()
        syncMagicMouseMonitor()
        syncEventTap()
    }

    private func handleFrontmostAppChanged(bundleID: String, appName: String) {
        frontmostApp = (bundleID, appName)
        // Signature check makes this a no-op unless the frontmost app actually has a profile.
        if settings.isEnabled {
            applyCurrentSettings()
        }
        if eventTap.isRunning || (settings.scroll.isEnabled && !settings.scroll.appExceptions.isEmpty) {
            syncEventTap()
        }
    }

    private func handleTopologyOrWake() {
        refreshDevices()
        syncMagicMouseMonitor(forceRestart: true)
        if settings.isEnabled {
            applyCurrentSettings(force: true)
        }
    }

    private func handlePrecisionChanged(_ active: Bool) {
        isPrecisionActive = active
        applyCurrentSettings()
    }

    private func handleMagicMouseGesture(_ gesture: MagicMouseGestureEvent) {
        guard settings.isEnabled, settings.magicMouse.isEnabled else { return }
        switch gesture {
        case .threeFingerTap:
            guard settings.magicMouse.threeFingerTap else { return }
            ButtonActionPerformer.postMiddleClick()
        case .swipeUp:
            guard settings.magicMouse.swipeUpAction != .none else { return }
            ButtonActionPerformer.perform(settings.magicMouse.swipeUpAction)
        case .swipeLeft:
            guard settings.magicMouse.swipeLeftAction != .none else { return }
            ButtonActionPerformer.perform(settings.magicMouse.swipeLeftAction)
        case .swipeRight:
            guard settings.magicMouse.swipeRightAction != .none else { return }
            ButtonActionPerformer.perform(settings.magicMouse.swipeRightAction)
        case .swipeDown:
            return
        }
        showGestureFeedback(l10n.magicMouseGestureName(gesture))
    }

    private func showGestureFeedback(_ label: String) {
        pendingGestureBadgeClear?.cancel()
        lastMagicMouseGestureLabel = label
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.lastMagicMouseGestureLabel = nil
            }
        }
        pendingGestureBadgeClear = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
    }

    private func syncMagicMouseMonitor(forceRestart: Bool = false) {
        magicMouseTouchDeviceCount = MagicMouseTouchMonitor.connectedMagicMouseCount
        if settings.isEnabled && settings.magicMouse.needsTouchMonitor {
            _ = magicMouseMonitor.start(swipesEnabled: settings.magicMouse.hasSwipeAction, forceRestart: forceRestart)
        } else {
            magicMouseMonitor.stop()
            liveMagicMouseFingers = 0
        }
    }

    /// Attaches live diagnostic callbacks while the Diagnostics window is open.
    func setDiagnosticsHooks(
        onScroll: ((Double, Double) -> Void)?,
        onTouchSamples: (([TouchSample]) -> Void)?
    ) {
        eventTap.onScrollDiagnostic = onScroll
        magicMouseMonitor.onTouchSamples = onTouchSamples
        magicMouseTouchDeviceCount = MagicMouseTouchMonitor.connectedMagicMouseCount
        if onTouchSamples != nil && magicMouseTouchDeviceCount > 0 {
            _ = magicMouseMonitor.start(swipesEnabled: settings.magicMouse.hasSwipeAction)
        }
    }

    /// Detaches diagnostic callbacks and restores normal touch-monitor power state.
    func clearDiagnosticsHooks() {
        eventTap.onScrollDiagnostic = nil
        magicMouseMonitor.onTouchSamples = nil
        syncMagicMouseMonitor()
    }

    private func syncHotkeyMonitor() {
        if settings.globalHotkeyEnabled {
            _ = hotkeyManager.start { [weak self] in
                Task { @MainActor in
                    self?.cycleNextPreset(showHUD: true)
                }
            }
        } else {
            hotkeyManager.stop()
        }
    }

    private func syncEventTap() {
        tapPermissionWarning = nil
        let ok = eventTap.configure(
            MouseEventTap.Configuration(settings: settings, activeAppBundleID: frontmostApp?.bundleID)
        )
        isAccessibilityTrusted = MouseEventTap.isAccessibilityTrusted(prompt: false)
        if !eventTap.isPrecisionActive && isPrecisionActive {
            handlePrecisionChanged(false)
        }
        if !ok && settings.needsEventTap {
            tapPermissionWarning = l10n.scrollNeedAccessibility
        }
    }

    // MARK: - Private: helpers

    /// Updates the device list and marks newly connected mice as preferred for device profiles.
    private func updateDevices(_ newDevices: [MouseDeviceInfo]) {
        let known = Set(devices.map(\.stableKey))
        if let newest = newDevices.last(where: { !known.contains($0.stableKey) }) {
            preferredDeviceKey = newest.stableKey
        }
        if newDevices != devices {
            devices = newDevices
        }
    }

    private func checkLowBattery() {
        for battery in batteries {
            if battery.percent >= Self.lowBatteryRearmThreshold {
                lowBatteryAlerted.remove(battery.name)
            } else if settings.lowBatteryAlert,
                      battery.percent <= Self.lowBatteryThreshold,
                      !lowBatteryAlerted.contains(battery.name) {
                lowBatteryAlerted.insert(battery.name)
                hudToast.show(message: l10n.lowBatteryMessage(battery.name, percent: battery.percent))
            }
        }
    }

    /// Coalesces rapid slider changes into one HID apply per ~30 ms.
    private func scheduleApply() {
        pendingApply?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.applyCurrentSettings()
            }
        }
        pendingApply = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.applyDebounce, execute: item)
    }

    /// Debounces UserDefaults writes while sliders are being dragged.
    private func scheduleSave() {
        pendingSave?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.flushSave()
            }
        }
        pendingSave = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.saveDebounce, execute: item)
    }

    private func flushSave() {
        pendingSave?.cancel()
        pendingSave = nil
        store.save(settings)
    }
}
