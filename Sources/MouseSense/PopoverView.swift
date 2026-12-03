import MouseSenseCore
import SwiftUI

struct PopoverView: View {
    @ObservedObject var viewModel: MouseSenseViewModel

    private var t: L10n { viewModel.l10n }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerSection
            tabPicker
            tabContent
            warningSection
            footerSection
        }
        .padding(14)
        .frame(width: 356)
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
                .help(t.toggleHelp)
        }
    }

    private var tabPicker: some View {
        Picker("", selection: $viewModel.selectedTab) {
            Text(t.tabPointer).tag(PopoverTab.pointer)
            Text(t.tabAppsAndScroll).tag(PopoverTab.appsAndScroll)
            Text(t.tabSettings).tag(PopoverTab.settings)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    @ViewBuilder
    private var tabContent: some View {
        switch viewModel.selectedTab {
        case .pointer:
            pointerTab
        case .appsAndScroll:
            appsAndScrollTab
        case .settings:
            settingsTab
        }
    }

    // MARK: - Tab 1: Pointer

    private var pointerTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(MousePreset.allCases) { preset in
                    let isSelected = preset.matches(viewModel.settings) && viewModel.activeMatchedProfile == nil
                    Button {
                        viewModel.applyPreset(preset)
                    } label: {
                        Text(t.presetTitle(preset))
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

            if let activeProfile = viewModel.activeMatchedProfile {
                HStack(spacing: 6) {
                    Image(systemName: "app.badge.checkmark")
                        .font(.system(size: 11))
                    Text(t.activeProfileBanner(activeProfile.appName))
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Text(String(format: "%.2f×", activeProfile.sensitivity))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                )
                .foregroundStyle(Color.accentColor)
            }

            sensitivityCard
            accelerationCard
        }
    }

    private var sensitivityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(t.sensitivityTitle, systemImage: "gauge.with.needle")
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
                Text(t.sensMinTick)
                Spacer()
                Text(t.sensMidTick)
                Spacer()
                Text(t.sensMaxTick)
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)

            if viewModel.effectiveDisableAcceleration {
                let effective = viewModel.lastReport?.effectiveLinearAcceleration
                    ?? SensitivityMath.linearAcceleration(baselineAccel: 1.2, sensitivity: viewModel.effectiveSensitivity)
                Text(t.linearHint(effective))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            } else {
                Text(t.curvedHint)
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

    private var accelerationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $viewModel.settings.disableAcceleration) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.disableAccelTitle)
                        .font(.system(size: 12, weight: .semibold))
                    Text(t.disableAccelSubtitle)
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
                    Text(t.accelStrength)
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
                    Text(t.accelMinTick)
                    Spacer()
                    Text(t.accelSysTick)
                    Spacer()
                    Text(t.accelMaxTick)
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

    // MARK: - Tab 2: Per-App & Scroll

    private var appsAndScrollTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            perAppCard
            scrollCard
        }
    }

    private var perAppCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(t.perAppTitle, systemImage: "macwindow.on.rectangle")
                .font(.system(size: 12, weight: .semibold))
            Text(t.perAppSubtitle)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.currentAppLabel)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text(viewModel.frontmostApp?.appName ?? t.noFrontApp)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                Spacer()
                let hasProfile = viewModel.frontmostApp.map { app in
                    viewModel.settings.appProfiles.contains { $0.bundleID == app.bundleID }
                } ?? false
                Button(hasProfile ? t.updateForCurrentApp : t.saveForCurrentApp) {
                    viewModel.saveProfileForCurrentApp()
                }
                .font(.system(size: 11))
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(viewModel.frontmostApp == nil)
            }

            if viewModel.settings.appProfiles.isEmpty {
                Text(t.noSavedProfiles)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            } else {
                Divider()
                VStack(spacing: 5) {
                    ForEach(viewModel.settings.appProfiles) { profile in
                        HStack(spacing: 6) {
                            Text(profile.appName)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Text(String(format: "%.2f×", profile.sensitivity))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Text(profile.disableAcceleration ? (t.isChinese ? "线性" : "Linear") : String(format: "%.1f", profile.acceleration))
                                .font(.system(size: 10))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.primary.opacity(0.07)))
                            Button {
                                viewModel.removeProfile(bundleID: profile.bundleID)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
        )
    }

    private var scrollCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $viewModel.settings.scroll.isEnabled) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.scrollTitle)
                        .font(.system(size: 12, weight: .semibold))
                    Text(t.scrollSubtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            if viewModel.settings.scroll.isEnabled {
                Divider()

                if !viewModel.isAccessibilityTrusted {
                    HStack(spacing: 6) {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                        Text(t.scrollNeedAccessibility)
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(t.scrollGrantPermission) {
                            viewModel.requestAccessibilityPermission()
                        }
                        .font(.system(size: 10))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        Button(t.scrollRecheck) {
                            viewModel.refreshAccessibilityStatus()
                        }
                        .font(.system(size: 10))
                        .buttonStyle(.borderless)
                    }
                } else {
                    Label(t.scrollPermissionGranted, systemImage: "checkmark.shield.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.green)
                }

                Toggle(t.scrollReverseToggle, isOn: $viewModel.settings.scroll.reverseDirection)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                HStack {
                    Text(t.scrollSpeedLabel)
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Text(String(format: "%.1f×", viewModel.settings.scroll.speedMultiplier))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                }
                Slider(
                    value: $viewModel.settings.scroll.speedMultiplier,
                    in: ScrollSettings.speedRange,
                    step: 0.1
                )
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
        )
    }

    // MARK: - Tab 3: Settings

    private var settingsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(t.devicesSectionTitle, systemImage: "computermouse")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button {
                        viewModel.refreshDevices()
                    } label: {
                        Label(t.refreshDevices, systemImage: "arrow.clockwise")
                            .font(.system(size: 10))
                    }
                    .buttonStyle(.borderless)
                }

                if viewModel.devices.isEmpty {
                    Text(t.noMouseDetected)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.devices) { dev in
                        HStack {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 6, height: 6)
                            Text(dev.name)
                                .font(.system(size: 11, weight: .medium))
                            Spacer()
                            if !dev.transport.isEmpty {
                                Text(dev.transport)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Toggle(t.ignoreKeyboardsToggle, isOn: $viewModel.settings.ignoreCompositeKeyboards)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )

            VStack(alignment: .leading, spacing: 8) {
                Label(t.generalSectionTitle, systemImage: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .semibold))

                Toggle(t.hotkeyToggle, isOn: $viewModel.settings.globalHotkeyEnabled)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                Toggle(
                    t.launchAtLogin,
                    isOn: Binding(
                        get: { viewModel.launchAtLogin },
                        set: { viewModel.setLaunchAtLogin($0) }
                    )
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 11))

                Toggle(t.restoreOnQuit, isOn: $viewModel.settings.restoreOnQuit)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                HStack {
                    Text(t.languageLabel)
                        .font(.system(size: 11))
                    Spacer()
                    Picker("", selection: $viewModel.settings.language) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(t.languageName(lang)).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 118)
                    .controlSize(.small)
                }

                HStack {
                    Spacer()
                    Button(t.resetBaselineButton) {
                        viewModel.recaptureBaseline()
                    }
                    .font(.system(size: 10))
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
        }
    }

    // MARK: - Warnings & Footer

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

    private var footerSection: some View {
        VStack(spacing: 8) {
            Divider()
            HStack {
                Text("v1.1.0 · ⌥⌘M")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)

                Spacer()

                Button(t.resetDefaults) {
                    viewModel.resetToDefaults()
                }
                .font(.system(size: 11))
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(t.quit) {
                    viewModel.quitApp()
                }
                .font(.system(size: 11))
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }
}
