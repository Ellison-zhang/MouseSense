import AppKit
import Combine
import MouseSenseCore
import SwiftUI

@main
struct MouseSenseApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var viewModel: MouseSenseViewModel!
    private var diagnosticsController: DiagnosticsWindowController!
    private var eventMonitor: Any?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        viewModel = MouseSenseViewModel()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusButtonClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            updateStatusIcon(enabled: viewModel.settings.isEnabled)
        }

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        diagnosticsController = DiagnosticsWindowController(appViewModel: viewModel)
        let hostingController = NSHostingController(
            rootView: PopoverView(
                viewModel: viewModel,
                onOpenDiagnostics: { [weak self] in
                    self?.openDiagnostics()
                }
            )
        )
        hostingController.sizingOptions = .preferredContentSize
        popover.contentViewController = hostingController

        viewModel.$settings
            .map(\.isEnabled)
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.updateStatusIcon(enabled: enabled)
            }
            .store(in: &cancellables)

        viewModel.$batteries
            .combineLatest(viewModel.$settings.map(\.showBatteryInMenuBar).removeDuplicates())
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.updateBatteryTitle()
            }
            .store(in: &cancellables)
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopOutsideClickMonitor()
        diagnosticsController?.close()
        viewModel.handleQuit()
    }

    @objc private func handleStatusButtonClick(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }
        let isRightClick = event.type == .rightMouseUp
            || (event.type == .leftMouseUp && event.modifierFlags.contains(.control))
        if isRightClick {
            closePopover()
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            closePopover()
        } else {
            viewModel.refreshDevices()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            startOutsideClickMonitor()
        }
    }

    private func closePopover() {
        popover.performClose(nil)
        stopOutsideClickMonitor()
    }

    private func showContextMenu() {
        let t = viewModel.l10n
        let menu = NSMenu()

        let toggleTitle = viewModel.settings.isEnabled ? t.menuPause : t.menuEnable
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(menuToggleEnabled), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        let header = NSMenuItem(title: t.menuPresetsHeader, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for preset in MousePreset.allCases {
            let title = String(format: "%@ (%.2f×)", t.presetTitle(preset), preset.sensitivity)
            let item = NSMenuItem(title: title, action: #selector(menuSelectPreset(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.rawValue
            item.state = preset.matches(viewModel.settings) ? .on : .off
            menu.addItem(item)
        }

        let cycleItem = NSMenuItem(title: t.menuCyclePreset, action: #selector(menuCyclePreset), keyEquivalent: "")
        cycleItem.target = self
        menu.addItem(cycleItem)

        menu.addItem(.separator())

        let openItem = NSMenuItem(title: t.menuOpenPanel, action: #selector(menuOpenPanel), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let diagItem = NSMenuItem(title: t.menuDiagnostics, action: #selector(menuOpenDiagnostics), keyEquivalent: "")
        diagItem.target = self
        menu.addItem(diagItem)

        let resetItem = NSMenuItem(title: t.resetDefaults, action: #selector(menuResetDefaults), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: t.quit, action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuToggleEnabled() {
        viewModel.settings.isEnabled.toggle()
    }

    @objc private func menuSelectPreset(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let preset = MousePreset(rawValue: raw) else {
            return
        }
        viewModel.applyPreset(preset, showHUD: true)
    }

    @objc private func menuCyclePreset() {
        viewModel.cycleNextPreset(showHUD: true)
    }

    @objc private func menuOpenPanel() {
        togglePopover()
    }

    @objc private func menuOpenDiagnostics() {
        openDiagnostics()
    }

    private func openDiagnostics() {
        closePopover()
        diagnosticsController.show()
    }

    @objc private func menuResetDefaults() {
        viewModel.resetToDefaults()
    }

    @objc private func menuQuit() {
        viewModel.quitApp()
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                if self?.popover.isShown == true {
                    self?.closePopover()
                }
            }
        }
    }

    private func stopOutsideClickMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    /// Shows the lowest connected mouse battery percentage next to the menu bar icon.
    private func updateBatteryTitle() {
        guard let button = statusItem.button else { return }
        guard viewModel.settings.showBatteryInMenuBar, let battery = viewModel.primaryBattery else {
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
            return
        }
        let color: NSColor = battery.percent <= 15 ? .systemRed : .labelColor
        button.attributedTitle = NSAttributedString(
            string: " \(battery.percent)%",
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                .foregroundColor: color
            ]
        )
        button.imagePosition = .imageLeft
    }

    private func updateStatusIcon(enabled: Bool) {
        guard let button = statusItem.button else { return }
        let symbolName = enabled ? "computermouse.fill" : "computermouse"
        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "MouseSense")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.alphaValue = enabled ? 1.0 : 0.55
        button.toolTip = enabled ? "MouseSense" : "MouseSense (Paused)"
    }
}
