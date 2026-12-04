# MouseSense

轻量级、原生的 macOS 菜单栏鼠标增强工具（指针灵敏度 / 线性追踪 / Mos 级平滑滚轮 / Magic Mouse 多指中键 / 实时诊断，Universal Binary: Apple Silicon + Intel）。  
*A lightweight native macOS menu bar utility for mouse sensitivity, linear tracking, smooth scrolling, Magic Mouse multi-touch gestures, and live diagnostics.*

---

## 界面预览 / Screenshots

| 跟手线性模式（指针调节） | 按键映射与 Magic Mouse 多指中键 | 应用专属配置与 Mos 级滚轮增强 | 实时诊断工具（回报率 / 波形 / 触控） |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshot-linear.png" width="210" alt="MouseSense 线性模式"> | <img src="docs/screenshot-buttons-magicmouse.png" width="210" alt="MouseSense 按键与 Magic Mouse 多指中键"> | <img src="docs/screenshot-apps-scroll.png" width="210" alt="MouseSense 应用专属配置与滚轮增强"> | <img src="docs/screenshot-diagnostics.png" width="235" alt="MouseSense 实时诊断工具"> |

---

## 直接下载与安装 / Download & Install

### 方式一：下载 Release 安装包（推荐）
前往 [Releases 页面](https://github.com/Ellison-zhang/MouseSense/releases/latest) 下载 **`MouseSense-v1.3.0-universal.zip`**（通用包，同时支持 Apple Silicon `arm64` 与 Intel `x86_64`，macOS 14.0+）：

1. 解压得到 `MouseSense.app`，拖入 `/Applications`（应用程序）文件夹。
2. 因应用为本地 Ad-hoc 自签名，若系统提示“无法验证开发者”，在终端执行以下命令清除隔离属性后即可正常打开：
   ```bash
   xattr -cr /Applications/MouseSense.app
   open /Applications/MouseSense.app
   ```

### 方式二：通过 Homebrew Cask（Tap 仓库）
仓库内已附带 [Casks/mousesense.rb](Casks/mousesense.rb)，你可以直接基于本仓库或自己的 `homebrew-tap` 安装：
```bash
brew install --cask https://raw.githubusercontent.com/Ellison-zhang/MouseSense/main/Casks/mousesense.rb
```

---

## 核心特性 / Features

- **指针灵敏度调节（`0.10×` – `5.00×`）**：突破 macOS 系统滑块限制，支持低至 `0.10×` 的精细微调与高达 `5.00×` 的大屏快速移动。
- **关闭指针加速度（线性模式）**：切换 macOS `HIDUseLinearScalingMouseAcceleration` 并同步映射线性速度，消除“慢移发沉、快甩加速”，带来接近 Windows 的 1:1 跟手手感。
- **加速度强度调节（`0.0` – `10.0`）**：在保留加速曲线时，可突破 macOS 系统设置最高 `3.0` 的上限。
- **兼容 Magic Mouse 2 与第三方鼠标**：针对 `HIDPointerResolution` 被苹果驱动锁定的设备（如 Magic Mouse 2）自动切换至 `HIDMouseAcceleration` 缩放；支持 `HIDPointerResolution` 的 USB/蓝牙鼠标则优先调节硬件分辨率。
- **智能过滤干扰设备**：自动排除 MacBook 内置触控板（`HIDTrackpadAcceleration`），并默认忽略带虚拟鼠标 HID 接口的复合键盘（如 `Gaming KB`），也可在设置页手动开关。
- **全局快捷键 `⌥⌘M` + 屏幕 HUD**：无需辅助功能权限即可用 `Option + Command + M` 一键循环切换预设并弹出轻量 HUD 提示；**右键菜单栏图标**也可快速切档或暂停。
- **按应用自动切换（Per-App Profiles）**：切到 Figma、Photoshop、Final Cut 等应用时自动启用该应用专属灵敏度，切走自动恢复全局手感（无需辅助功能权限）。
- **可选滚轮增强（Scroll Enhancer）**：仅作用于鼠标机械滚轮（不影响触控板），支持**独立反转鼠标滚轮方向**与 **`0.5×` – `5.0×` 滚轮速度倍率**（默认关闭，仅开启此项时才需要辅助功能权限）。
- **🆕 Mos 级平滑滚动与刷新率同步（v1.3）**：在独立高优先级队列上运行帧率无关平滑滚动，自动同步显示器最高刷新率（`60Hz–240Hz`），支持细调 **单格步长（`15–80 px`）** 与 **缓动时长（`0.12–0.60s`）**。
- **🆕 滚动修饰热键（v1.3）**：支持配置键盘修饰键实现 **按住转水平滚动**（默认 `⇧ Shift`）、**按住急行加速（`1.5×–6.0×`）**、**按住临时禁平滑**。
- **🆕 按应用滚轮例外（v1.3）**：为 Figma、游戏、远程桌面、IDE 等单独配置 **完全忽略 / 仅禁平滑 / 仅禁反转**。
- **🆕 Magic Mouse 多指中键与手势（v1.3）**：基于动态加载的 `MultitouchSupport` 仅识别外接 Magic Mouse 表面，补齐 **三指轻点 → 中键点击**、**三指按压 → 中键点击/拖拽**，并支持三指上/左/右轻扫绑定调度中心、显示桌面等动作（接入 `CoreDockSendNotification` 原生触发）。
- **🆕 实时诊断工具（v1.3）**：独立可置顶悬浮窗，提供 **鼠标回报率（Hz / 峰值 / 间隔 / 速率折线）**、**滚轮波形示波器（原始输入 vs 平滑输出）**、**Magic Mouse 触控表面实时落点预览**，关闭窗口即零开销卸载。
- **鼠标侧键 / 中键映射（v1.2）**：后退键、前进键、中键可绑定为浏览器后退/前进（`⌘[` / `⌘]`）、调度中心、应用窗口、左右切换桌面、显示桌面。
- **滚轮加速（v1.2）**：快速连续拨动滚轮时自动放大滚动距离，长文档一拨到底，强度可调。
- **按住修饰键临时精准模式（v1.2）**：按住 `⌥` / `⌃` / `⇧` / `⌘` / `fn` 时指针临时降到设定倍率（默认 `0.35×`），松开立即恢复，适合修图 / 狙击。
- **多鼠标独立配置（v1.2）**：每只鼠标可单独保存灵敏度/加速度，连接时自动切换；优先级：应用配置 > 鼠标配置 > 全局。
- **蓝牙鼠标电量（v1.2）**：菜单栏显示电量百分比，≤15% 弹出低电量提醒（无需额外权限）。
- **⚡ 性能优化**：滑块拖动合并 HID 写入（30ms）与配置保存（0.5s 防抖）、相同参数跳过重复写入、HID 服务查找 O(1) 缓存、事件监听按需订阅且空闲时完全卸载。
- **系统基线持久化 & 中英双语界面**：首次启动将原始系统 HID 基线持久化保存，即使异常退出也不会污染“恢复默认”；支持跟随系统 / 简体中文 / English 实时切换。

---

## 快捷预设 / Presets

| 预设 | 灵敏度 | 线性模式（关闭加速） | 说明 |
| :--- | :---: | :---: | :--- |
| **原生 / Native** | `1.00×` | 关 | 接近系统默认曲线 |
| **跟手线性 / Linear** | `2.00×` | 开 | 日常办公推荐，线性速度约 `2.4` |
| **高速灵敏 / Fast** | `1.50×` | 关 | 保留适度加速（`3.5`），适合大屏 |
| **极速大屏 / Ultra** | `3.00×` | 开 | 线性高速（约 `3.6`），多显示器快速跨屏 |

---

## 从源码编译 / Build from Source

### 系统要求
- macOS 14.0 (Sonoma) 或更高版本
- macOS Xcode Command Line Tools（`xcode-select --install`）

### 1. 编译 Universal Binary、运行测试并打包 `.app`
```bash
git clone https://github.com/Ellison-zhang/MouseSense.git
cd MouseSense
chmod +x scripts/build_app.sh scripts/install_app.sh
./scripts/build_app.sh
```
构建脚本会自动分别编译 `arm64` 与 `x86_64` 架构、运行全部 12 组单元测试、通过 `lipo` 合并为 Universal Binary，并在 `dist/MouseSense.app` 生成签名后的独立应用包。

### 2. 一键安装到 `/Applications` 并开启开机自启
```bash
./scripts/install_app.sh
```

### 3. 实机 HID 读写自检（无损，测试后自动恢复原值）
```bash
.build/direct/arm64/MouseSenseCoreTests --verify-live-hid
```

---

## 项目结构 / Architecture

```text
MouseSense/
├── Sources/
│   ├── CIOKitHID/                      # dlopen/dlsym 封装 IOKit HID、MultitouchSupport 与 CoreDock C 桥接层
│   ├── MouseSenseCore/                 # 核心逻辑：HID 控制、基线持久化、滚轮平滑/修饰/例外、Magic Mouse 触控、按键与诊断采样
│   └── MouseSense/                     # AppKit 状态栏（左键面板 / 右键菜单）、双语 UI、HUD 提示、实时诊断悬浮窗
├── Tests/
│   └── MouseSenseCoreTests/            # 单元测试与 --verify-live-hid 实机验证工具
├── Casks/
│   └── mousesense.rb                   # Homebrew Cask 安装定义
├── docs/                               # 界面截图与 GitHub Actions 发布工作流模板
├── scripts/
│   ├── build_app.sh                    # 双架构 Universal 编译、测试、图标生成与签名打包
│   ├── install_app.sh                  # 安装到 Applications 并配置 LaunchAgent
│   └── generate_icon.swift             # 生成矢量 AppIcon.icns
├── Package.swift
└── LICENSE                             # MIT License
```

---

## 卸载 / Uninstall

1. 在菜单栏点击 MouseSense 图标 → 确保勾选 **退出时恢复系统默认** → 点击 **退出**。
2. 移除开机自启与应用：
   ```bash
   launchctl bootout "gui/$(id -u)/com.mousesense.app" 2>/dev/null || true
   rm -f ~/Library/LaunchAgents/com.mousesense.app.plist
   rm -rf /Applications/MouseSense.app ~/Applications/MouseSense.app
   ```

---

## License

[MIT License](LICENSE)
