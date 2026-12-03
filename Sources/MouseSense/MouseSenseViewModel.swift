import AppKit
import Foundation
import MouseSenseCore
import SwiftUI

enum PopoverTab: String, CaseIterable, Identifiable {
    case pointer
    case appsAndScroll
    case settings

    var id: String { rawValue }
}

@MainActor
final class MouseSenseViewModel: ObservableObject {
    @Published var selectedTab: PopoverTab = .pointer
    @Published var settings: MouseSettings {
        didSet {
            guard !isBootstrapping else { return }
            store.save(settings)
            if oldValue.globalHotkeyEnabled != settings.globalHotkeyEnabled {
                syncHotkeyMonitor()
            }
            if oldValue.scroll != settings.scroll || oldValue.isEnabled != settings.isEnabled {
                syncScrollTap()
            }
            applyCurrentSettings()
        }
    }

    @Published var launchAtLogin: Bool = false
    @Published private(set) var devices: [MouseDeviceInfo] = []
    @Published private(set) var lastReport: ApplyReport?
    @Published private(set) var frontmostApp: (bundleID: String, appName: String)?
    @Published private(set) var isAccessibilityTrusted: Bool = false
    @Published var launchAgentError: String?
    @Published var scrollPermissionWarning: String?

    private let hidController: MouseHIDController
    private let store: SettingsStore
    private let launchAgentManager: LaunchAgentManager
    private let hotkeyManager: GlobalHotkeyManager
    private let scrollTap: ScrollEventTap
    private let hudToast: HUDToastController
    private var deviceMonitor: HIDDeviceMonitor?
    private var appMonitor: ActiveAppMonitor?
    private var isBootstrapping = true

    init(
        hidController: MouseHIDController? = nil,
        store: SettingsStore = SettingsStore(),
        launchAgentManager: LaunchAgentManager = LaunchAgentManager(),
        enableSystemMonitors: Bool = true
    ) {
        self.store = store
        self.launchAgentManager = launchAgentManager
        self.hotkeyManager = GlobalHotkeyManager()
        self.scrollTap = ScrollEventTap()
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
        self.isAccessibilityTrusted = enableSystemMonitors ? ScrollEventTap.isAccessibilityTrusted(prompt: false) : false
        self.isBootstrapping = false

        refreshDevices()
        if persistedBaseline == nil {
            store.saveBaseline(controller.exportBaseline())
        }

        if enableSystemMonitors {
            let appMon = ActiveAppMonitor { [weak self] bundleID, appName in
                Task { @MainActor in
                    self?.handleFrontmostAppChanged(bundleID: bundleID, appName: appName)
                }
            }
            appMon.start()
            self.appMonitor = appMon

            let devMon = HIDDeviceMonitor { [weak self] in
                Task { @MainActor in
                    self?.handleTopologyOrWake()
                }
            }
            devMon.start()
            self.deviceMonitor = devMon

            syncHotkeyMonitor()
            syncScrollTap()
        }

        if store.hasSavedSettings() {
            applyCurrentSettings()
        }
    }

    var l10n: L10n {
        L10n(language: settings.language)
    }

    var activeMatchedProfile: AppProfile? {
        guard settings.isEnabled, let bundleID = frontmostApp?.bundleID else { return nil }
        return settings.appProfiles.first { $0.bundleID == bundleID }
    }

    var effectiveSensitivity: Double {
        activeMatchedProfile?.sensitivity ?? settings.sensitivity
    }

    var effectiveDisableAcceleration: Bool {
        activeMatchedProfile?.disableAcceleration ?? settings.disableAcceleration
    }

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

    func refreshDevices() {
        devices = hidController.discoverMouseDevices(ignoreCompositeKeyboards: settings.ignoreCompositeKeyboards)
        store.saveBaseline(hidController.exportBaseline())
    }

    func applyCurrentSettings() {
        let report = hidController.apply(settings: settings, activeAppProfile: activeMatchedProfile)
        lastReport = report
        devices = report.appliedDevices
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

    // MARK: - Accessibility & Scroll

    func refreshAccessibilityStatus() {
        isAccessibilityTrusted = ScrollEventTap.isAccessibilityTrusted(prompt: false)
        syncScrollTap()
    }

    func requestAccessibilityPermission() {
        isAccessibilityTrusted = ScrollEventTap.isAccessibilityTrusted(prompt: true)
        syncScrollTap()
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
        isBootstrapping = false
        store.save(settings)
        syncScrollTap()
        lastReport = report
        devices = report.appliedDevices
    }

    func recaptureBaseline() {
        var updated = settings
        updated.isEnabled = false
        _ = hidController.apply(settings: updated, activeAppProfile: nil)
        hidController.resetCapturedBaseline()
        _ = hidController.discoverMouseDevices(ignoreCompositeKeyboards: settings.ignoreCompositeKeyboards)
        store.saveBaseline(hidController.exportBaseline())
        applyCurrentSettings()
    }

    func handleQuit() {
        hotkeyManager.stop()
        appMonitor?.stop()
        deviceMonitor?.stop()
        scrollTap.stop()
        if settings.restoreOnQuit {
            _ = hidController.restoreSystemDefaults()
        }
    }

    func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Private Monitors

    private func handleFrontmostAppChanged(bundleID: String, appName: String) {
        frontmostApp = (bundleID, appName)
        if settings.isEnabled {
            applyCurrentSettings()
        }
    }

    private func handleTopologyOrWake() {
        refreshDevices()
        if settings.isEnabled {
            applyCurrentSettings()
        }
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

    private func syncScrollTap() {
        scrollPermissionWarning = nil
        let ok = scrollTap.configure(settings: settings.scroll, masterEnabled: settings.isEnabled)
        isAccessibilityTrusted = ScrollEventTap.isAccessibilityTrusted(prompt: false)
        if !ok && settings.isEnabled && settings.scroll.isEnabled {
            scrollPermissionWarning = l10n.scrollNeedAccessibility
        }
    }
}
