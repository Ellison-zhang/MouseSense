import Foundation
import MouseSenseCore

struct L10n {
    let isChinese: Bool

    init(language: AppLanguage) {
        switch language {
        case .zhHans:
            self.isChinese = true
        case .en:
            self.isChinese = false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            self.isChinese = preferred.hasPrefix("zh")
        }
    }

    func presetTitle(_ preset: MousePreset) -> String {
        switch preset {
        case .native: return isChinese ? "原生" : "Native"
        case .windowsLinear: return isChinese ? "跟手线性" : "Linear"
        case .fastCurved: return isChinese ? "高速灵敏" : "Fast"
        case .ultraLinear: return isChinese ? "极速大屏" : "Ultra"
        }
    }

    func languageName(_ lang: AppLanguage) -> String {
        switch lang {
        case .system: return isChinese ? "跟随系统" : "System"
        case .zhHans: return "中文"
        case .en: return "English"
        }
    }

    var noMouseDetected: String { isChinese ? "未检测到外接鼠标" : "No external mouse" }
    func moreDevices(_ primary: String, count: Int) -> String {
        isChinese ? "\(primary) 等 \(count) 个设备" : "\(primary) (+\(count - 1))"
    }

    var toggleHelp: String { isChinese ? "启用或暂停 MouseSense 指针调节" : "Enable or pause MouseSense" }

    var tabPointer: String { isChinese ? "指针" : "Pointer" }
    var tabAppsAndScroll: String { isChinese ? "应用与滚轮" : "Apps & Scroll" }
    var tabSettings: String { isChinese ? "设置" : "Settings" }

    func activeProfileBanner(_ appName: String) -> String {
        isChinese ? "当前应用专属配置生效中：\(appName)" : "Active app profile: \(appName)"
    }

    var sensitivityTitle: String { isChinese ? "指针灵敏度" : "Pointer Sensitivity" }
    var sensMinTick: String { isChinese ? "0.10× 精细" : "0.10× Fine" }
    var sensMidTick: String { isChinese ? "1.00× 适中" : "1.00× Mid" }
    var sensMaxTick: String { isChinese ? "5.00× 极速" : "5.00× Fast" }

    func linearHint(_ effective: Double) -> String {
        isChinese
            ? String(format: "线性模式：同步映射 HID 线性速度（当前约 %.1f），不影响触控板", effective)
            : String(format: "Linear mode: maps HID linear gain (~%.1f), Trackpad untouched", effective)
    }

    var curvedHint: String {
        isChinese
            ? "直接调节鼠标 HID 参数，不影响 MacBook 触控板"
            : "Adjusts mouse HID parameters directly; Trackpad stays native"
    }

    var disableAccelTitle: String { isChinese ? "关闭指针加速度（线性模式）" : "Disable Pointer Acceleration (Linear)" }
    var disableAccelSubtitle: String {
        isChinese
            ? "消除“慢移发沉、快甩加速”，接近 Windows 跟手体验"
            : "Removes acceleration curve for predictable 1:1 tracking"
    }

    var accelStrength: String { isChinese ? "加速度强度" : "Acceleration" }
    var accelMinTick: String { isChinese ? "0.0 平缓" : "0.0 Gentle" }
    var accelSysTick: String { isChinese ? "3.0 系统上限" : "3.0 macOS Max" }
    var accelMaxTick: String { isChinese ? "10.0 突破增强" : "10.0 Boosted" }

    // Tab 2: Per-App & Scroll
    var perAppTitle: String { isChinese ? "按应用自动切换" : "Per-App Profiles" }
    var perAppSubtitle: String {
        isChinese
            ? "切到指定软件时自动应用专属灵敏度，切走自动恢复全局设置"
            : "Automatically applies a custom profile when an app is focused"
    }
    var currentAppLabel: String { isChinese ? "当前前台应用" : "Frontmost App" }
    var noFrontApp: String { isChinese ? "暂无其他前台应用" : "No active app detected" }
    var saveForCurrentApp: String { isChinese ? "保存当前手感为此应用配置" : "Save Current Feel for This App" }
    var updateForCurrentApp: String { isChinese ? "更新此应用配置" : "Update App Profile" }
    var noSavedProfiles: String { isChinese ? "尚未添加应用专属配置" : "No app profiles yet" }

    var scrollTitle: String { isChinese ? "鼠标滚轮增强（可选）" : "Mouse Scroll Enhancer (Optional)" }
    var scrollSubtitle: String {
        isChinese
            ? "仅作用于鼠标机械滚轮，不影响触控板自然滚动"
            : "Applies only to discrete mouse wheels; Trackpad remains untouched"
    }
    var scrollEnableToggle: String { isChinese ? "启用鼠标滚轮接管" : "Enable Scroll Wheel Override" }
    var scrollReverseToggle: String { isChinese ? "反转鼠标滚轮方向" : "Reverse Mouse Wheel Direction" }
    var scrollSpeedLabel: String { isChinese ? "滚轮速度倍率" : "Scroll Speed" }
    var scrollNeedAccessibility: String {
        isChinese
            ? "需要开启「辅助功能」权限才能接管滚轮事件"
            : "Requires Accessibility permission to intercept scroll events"
    }
    var scrollGrantPermission: String { isChinese ? "授权辅助功能" : "Grant Access" }
    var scrollRecheck: String { isChinese ? "重新检测" : "Recheck" }
    var scrollPermissionGranted: String { isChinese ? "辅助功能权限已就绪" : "Accessibility permission granted" }

    // Tab 3: Settings
    var devicesSectionTitle: String { isChinese ? "已识别鼠标设备" : "Detected Mice" }
    var ignoreKeyboardsToggle: String {
        isChinese ? "忽略带虚拟鼠标接口的键盘（如 Gaming KB）" : "Ignore keyboards with virtual mouse HID"
    }
    var refreshDevices: String { isChinese ? "刷新设备" : "Refresh" }

    var generalSectionTitle: String { isChinese ? "快捷与常规" : "Shortcuts & General" }
    var hotkeyToggle: String { isChinese ? "全局快捷键 ⌥⌘M 循环切换预设" : "Global shortcut ⌥⌘M to cycle presets" }
    var launchAtLogin: String { isChinese ? "开机自启" : "Launch at Login" }
    var restoreOnQuit: String { isChinese ? "退出时恢复系统默认" : "Restore defaults on quit" }
    var languageLabel: String { isChinese ? "界面语言" : "Language" }
    var resetBaselineButton: String { isChinese ? "重采当前系统基线" : "Re-capture System Baseline" }

    // Footer & Menu
    var resetDefaults: String { isChinese ? "恢复默认" : "Reset" }
    var quit: String { isChinese ? "退出" : "Quit" }

    var menuEnable: String { isChinese ? "启用 MouseSense" : "Enable MouseSense" }
    var menuPause: String { isChinese ? "暂停 MouseSense" : "Pause MouseSense" }
    var menuCyclePreset: String { isChinese ? "切换下一档预设 (⌥⌘M)" : "Cycle Next Preset (⌥⌘M)" }
    var menuOpenPanel: String { isChinese ? "打开控制面板..." : "Open Control Panel..." }
    var menuPresetsHeader: String { isChinese ? "快捷预设" : "Quick Presets" }

    func hudPresetSwitched(_ preset: MousePreset) -> String {
        let title = presetTitle(preset)
        let mode = preset.disableAcceleration
            ? (isChinese ? "线性" : "Linear")
            : (isChinese ? "加速" : "Curved")
        return String(format: "%@ · %.2f× (%@)", title, preset.sensitivity, mode)
    }
}
