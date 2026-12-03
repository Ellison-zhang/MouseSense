import AppKit
import Foundation
import MouseSenseCore
import SwiftUI

@MainActor
final class MouseSenseViewModel: ObservableObject {
    @Published var settings: MouseSettings {
        didSet {
            guard !isBootstrapping else { return }
            store.save(settings)
            applyCurrentSettings()
        }
    }

    @Published var launchAtLogin: Bool = false
    @Published private(set) var devices: [MouseDeviceInfo] = []
    @Published private(set) var lastReport: ApplyReport?
    @Published var launchAgentError: String?

    private let hidController: MouseHIDController
    private let store: SettingsStore
    private let launchAgentManager: LaunchAgentManager
    private var deviceMonitor: HIDDeviceMonitor?
    private var isBootstrapping = true

    init(
        hidController: MouseHIDController = MouseHIDController(),
        store: SettingsStore = SettingsStore(),
        launchAgentManager: LaunchAgentManager = LaunchAgentManager()
    ) {
        self.hidController = hidController
        self.store = store
        self.launchAgentManager = launchAgentManager

        if let saved = store.load() {
            self.settings = saved
        } else {
            let sysAccel = SensitivityMath.clampAcceleration(hidController.currentSystemAcceleration())
            self.settings = MouseSettings(
                isEnabled: true,
                sensitivity: 1.0,
                disableAcceleration: false,
                acceleration: sysAccel,
                restoreOnQuit: true
            )
        }

        self.launchAtLogin = launchAgentManager.isEnabled()
        self.isBootstrapping = false

        refreshDevices()
        if store.hasSavedSettings() {
            applyCurrentSettings()
        }

        let monitor = HIDDeviceMonitor { [weak self] in
            Task { @MainActor in
                self?.handleTopologyOrWake()
            }
        }
        monitor.start()
        self.deviceMonitor = monitor
    }

    var activeDeviceSummary: String {
        if let primary = devices.first(where: { $0.name.localizedCaseInsensitiveContains("mouse") }) ?? devices.first {
            if devices.count > 1 {
                return "\(primary.name) 等 \(devices.count) 个设备"
            }
            return primary.name
        }
        return "未检测到外接鼠标"
    }

    var hasDetectedMouse: Bool {
        !devices.isEmpty
    }

    func refreshDevices() {
        devices = hidController.discoverMouseDevices()
    }

    func applyCurrentSettings() {
        let report = hidController.apply(settings: settings)
        lastReport = report
        devices = report.appliedDevices
    }

    func applyPreset(_ preset: MousePreset) {
        var updated = settings
        updated.isEnabled = true
        updated.sensitivity = preset.sensitivity
        updated.disableAcceleration = preset.disableAcceleration
        if !preset.disableAcceleration {
            updated.acceleration = preset.acceleration
        }
        settings = updated
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAgentError = nil
        do {
            let ok = try launchAgentManager.setEnabled(enabled)
            if ok {
                launchAtLogin = launchAgentManager.isEnabled()
            } else {
                launchAgentError = "无法获取应用可执行路径，未能设置开机自启。"
                launchAtLogin = launchAgentManager.isEnabled()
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
        settings = MouseSettings(
            isEnabled: true,
            sensitivity: 1.0,
            disableAcceleration: hidController.initialLinearScaling,
            acceleration: sysAccel,
            restoreOnQuit: settings.restoreOnQuit
        )
        isBootstrapping = false
        store.save(settings)
        lastReport = report
        devices = report.appliedDevices
    }

    func handleQuit() {
        deviceMonitor?.stop()
        if settings.restoreOnQuit {
            _ = hidController.restoreSystemDefaults()
        }
    }

    func quitApp() {
        NSApp.terminate(nil)
    }

    private func handleTopologyOrWake() {
        refreshDevices()
        if settings.isEnabled {
            applyCurrentSettings()
        }
    }
}
