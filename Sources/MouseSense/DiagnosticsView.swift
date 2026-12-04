import AppKit
import MouseSenseCore
import SwiftUI

/// Drives live polling rate, scroll waveform, and Magic Mouse touch telemetry only while the window is open.
@MainActor
final class DiagnosticsViewModel: ObservableObject {
    @Published var pollingSnapshot: PollingRateSnapshot = PollingRateSnapshot(
        currentHz: 0,
        peakHz: 0,
        intervalMs: 0,
        speedPxPerSec: 0,
        history: Array(repeating: 0, count: PollingRateTracker.historyCapacity)
    )
    @Published var scrollBuckets: [ScrollWaveBucket] = Array(
        repeating: ScrollWaveBucket(raw: 0, smooth: 0),
        count: 90
    )
    @Published var scrollPeakMagnitude: Double = 20.0
    @Published var lastRawDelta: Double = 0
    @Published var lastSmoothDelta: Double = 0
    @Published var touchSamples: [TouchSample] = []
    @Published var isAlwaysOnTop: Bool = true {
        didSet {
            onAlwaysOnTopChanged?(isAlwaysOnTop)
        }
    }

    let appViewModel: MouseSenseViewModel
    var onAlwaysOnTopChanged: ((Bool) -> Void)?

    private var pollingTracker = PollingRateTracker()
    private var scrollBuffer = ScrollWaveformBuffer()
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var timer: Timer?
    private var isRunning = false

    init(appViewModel: MouseSenseViewModel) {
        self.appViewModel = appViewModel
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true

        let mask: NSEvent.EventTypeMask = [
            .mouseMoved,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged,
            .scrollWheel
        ]

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            Task { @MainActor in
                self?.handleEvent(event)
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            Task { @MainActor in
                self?.handleEvent(event)
            }
            return event
        }

        appViewModel.setDiagnosticsHooks(
            onScroll: { [weak self] raw, smooth in
                guard let self else { return }
                self.scrollBuffer.record(raw: raw, smooth: smooth)
                if raw != 0 { self.lastRawDelta = raw }
                if smooth != 0 { self.lastSmoothDelta = smooth }
            },
            onTouchSamples: { [weak self] samples in
                self?.touchSamples = samples
            }
        )

        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false

        timer?.invalidate()
        timer = nil

        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }

        appViewModel.clearDiagnosticsHooks()
        touchSamples = []
    }

    func reset() {
        pollingTracker.reset()
        scrollBuffer.reset()
        pollingSnapshot = PollingRateSnapshot(
            currentHz: 0,
            peakHz: 0,
            intervalMs: 0,
            speedPxPerSec: 0,
            history: Array(repeating: 0, count: PollingRateTracker.historyCapacity)
        )
        scrollBuckets = scrollBuffer.buckets
        scrollPeakMagnitude = scrollBuffer.peakMagnitude
        lastRawDelta = 0
        lastSmoothDelta = 0
    }

    /// Populates synthetic samples for offline UI snapshot verification.
    func applyPreviewData(
        polling: PollingRateSnapshot,
        buckets: [ScrollWaveBucket],
        touches: [TouchSample]
    ) {
        self.pollingSnapshot = polling
        self.scrollBuckets = buckets
        self.scrollPeakMagnitude = max(
            20.0,
            buckets.reduce(0.0) { max($0, max(abs($1.raw), abs($1.smooth))) }
        )
        self.lastRawDelta = buckets.last(where: { $0.raw != 0 })?.raw ?? 0
        self.lastSmoothDelta = buckets.last(where: { $0.smooth != 0 })?.smooth ?? 0
        self.touchSamples = touches
    }

    private func handleEvent(_ event: NSEvent) {
        switch event.type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            pollingTracker.recordMove(
                timestamp: event.timestamp,
                deltaX: event.deltaX,
                deltaY: event.deltaY
            )
        case .scrollWheel:
            if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == mouseSenseSyntheticEventMarker {
                return
            }
            if event.hasPreciseScrollingDeltas {
                let delta = event.scrollingDeltaY
                scrollBuffer.record(raw: 0, smooth: delta)
                if delta != 0 { lastSmoothDelta = delta }
            } else {
                let raw = event.scrollingDeltaY * appViewModel.settings.scroll.stepSize
                scrollBuffer.record(raw: raw, smooth: 0)
                if raw != 0 { lastRawDelta = raw }
            }
        default:
            break
        }
    }

    private func tick() {
        pollingSnapshot = pollingTracker.sample(now: ProcessInfo.processInfo.systemUptime)
        scrollBuckets = scrollBuffer.advanceBucket()
        scrollPeakMagnitude = scrollBuffer.peakMagnitude
    }
}

