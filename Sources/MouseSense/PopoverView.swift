import MouseSenseCore
import SwiftUI

struct PopoverView: View {
    @ObservedObject var viewModel: MouseSenseViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            presetSection
            sensitivityCard
            accelerationCard
            warningSection
            footerSection
        }
        .padding(14)
        .frame(width: 336)
        .background(.regularMaterial)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(viewModel.settings.isEnabled ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.12))
                    .frame(width: 32, height: 32)
                Image(systemName: viewModel.settings.isEnabled ? "computermouse.fill" : "computermouse")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(viewModel.settings.isEnabled ? Color.accentColor : Color.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("MouseSense")
                    .font(.system(size: 14, weight: .semibold))
                HStack(spacing: 5) {
                    Circle()
                        .fill(viewModel.hasDetectedMouse ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)
                    Text(viewModel.activeDeviceSummary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Toggle("", isOn: $viewModel.settings.isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("启用或暂停 MouseSense 指针调节")
        }
    }

    // MARK: - Presets

    private var presetSection: some View {
        HStack(spacing: 6) {
            ForEach(MousePreset.allCases) { preset in
                let isSelected = preset.matches(viewModel.settings)
                Button {
                    viewModel.applyPreset(preset)
                } label: {
                    Text(preset.title)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                        )
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Sensitivity Card

    private var sensitivityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("指针灵敏度", systemImage: "gauge.with.needle")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(String(format: "%.2f×", viewModel.settings.sensitivity))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.accentColor.opacity(0.14))
                    )
                    .foregroundStyle(Color.accentColor)
            }

            Slider(
                value: $viewModel.settings.sensitivity,
                in: MouseSettings.sensitivityRange,
                step: 0.05
            )
            .disabled(!viewModel.settings.isEnabled)

            HStack {
                Text("0.10× 精细")
                Spacer()
                Text("1.00× 适中")
                Spacer()
                Text("5.00× 极速")
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)

            if viewModel.settings.disableAcceleration {
                let effective = viewModel.lastReport?.effectiveLinearAcceleration
                    ?? SensitivityMath.linearAcceleration(baselineAccel: 1.2, sensitivity: viewModel.settings.sensitivity)
                Text(String(format: "线性模式：同步映射 HID 线性速度（当前约 %.1f），不影响触控板", effective))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            } else {
                Text("直接调节鼠标 HID 参数，不影响 MacBook 触控板")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
        )
        .opacity(viewModel.settings.isEnabled ? 1.0 : 0.55)
    }

    // MARK: - Acceleration Card

    private var accelerationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $viewModel.settings.disableAcceleration) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("关闭指针加速度（线性模式）")
                        .font(.system(size: 12, weight: .semibold))
                    Text("消除“慢移发沉、快甩加速”，接近 Windows 跟手体验")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!viewModel.settings.isEnabled)

            if !viewModel.settings.disableAcceleration {
                Divider()
                    .padding(.vertical, 2)

                HStack {
                    Text("加速度强度")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(String(format: "%.1f", viewModel.settings.acceleration))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                        )
                }

                Slider(
                    value: $viewModel.settings.acceleration,
                    in: MouseSettings.accelerationRange,
                    step: 0.1
                )
                .disabled(!viewModel.settings.isEnabled)

                HStack {
                    Text("0.0 平缓")
                    Spacer()
                    Text("3.0 系统上限")
                    Spacer()
                    Text("10.0 突破增强")
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
        )
        .opacity(viewModel.settings.isEnabled ? 1.0 : 0.55)
    }

    // MARK: - Warnings

    @ViewBuilder
    private var warningSection: some View {
        if let warnings = viewModel.lastReport?.warnings, !warnings.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.orange.opacity(0.12))
            )
        }

        if let launchErr = viewModel.launchAgentError {
            Label(launchErr, systemImage: "exclamationmark.circle.fill")
                .font(.system(size: 10))
                .foregroundStyle(.red)
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Toggle(
                    "开机自启",
                    isOn: Binding(
                        get: { viewModel.launchAtLogin },
                        set: { viewModel.setLaunchAtLogin($0) }
                    )
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 11))

                Toggle("退出恢复默认", isOn: $viewModel.settings.restoreOnQuit)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                Spacer()
            }

            Divider()

            HStack {
                Button {
                    viewModel.refreshDevices()
                } label: {
                    Label("刷新设备", systemImage: "arrow.clockwise")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)

                Spacer()

                Button("恢复默认") {
                    viewModel.resetToDefaults()
                }
                .font(.system(size: 11))
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("退出") {
                    viewModel.quitApp()
                }
                .font(.system(size: 11))
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }
}
