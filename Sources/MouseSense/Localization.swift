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
            ? "需要开启「辅助功能」权限才能接管滚轮 / 按键事件"
            : "Requires Accessibility permission to intercept scroll / button events"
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

    // Tab: Buttons & Precision
    var tabButtons: String { isChinese ? "按键" : "Buttons" }
    var buttonsTitle: String { isChinese ? "鼠标按键映射" : "Mouse Button Mapping" }
    var buttonsSubtitle: String {
        isChinese ? "把中键 / 侧键绑定到浏览器前进后退、调度中心、切换桌面等" : "Bind middle / side buttons to back, forward, Mission Control, Spaces…"
    }
    var middleButton: String { isChinese ? "中键" : "Middle" }
    var backButton: String { isChinese ? "侧键 · 后退键" : "Side · Back" }
    var forwardButton: String { isChinese ? "侧键 · 前进键" : "Side · Forward" }

    func actionName(_ action: MouseButtonAction) -> String {
        switch action {
        case .none: return isChinese ? "保持原样" : "Default"
        case .browserBack: return isChinese ? "后退 (⌘[)" : "Back (⌘[)"
        case .browserForward: return isChinese ? "前进 (⌘])" : "Forward (⌘])"
        case .missionControl: return isChinese ? "调度中心" : "Mission Control"
        case .appWindows: return isChinese ? "应用窗口" : "App Exposé"
        case .spaceLeft: return isChinese ? "切到左侧桌面" : "Space Left"
        case .spaceRight: return isChinese ? "切到右侧桌面" : "Space Right"
        case .showDesktop: return isChinese ? "显示桌面" : "Show Desktop"
        }
    }

    var precisionTitle: String { isChinese ? "按住修饰键临时精准模式" : "Hold-to-Slow Precision Mode" }
    var precisionSubtitle: String {
        isChinese ? "按住所选按键时指针临时变慢，松开立即恢复（修图 / 狙击）" : "Pointer slows down while the key is held (photo editing / sniping)"
    }
    var precisionModifierLabel: String { isChinese ? "触发按键" : "Modifier" }
    var precisionScaleLabel: String { isChinese ? "精准倍率" : "Precision Scale" }
    var precisionActiveBadge: String { isChinese ? "精准模式中" : "Precision active" }

    // Scroll extras
    var smoothScrollToggle: String { isChinese ? "平滑滚动（惯性缓动）" : "Smooth Scrolling" }
    var smoothnessLabel: String { isChinese ? "平滑度" : "Smoothness" }
    var scrollStepSizeLabel: String { isChinese ? "单格步长" : "Step Size" }
    var scrollDurationLabel: String { isChinese ? "缓动时长" : "Duration" }
    var wheelAccelToggle: String { isChinese ? "滚轮加速（快速滚动时滚得更远）" : "Wheel Acceleration" }
    var wheelAccelStrengthLabel: String { isChinese ? "加速强度" : "Acceleration Strength" }

    var scrollHotkeysSection: String { isChinese ? "滚动修饰热键" : "Scroll Modifier Keys" }
    var scrollHorizontalKeyLabel: String { isChinese ? "按住转水平滚动" : "Horizontal Scroll" }
    var scrollDashKeyLabel: String { isChinese ? "按住急行加速" : "Dash Boost" }
    var scrollDashMultiplierLabel: String { isChinese ? "急行倍率" : "Dash Multiplier" }
    var scrollBlockSmoothKeyLabel: String { isChinese ? "按住临时禁平滑" : "Block Smooth" }
    var scrollKeyOff: String { isChinese ? "关闭" : "Off" }

    func scrollModifierName(_ key: ScrollModifierKey) -> String {
        switch key {
        case .none: return scrollKeyOff
        case .shift: return "⇧ Shift"
        case .option: return "⌥ Option"
        case .control: return "⌃ Control"
        case .command: return "⌘ Command"
        case .fn: return "fn"
        }
    }

    func scrollHotkeysSummary(_ scroll: ScrollSettings) -> String {
        var parts: [String] = []
        if scroll.horizontalModifier != .none {
            parts.append("\(scroll.horizontalModifier.symbol)\(isChinese ? "水平" : "Horiz")")
        }
        if scroll.dashModifier != .none {
            parts.append("\(scroll.dashModifier.symbol)\(isChinese ? "加速" : "Dash")")
        }
        if scroll.blockSmoothModifier != .none {
            parts.append("\(scroll.blockSmoothModifier.symbol)\(isChinese ? "直出" : "Raw")")
        }
        if parts.isEmpty {
            return isChinese ? "未设置" : "None"
        }
        return parts.joined(separator: " · ")
    }

    var scrollExceptionsSection: String { isChinese ? "应用滚轮例外" : "App Scroll Exceptions" }
    var scrollExceptionsSubtitle: String {
        isChinese
            ? "为 Figma / 游戏 / 远程桌面等单独关闭平滑滚动、反转或完全忽略"
            : "Override smooth scroll, reverse direction, or bypass entirely per app"
    }
    var addCurrentAppException: String { isChinese ? "添加当前应用" : "Add Current App" }
    var noScrollExceptions: String { isChinese ? "暂无应用例外" : "No app exceptions yet" }

    func scrollExceptionModeName(_ mode: ScrollExceptionMode) -> String {
        switch mode {
        case .bypassAll: return isChinese ? "完全忽略" : "Bypass All"
        case .disableSmooth: return isChinese ? "仅禁平滑" : "No Smooth"
        case .disableReverse: return isChinese ? "仅禁反转" : "No Reverse"
        }
    }

    // Magic Mouse multi-touch
    var magicMouseTitle: String { isChinese ? "Magic Mouse 多指中键" : "Magic Mouse Multi-Touch" }
    var magicMouseSubtitle: String {
        isChinese
            ? "为 Magic Mouse 补齐三指中键（轻点/点击拖拽）与三指轻扫手势"
            : "Adds 3-finger middle click (tap or click-drag) and 3-finger swipes"
    }
    var magicMouseConnectedBadge: String { isChinese ? "已检测到 Magic Mouse 触控表面" : "Magic Mouse touch surface ready" }
    var magicMouseNotDetected: String { isChinese ? "未检测到外接 Magic Mouse（仅连接后生效）" : "No Magic Mouse detected (activates on connect)" }
    var magicMouseThreeFingerTap: String { isChinese ? "三指轻点 → 中键点击" : "3-Finger Tap → Middle Click" }
    var magicMouseThreeFingerClick: String { isChinese ? "三指按压 → 中键点击 / 拖拽" : "3-Finger Click → Middle Click / Drag" }
    var magicMouseSwipesSection: String { isChinese ? "三指轻扫手势" : "3-Finger Swipes" }
    var magicMouseSwipeUp: String { isChinese ? "三指上扫" : "Swipe Up" }
    var magicMouseSwipeLeft: String { isChinese ? "三指左扫" : "Swipe Left" }
    var magicMouseSwipeRight: String { isChinese ? "三指右扫" : "Swipe Right" }

    func magicMouseSwipesSummary(_ mm: MagicMouseSettings) -> String {
        let activeCount = [mm.swipeUpAction, mm.swipeLeftAction, mm.swipeRightAction].filter { $0 != .none }.count
        if activeCount == 0 {
            return isChinese ? "未设置" : "None"
        }
        return isChinese ? "已设 \(activeCount) 项" : "\(activeCount) active"
    }

    func magicMouseLiveFingers(_ count: Int) -> String {
        isChinese ? "当前 \(count) 指" : "\(count) finger(s)"
    }

    func magicMouseGestureName(_ gesture: MagicMouseGestureEvent) -> String {
        switch gesture {
        case .threeFingerTap: return isChinese ? "三指轻点" : "3-Finger Tap"
        case .swipeUp: return isChinese ? "三指上扫" : "Swipe Up"
        case .swipeDown: return isChinese ? "三指下扫" : "Swipe Down"
        case .swipeLeft: return isChinese ? "三指左扫" : "Swipe Left"
        case .swipeRight: return isChinese ? "三指右扫" : "Swipe Right"
        }
    }

    // Devices & battery
    var saveDeviceProfile: String { isChinese ? "保存当前手感为此鼠标配置" : "Save current feel for this mouse" }
    var updateDeviceProfile: String { isChinese ? "更新此鼠标配置" : "Update mouse profile" }
    var removeDeviceProfile: String { isChinese ? "删除此鼠标配置" : "Remove mouse profile" }
    func activeDeviceProfileBanner(_ name: String) -> String {
        isChinese ? "当前鼠标专属配置生效中：\(name)" : "Active mouse profile: \(name)"
    }
    var deviceProfileHint: String {
        isChinese ? "优先级：应用配置 > 鼠标配置 > 全局设置；多只鼠标时以最近连接的为准" : "Priority: app > mouse > global; latest connected mouse wins"
    }
    var showBatteryToggle: String { isChinese ? "在菜单栏显示鼠标电量" : "Show mouse battery in menu bar" }
    var lowBatteryAlertToggle: String { isChinese ? "低电量（≤15%）提醒" : "Low battery (≤15%) alert" }
    func lowBatteryMessage(_ name: String, percent: Int) -> String {
        isChinese ? "🔋 \(name) 电量低：\(percent)%" : "🔋 \(name) battery low: \(percent)%"
    }

    // Real-Time Diagnostics
    var openDiagnostics: String { isChinese ? "实时诊断工具" : "Live Diagnostics" }
    var menuDiagnostics: String { isChinese ? "实时诊断工具..." : "Live Diagnostics..." }
    var diagTitle: String { isChinese ? "MouseSense 实时诊断" : "MouseSense Diagnostics" }
    var diagAlwaysOnTop: String { isChinese ? "置顶" : "Pin" }
    var diagReset: String { isChinese ? "重置" : "Reset" }
    var diagPollingTitle: String { isChinese ? "鼠标回报率 (Polling Rate)" : "Mouse Polling Rate" }
    var diagPeakLabel: String { isChinese ? "峰值" : "Peak" }
    var diagIntervalLabel: String { isChinese ? "间隔" : "Interval" }
    var diagSpeedLabel: String { isChinese ? "速率" : "Speed" }
    var diagMoveHint: String { isChinese ? "在屏幕任意位置连续晃动鼠标以测量回报率" : "Move mouse continuously anywhere to measure Hz" }
    var diagScrollTitle: String { isChinese ? "滚轮波形 (原始 vs 平滑)" : "Scroll Waveform (Raw vs Smooth)" }
    var diagRawLegend: String { isChinese ? "原始输入" : "Raw" }
    var diagSmoothLegend: String { isChinese ? "平滑输出" : "Smooth" }
    var diagTouchTitle: String { isChinese ? "Magic Mouse 触控表面" : "Magic Mouse Touch Surface" }
    var diagNoTouch: String { isChinese ? "未检测到 Magic Mouse 触控设备" : "No Magic Mouse touch device detected" }
}
