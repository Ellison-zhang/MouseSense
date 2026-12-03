# MouseSense

轻量级、原生的 macOS 菜单栏鼠标灵敏度与指针加速度调节工具（Swift / AppKit / SwiftUI / IOKit）。  
*A lightweight native macOS menu bar utility for mouse sensitivity and pointer acceleration control without Accessibility permissions.*

---

## 界面预览 / Screenshots

| 跟手线性模式（关闭指针加速度） | 自定义加速曲线模式 |
| :---: | :---: |
| <img src="docs/screenshot-linear.png" width="340" alt="MouseSense 线性模式"> | <img src="docs/screenshot-curved.png" width="340" alt="MouseSense 加速曲线模式"> |

---

## 直接下载 / Download

前往 [Releases 页面](https://github.com/Ellison-zhang/MouseSense/releases/latest) 下载编译好的安装包 `MouseSense-v1.0.0-arm64.zip`（适用于 Apple Silicon `arm64` / macOS 14+）：

1. 解压得到 `MouseSense.app`，拖入 `/Applications`（应用程序）文件夹。
2. 因应用为本地自签名（Ad-hoc），若系统提示“无法验证开发者”，在终端执行以下命令清除隔离属性后即可正常打开：
   ```bash
   xattr -cr /Applications/MouseSense.app
   open /Applications/MouseSense.app
   ```

---

## 核心特性 / Features

- **指针灵敏度调节（`0.10×` – `5.00×`）**：突破 macOS 系统滑块限制，支持低至 `0.10×` 的精细微调与高达 `5.00×` 的大屏快速移动。
- **关闭指针加速度（线性模式）**：切换 macOS `HIDUseLinearScalingMouseAcceleration` 并同步映射线性速度，消除“慢移发沉、快甩加速”，带来接近 Windows 的 1:1 跟手手感。
- **加速度强度调节（`0.0` – `10.0`）**：在保留加速曲线时，可突破 macOS 系统设置最高 `3.0` 的上限。
- **兼容 Magic Mouse 2 与第三方鼠标**：针对 `HIDPointerResolution` 被苹果驱动锁定的设备（如 Magic Mouse 2）自动切换至 `HIDMouseAcceleration` 缩放；支持 `HIDPointerResolution` 的 USB/蓝牙鼠标则优先调节硬件分辨率。
- **严格隔离内置触控板**：自动过滤 `HIDTrackpadAcceleration` 与 MacBook 内置触控板服务，只作用于外接鼠标。
- **零权限 & 自动恢复**：无需开启“辅助功能”权限；支持热插拔与睡眠唤醒自动重应用、退出自动恢复系统默认设置、开机自启（LaunchAgent）。

---

## 快捷预设 / Presets

| 预设 | 灵敏度 | 线性模式（关闭加速） | 说明 |
| :--- | :---: | :---: | :--- |
| **原生** | `1.00×` | 关 | 接近系统默认曲线 |
| **跟手线性** | `2.00×` | 开 | 日常办公推荐，线性速度约 `2.4` |
| **高速灵敏** | `1.50×` | 关 | 保留适度加速（`3.5`），适合大屏 |
| **极速大屏** | `3.00×` | 开 | 线性高速（约 `3.6`），多显示器快速跨屏 |

---

## 编译与安装 / Build & Install

### 系统要求
- macOS 14.0 (Sonoma) 或更高版本（Apple Silicon `arm64`）
- macOS Xcode Command Line Tools（`xcode-select --install`）

### 1. 编译、运行测试并打包 `.app`
```bash
git clone https://github.com/Ellison-zhang/MouseSense.git
cd MouseSense
chmod +x scripts/build_app.sh scripts/install_app.sh
./scripts/build_app.sh
```
构建完成后会运行全部单元测试，并在 `dist/MouseSense.app` 生成签名后的独立应用包。

### 2. 一键安装到 `/Applications` 并开启开机自启
```bash
./scripts/install_app.sh
```
运行后点击顶部菜单栏右侧的**鼠标图标**即可使用。

### 3. 实机 HID 读写自检（无损，测试后自动恢复原值）
```bash
.build/direct/MouseSenseCoreTests --verify-live-hid
```

---

## 项目结构 / Architecture

```text
MouseSense/
├── Sources/
│   ├── CIOKitHID/              # dlopen/dlsym 封装 IOKit HID EventSystem C 桥接层
│   ├── MouseSenseCore/         # 核心逻辑：设备识别、HID 属性控制、线性换算、配置持久化、热插拔监听
│   └── MouseSense/             # AppKit NSStatusItem + SwiftUI 菜单栏控制面板
├── Tests/
│   └── MouseSenseCoreTests/    # 单元测试与 --verify-live-hid 实机验证工具
├── docs/                       # 界面预览截图
├── scripts/
│   ├── build_app.sh            # 编译、测试、生成图标并打包签名 .app
│   ├── install_app.sh          # 安装到 Applications 并配置 LaunchAgent
│   └── generate_icon.swift     # 生成矢量 AppIcon.icns
├── Package.swift
└── LICENSE                     # MIT License
```

### 工作原理
MouseSense 通过 `IOKit` 的 `IOHIDEventSystemClient` 与 `IOHIDServiceClient` 接口直接读写当前会话的指针参数：
- `HIDUseLinearScalingMouseAcceleration`：开关线性缩放模式。
- `HIDMouseAcceleration`：控制整体鼠标指针增益（支持超越系统面板 `3.0` 上限，并在 Magic Mouse 2 与线性模式下承担统一速度映射）。
- `HIDPointerResolution`：在非锁定外接鼠标上以 `16.16` 定点数形式调节指针分辨率，始终基于首次记录的原始基线换算，避免多次调整产生数值漂移。

---

## 卸载 / Uninstall

1. 在菜单栏点击 MouseSense 图标 → 确保勾选 **退出恢复默认** → 点击 **退出**。
2. 移除开机自启与应用：
   ```bash
   launchctl bootout "gui/$(id -u)/com.mousesense.app" 2>/dev/null || true
   rm -f ~/Library/LaunchAgents/com.mousesense.app.plist
   rm -rf /Applications/MouseSense.app ~/Applications/MouseSense.app
   ```

---

## License

[MIT License](LICENSE)