/// Real-time diagnostics panel rendering polling rate, scroll waveform, and Magic Mouse touch surface.
struct DiagnosticsView: View {
    @ObservedObject var viewModel: DiagnosticsViewModel
    @ObservedObject var appViewModel: MouseSenseViewModel

    private var t: L10n { appViewModel.l10n }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerBar
            pollingCard
            scrollCard
            touchPadCard
        }
        .padding(14)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.16))
                    .frame(width: 30, height: 30)
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(t.diagTitle)
                    .font(.system(size: 13, weight: .semibold))
                Text(appViewModel.activeDeviceSummary)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Toggle(t.diagAlwaysOnTop, isOn: $viewModel.isAlwaysOnTop)
                .toggleStyle(.checkbox)
                .font(.system(size: 11))

            Button(t.diagReset) {
                viewModel.reset()
            }
            .font(.system(size: 11))
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var pollingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(t.diagPollingTitle, systemImage: "speedometer")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(viewModel.pollingSnapshot.currentHz) Hz")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                    .foregroundStyle(Color.accentColor)
            }

            HStack(spacing: 8) {
                metricPill(
                    label: t.diagPeakLabel,
                    value: "\(viewModel.pollingSnapshot.peakHz) Hz"
                )
                metricPill(
                    label: t.diagIntervalLabel,
                    value: viewModel.pollingSnapshot.intervalMs > 0
                        ? String(format: "%.1f ms", viewModel.pollingSnapshot.intervalMs)
                        : "—"
                )
                metricPill(
                    label: t.diagSpeedLabel,
                    value: viewModel.pollingSnapshot.speedPxPerSec > 0
                        ? String(format: "%.0f px/s", viewModel.pollingSnapshot.speedPxPerSec)
                        : "0 px/s"
                )
            }

            ZStack {
                Canvas { context, size in
                    let history = viewModel.pollingSnapshot.history
                    let maxHz = max(250.0, Double(viewModel.pollingSnapshot.peakHz), history.max() ?? 0)
                    let guideColor = Color.primary.opacity(0.08)

                    for ratio in [0.5, 1.0] {
                        let y = size.height * (1.0 - ratio)
                        var guide = Path()
                        guide.move(to: CGPoint(x: 0, y: max(0.5, y)))
                        guide.addLine(to: CGPoint(x: size.width, y: max(0.5, y)))
                        context.stroke(guide, with: .color(guideColor), lineWidth: 1)
                    }

                    guard history.count > 1 else { return }
                    let stepX = size.width / CGFloat(history.count - 1)
                    var line = Path()
                    var area = Path()

                    for (idx, val) in history.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let norm = min(max(val / maxHz, 0), 1)
                        let y = size.height - CGFloat(norm) * (size.height - 4) - 2
                        let pt = CGPoint(x: x, y: y)
                        if idx == 0 {
                            line.move(to: pt)
                            area.move(to: CGPoint(x: x, y: size.height))
                            area.addLine(to: pt)
                        } else {
                            line.addLine(to: pt)
                            area.addLine(to: pt)
                        }
                    }
                    area.addLine(to: CGPoint(x: size.width, y: size.height))
                    area.closeSubpath()

                    context.fill(
                        area,
                        with: .linearGradient(
                            Gradient(colors: [Color.accentColor.opacity(0.32), Color.accentColor.opacity(0.02)]),
                            startPoint: CGPoint(x: 0, y: 0),
                            endPoint: CGPoint(x: 0, y: size.height)
                        )
                    )
                    context.stroke(line, with: .color(Color.accentColor), lineWidth: 1.8)
                }
                .frame(height: 68)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )

                if viewModel.pollingSnapshot.peakHz == 0 {
                    Text(t.diagMoveHint)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .modifier(DiagCardStyle())
    }

    private var scrollCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(t.diagScrollTitle, systemImage: "waveform.path.ecg")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        Circle().fill(Color.orange).frame(width: 6, height: 6)
                        Text(t.diagRawLegend)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 4) {
                        Circle().fill(Color.accentColor).frame(width: 6, height: 6)
                        Text(t.diagSmoothLegend)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Canvas { context, size in
                let buckets = viewModel.scrollBuckets
                let peak = max(20.0, viewModel.scrollPeakMagnitude)
                let midY = size.height / 2.0

                var zeroLine = Path()
                zeroLine.move(to: CGPoint(x: 0, y: midY))
                zeroLine.addLine(to: CGPoint(x: size.width, y: midY))
                context.stroke(zeroLine, with: .color(Color.primary.opacity(0.10)), lineWidth: 1)

                guard buckets.count > 1 else { return }
                let stepX = size.width / CGFloat(buckets.count - 1)
                let barWidth = max(2.0, stepX * 0.65)
                let maxAmplitude = midY - 4

                var smoothLine = Path()
                var smoothFill = Path()

                for (idx, bucket) in buckets.enumerated() {
                    let x = CGFloat(idx) * stepX

                    if abs(bucket.raw) > 0.1 {
                        let ratio = min(max(bucket.raw / peak, -1), 1)
                        let yTip = midY - CGFloat(ratio) * maxAmplitude
                        let rect = CGRect(
                            x: x - barWidth / 2,
                            y: min(midY, yTip),
                            width: barWidth,
                            height: max(2.0, abs(yTip - midY))
                        )
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(Color.orange.opacity(0.75)))
                    }

                    let smoothRatio = min(max(bucket.smooth / peak, -1), 1)
                    let smoothY = midY - CGFloat(smoothRatio) * maxAmplitude
                    let pt = CGPoint(x: x, y: smoothY)
                    if idx == 0 {
                        smoothLine.move(to: pt)
                        smoothFill.move(to: CGPoint(x: x, y: midY))
                        smoothFill.addLine(to: pt)
                    } else {
                        smoothLine.addLine(to: pt)
                        smoothFill.addLine(to: pt)
                    }
                }
                smoothFill.addLine(to: CGPoint(x: size.width, y: midY))
                smoothFill.closeSubpath()

                context.fill(smoothFill, with: .color(Color.accentColor.opacity(0.16)))
                context.stroke(smoothLine, with: .color(Color.accentColor), lineWidth: 1.8)
            }
            .frame(height: 92)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )

            HStack {
                Text(String(format: "%@: %+.1f px", t.diagRawLegend, viewModel.lastRawDelta))
                    .foregroundStyle(.orange)
                Spacer()
                Text(String(format: "%@: %+.1f px", t.diagSmoothLegend, viewModel.lastSmoothDelta))
                    .foregroundStyle(Color.accentColor)
            }
            .font(.system(size: 10, design: .monospaced))
        }
        .modifier(DiagCardStyle())
    }

    private var touchPadCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(t.diagTouchTitle, systemImage: "hand.point.up.left")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(t.magicMouseLiveFingers(viewModel.touchSamples.count))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(
                            viewModel.touchSamples.count >= 3
                                ? Color.accentColor.opacity(0.18)
                                : Color.primary.opacity(0.07)
                        )
                    )
                    .foregroundStyle(viewModel.touchSamples.count >= 3 ? Color.accentColor : Color.secondary)
            }

            HStack(spacing: 14) {
                Canvas { context, size in
                    let bodyRect = CGRect(x: 2, y: 2, width: size.width - 4, height: size.height - 4)
                    let shell = Path(roundedRect: bodyRect, cornerRadius: 24)
                    context.fill(shell, with: .color(Color.primary.opacity(0.05)))
                    context.stroke(shell, with: .color(Color.primary.opacity(0.18)), lineWidth: 1.2)

                    var seam = Path()
                    seam.move(to: CGPoint(x: 10, y: size.height * 0.34))
                    seam.addLine(to: CGPoint(x: size.width - 10, y: size.height * 0.34))
                    context.stroke(seam, with: .color(Color.primary.opacity(0.08)), lineWidth: 1)

                    for sample in viewModel.touchSamples {
                        let px = CGFloat(min(max(sample.x, 0.05), 0.95)) * size.width
                        let py = CGFloat(1.0 - min(max(sample.y, 0.05), 0.95)) * size.height
                        let glowRect = CGRect(x: px - 8, y: py - 8, width: 16, height: 16)
                        let dotRect = CGRect(x: px - 4, y: py - 4, width: 8, height: 8)
                        context.fill(Path(ellipseIn: glowRect), with: .color(Color.accentColor.opacity(0.28)))
                        context.fill(Path(ellipseIn: dotRect), with: .color(Color.accentColor))
                    }
                }
                .frame(width: 58, height: 102)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(appViewModel.magicMouseTouchDeviceCount > 0 ? Color.green : Color.orange)
                            .frame(width: 6, height: 6)
                        Text(appViewModel.magicMouseTouchDeviceCount > 0 ? t.magicMouseConnectedBadge : t.diagNoTouch)
                            .font(.system(size: 10.5))
                            .foregroundStyle(appViewModel.magicMouseTouchDeviceCount > 0 ? Color.secondary : Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if viewModel.touchSamples.isEmpty {
                        Text("—")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    } else {
                        ForEach(Array(viewModel.touchSamples.prefix(4).enumerated()), id: \.offset) { idx, pt in
                            Text(String(format: "#%d  x: %.2f  y: %.2f", idx + 1, pt.x, pt.y))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.primary)
                        }
                    }

                    if let gestureLabel = appViewModel.lastMagicMouseGestureLabel {
                        Text(gestureLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .modifier(DiagCardStyle())
    }

    private func metricPill(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .font(.system(size: 10))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }
}

private struct DiagCardStyle: ViewModifier {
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

/// Manages the floating Real-Time Diagnostics window lifecycle (starts monitors on show, stops on close).
@MainActor
final class DiagnosticsWindowController: NSObject, NSWindowDelegate {
    private let viewModel: DiagnosticsViewModel
    private let appViewModel: MouseSenseViewModel
    private var window: NSWindow?

    init(appViewModel: MouseSenseViewModel) {
        self.appViewModel = appViewModel
        self.viewModel = DiagnosticsViewModel(appViewModel: appViewModel)
        super.init()
        self.viewModel.onAlwaysOnTopChanged = { [weak self] onTop in
            self?.window?.level = onTop ? .floating : .normal
        }
    }

    func show() {
        let targetWindow: NSWindow
        if let existing = window {
            targetWindow = existing
        } else {
            let content = DiagnosticsView(viewModel: viewModel, appViewModel: appViewModel)
            let hosting = NSHostingController(rootView: content)
            hosting.sizingOptions = .preferredContentSize
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 470),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            w.title = appViewModel.l10n.diagTitle
            w.contentViewController = hosting
            w.isReleasedWhenClosed = false
            w.level = viewModel.isAlwaysOnTop ? .floating : .normal
            w.delegate = self
            w.center()
            self.window = w
            targetWindow = w
        }

        targetWindow.title = appViewModel.l10n.diagTitle
        viewModel.start()
        NSApp.activate(ignoringOtherApps: true)
        targetWindow.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
        viewModel.stop()
    }

    func windowWillClose(_ notification: Notification) {
        viewModel.stop()
    }
}
