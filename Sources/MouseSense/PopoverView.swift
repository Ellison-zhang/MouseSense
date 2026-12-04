import MouseSenseCore
import SwiftUI

struct PopoverView: View {
    @ObservedObject var viewModel: MouseSenseViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var t: L10n { viewModel.l10n }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerSection
            tabPicker
            tabContent
            warningSection
            footerSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .frame(width: 368)
        .fixedSize(horizontal: false, vertical: true)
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
        HStack(spacing: 2) {
            ForEach(PopoverTab.allCases) { tab in
                let isSelected = viewModel.selectedTab == tab
                Button {
                    viewModel.selectedTab = tab
                } label: {
                    Text(tabTitle(tab))
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? selectedSegmentFill : Color.clear)
                                .shadow(
                                    color: isSelected && colorScheme == .light ? Color.black.opacity(0.10) : .clear,
                                    radius: 1.5,
                                    y: 0.5
                                )
                        )
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(segmentTrackFill)
        )
    }

    private var segmentTrackFill: Color {
        colorScheme == .dark ? Color.black.opacity(0.22) : Color.primary.opacity(0.07)
    }

    private var selectedSegmentFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.18) : Color(nsColor: .controlBackgroundColor)
    }

    private func tabTitle(_ tab: PopoverTab) -> String {
        switch tab {
        case .pointer: return t.tabPointer
        case .buttons: return t.tabButtons
        case .appsAndScroll: return t.tabAppsAndScroll
        case .settings: return t.tabSettings
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch viewModel.selectedTab {
        case .pointer:
            pointerTab
        case .buttons:
            buttonsTab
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
                    let isSelected = preset.matches(viewModel.settings) && viewModel.activeOverride == nil
                    Button {
                        viewModel.applyPreset(preset)
                    } label: {
                        Text(t.presetTitle(preset))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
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
                profileBanner(
                    icon: "app.badge.checkmark",
                    text: t.activeProfileBanner(activeProfile.appName),
                    sensitivity: activeProfile.sensitivity
                )
            } else if let deviceProfile = viewModel.activeDeviceProfile {
                profileBanner(
                    icon: "computermouse.fill",
                    text: t.activeDeviceProfileBanner(deviceProfile.deviceName),
                    sensitivity: deviceProfile.sensitivity
                )
            }

            if viewModel.isPrecisionActive {
                profileBanner(
                    icon: "scope",
                    text: t.precisionActiveBadge,
                    sensitivity: viewModel.effectiveSensitivity * viewModel.settings.precision.scale
                )
            }

            sensitivityCard
            accelerationCard
        }
    }

    /// Accent-colored status strip showing which override is currently active.
    private func profileBanner(icon: String, text: String, sensitivity: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
            Spacer()
            Text(String(format: "%.2f×", sensitivity))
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
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(t.curvedHint)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(CardBackground())
        .opacity(viewModel.settings.isEnabled ? 1.0 : 0.55)
    }

    private var accelerationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardToggleHeader(
                title: t.disableAccelTitle,
                subtitle: t.disableAccelSubtitle,
                isOn: $viewModel.settings.disableAcceleration,
                disabled: !viewModel.settings.isEnabled
            )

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
        .modifier(CardBackground())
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
                .fixedSize(horizontal: false, vertical: true)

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
                .lineLimit(1)
                .layoutPriority(1)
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
        .modifier(CardBackground())
    }

    private var scrollCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardToggleHeader(
                title: t.scrollTitle,
                subtitle: t.scrollSubtitle,
                isOn: $viewModel.settings.scroll.isEnabled
            )

            if viewModel.settings.scroll.isEnabled {
                Divider()

                accessibilityBanner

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

                Divider()

                Toggle(t.smoothScrollToggle, isOn: $viewModel.settings.scroll.smoothScrolling)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                if viewModel.settings.scroll.smoothScrolling {
                    labeledSlider(
                        t.smoothnessLabel,
                        value: $viewModel.settings.scroll.smoothness,
                        range: ScrollSettings.smoothnessRange,
                        step: 0.05,
                        format: "%.2f"
                    )
                }

                Toggle(t.wheelAccelToggle, isOn: $viewModel.settings.scroll.wheelAcceleration)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                if viewModel.settings.scroll.wheelAcceleration {
                    labeledSlider(
                        t.wheelAccelStrengthLabel,
                        value: $viewModel.settings.scroll.accelerationStrength,
                        range: ScrollSettings.accelerationStrengthRange,
                        step: 0.1,
                        format: "%.1f"
                    )
                }
            }
        }
        .modifier(CardBackground())
    }

    // MARK: - Tab: Buttons & Precision

    private var buttonsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.settings.buttons.isEnabled || viewModel.settings.precision.isEnabled {
                accessibilityBanner
            }
            buttonMappingCard
            precisionCard
        }
    }

    private var buttonMappingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardToggleHeader(
                title: t.buttonsTitle,
                subtitle: t.buttonsSubtitle,
                isOn: $viewModel.settings.buttons.isEnabled
            )

            if viewModel.settings.buttons.isEnabled {
                Divider()
                actionPicker(t.backButton, selection: $viewModel.settings.buttons.backAction)
                actionPicker(t.forwardButton, selection: $viewModel.settings.buttons.forwardAction)
                actionPicker(t.middleButton, selection: $viewModel.settings.buttons.middleAction)
            }
        }
        .modifier(CardBackground())
    }

    private var precisionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardToggleHeader(
                title: t.precisionTitle,
                subtitle: t.precisionSubtitle,
                isOn: $viewModel.settings.precision.isEnabled
            )

            if viewModel.settings.precision.isEnabled {
                Divider()
                HStack {
                    Text(t.precisionModifierLabel)
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    HStack(spacing: 2) {
                        ForEach(PrecisionModifier.allCases) { modifier in
                            let isSelected = viewModel.settings.precision.modifier == modifier
                            Button {
                                viewModel.settings.precision.modifier = modifier
                            } label: {
                                Text(modifier.symbol)
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 3)
                                    .contentShape(Rectangle())
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(isSelected ? selectedSegmentFill : Color.clear)
                                            .shadow(
                                                color: isSelected && colorScheme == .light ? Color.black.opacity(0.10) : .clear,
                                                radius: 1,
                                                y: 0.5
                                            )
                                    )
                                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(segmentTrackFill)
                    )
                    .frame(width: 190)
                }
                labeledSlider(
                    t.precisionScaleLabel,
                    value: $viewModel.settings.precision.scale,
                    range: PrecisionSettings.scaleRange,
                    step: 0.05,
                    format: "%.2f×"
                )
            }
        }
        .modifier(CardBackground())
    }

    private func cardToggleHeader(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        disabled: Bool = false
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(disabled)
        }
    }

    private func actionPicker(_ title: String, selection: Binding<MouseButtonAction>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .medium))
            Spacer()
            Picker("", selection: selection) {
                ForEach(MouseButtonAction.allCases) { action in
                    Text(t.actionName(action)).tag(action)
                }
            }
            .labelsHidden()
            .frame(width: 150)
            .controlSize(.small)
        }
    }

    /// Title + value readout + slider row used by the newer cards.
    private func labeledSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        format: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
            }
            Slider(value: value, in: range, step: step)
        }
    }

    @ViewBuilder
    private var accessibilityBanner: some View {
        if !viewModel.isAccessibilityTrusted {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                Text(t.scrollNeedAccessibility)
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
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
                        deviceRow(dev)
                    }
                    Text(t.deviceProfileHint)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Toggle(t.ignoreKeyboardsToggle, isOn: $viewModel.settings.ignoreCompositeKeyboards)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
            }
            .modifier(CardBackground())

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

                Toggle(t.showBatteryToggle, isOn: $viewModel.settings.showBatteryInMenuBar)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                Toggle(t.lowBatteryAlertToggle, isOn: $viewModel.settings.lowBatteryAlert)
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
            .modifier(CardBackground())
        }
    }

    /// One detected mouse: status, battery, transport and per-device profile actions.
    private func deviceRow(_ dev: MouseDeviceInfo) -> some View {
        let profile = viewModel.deviceProfile(for: dev)
        return HStack(spacing: 6) {
            Circle()
                .fill(Color.green)
                .frame(width: 6, height: 6)
            Text(dev.name)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
            if let battery = viewModel.battery(for: dev) {
                Label("\(battery.percent)%", systemImage: batterySymbol(battery.percent))
                    .font(.system(size: 10))
                    .foregroundStyle(battery.percent <= 15 ? Color.red : Color.secondary)
            }
            Spacer()
            if let profile {
                Text(String(format: "%.2f×", profile.sensitivity))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.accentColor)
            } else if !dev.transport.isEmpty {
                Text(dev.transport)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Button {
                viewModel.saveProfile(for: dev)
            } label: {
                Image(systemName: profile == nil ? "pin" : "arrow.triangle.2.circlepath")
                    .font(.system(size: 10))
            }
            .buttonStyle(.borderless)
            .help(profile == nil ? t.saveDeviceProfile : t.updateDeviceProfile)
            if profile != nil {
                Button {
                    viewModel.removeDeviceProfile(deviceKey: dev.stableKey)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help(t.removeDeviceProfile)
            }
        }
    }

    private func batterySymbol(_ percent: Int) -> String {
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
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

        if let tapWarning = viewModel.tapPermissionWarning, viewModel.selectedTab == .pointer {
            Label(tapWarning, systemImage: "hand.raised.fill")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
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
                Text("v1.2.0 · ⌥⌘M")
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

/// Shared rounded card styling used by the panel sections.
private struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
    }
}
