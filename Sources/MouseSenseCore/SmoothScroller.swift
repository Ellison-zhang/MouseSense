import AppKit
import ApplicationServices
import Foundation

/// Marker written into `eventSourceUserData` of synthetic events so our own tap ignores them.
public let mouseSenseSyntheticEventMarker: Int64 = 0x4D53_454E // "MSEN"

/// Converts discrete wheel impulses into frame-rate-independent eased pixel scroll events
/// on a dedicated `.userInteractive` queue synced to the display's maximum refresh rate.
final class SmoothScroller {
    private let queue = DispatchQueue(label: "com.mousesense.smooth-scroller", qos: .userInteractive)
    private var frameInterval: TimeInterval = 1.0 / 120.0
    private var duration: Double = 0.30
    private var remainingX: Double = 0
    private var remainingY: Double = 0
    private var carryX: Double = 0
    private var carryY: Double = 0
    private var activeClearFlags: CGEventFlags = []
    private var lastTickTime: TimeInterval = 0
    private var timer: DispatchSourceTimer?
    private let source = CGEventSource(stateID: .hidSystemState)
    private var screenObserver: NSObjectProtocol?
    private var onEmit: ((Double) -> Void)?

    init() {
        refreshDisplayRateOnMain()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.applyMainScreenRefreshRate()
        }
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        timer?.cancel()
        timer = nil
    }

    func setDiagnosticEmitHandler(_ handler: ((Double) -> Void)?) {
        queue.async { [weak self] in
            self?.onEmit = handler
        }
    }

    func updateDuration(_ duration: Double) {
        let clamped = ScrollMath.clamp(duration, to: ScrollSettings.durationRange)
        queue.async { [weak self] in
            self?.duration = clamped
        }
    }

    /// Queues a scroll impulse in pixels (positive Y = content moves down like a wheel-up notch).
    func add(dx: Double, dy: Double, clearFlags: CGEventFlags = []) {
        queue.async { [weak self] in
            guard let self else { return }
            self.remainingX = ScrollMath.accumulate(remaining: self.remainingX, impulse: dx)
            self.remainingY = ScrollMath.accumulate(remaining: self.remainingY, impulse: dy)
            self.activeClearFlags = clearFlags
            self.startTimerIfNeeded()
        }
    }

    /// Cancels any in-flight glide immediately.
    func stop() {
        queue.async { [weak self] in
            self?.resetState()
        }
    }

    private func resetState() {
        timer?.cancel()
        timer = nil
        remainingX = 0
        remainingY = 0
        carryX = 0
        carryY = 0
        activeClearFlags = []
        lastTickTime = 0
    }

    private func refreshDisplayRateOnMain() {
        if Thread.isMainThread {
            applyMainScreenRefreshRate()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.applyMainScreenRefreshRate()
            }
        }
    }

    private func applyMainScreenRefreshRate() {
        let maxHz = NSScreen.screens.map(\.maximumFramesPerSecond).max() ?? 60
        let clampedHz = min(max(maxHz, 60), 240)
        let interval = 1.0 / Double(clampedHz)
        queue.async { [weak self] in
            self?.frameInterval = interval
            if self?.timer != nil {
                self?.rescheduleTimer()
            }
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        lastTickTime = ProcessInfo.processInfo.systemUptime - frameInterval
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: frameInterval, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        timer = t
        t.resume()
    }

    private func rescheduleTimer() {
        timer?.schedule(deadline: .now() + frameInterval, repeating: frameInterval, leeway: .milliseconds(1))
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = lastTickTime > 0 ? (now - lastTickTime) : frameInterval
        lastTickTime = now

        let stepY = ScrollMath.smoothStep(remaining: remainingY, dt: dt, duration: duration)
        let stepX = ScrollMath.smoothStep(remaining: remainingX, dt: dt, duration: duration)
        remainingY = stepY.remaining
        remainingX = stepX.remaining

        let emitY = takeWholePixels(stepY.emit, carry: &carryY)
        let emitX = takeWholePixels(stepX.emit, carry: &carryX)
        if emitX != 0 || emitY != 0 {
            post(dx: emitX, dy: emitY, clearFlags: activeClearFlags)
        }
        if remainingX == 0 && remainingY == 0 {
            resetState()
        }
    }

    /// Splits fractional pixel output into whole pixels, carrying the remainder to the next frame.
    private func takeWholePixels(_ value: Double, carry: inout Double) -> Int32 {
        let total = value + carry
        let whole = total.rounded(.towardZero)
        carry = total - whole
        return Int32(clamping: Int64(whole))
    }

    private func post(dx: Int32, dy: Int32, clearFlags: CGEventFlags) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: source,
            units: .pixel,
            wheelCount: 2,
            wheel1: dy,
            wheel2: dx,
            wheel3: 0
        ) else { return }
        if !clearFlags.isEmpty {
            event.flags.subtract(clearFlags)
        }
        event.setIntegerValueField(.eventSourceUserData, value: mouseSenseSyntheticEventMarker)
        event.post(tap: .cgSessionEventTap)
        if let onEmit {
            onEmit(Double(dy != 0 ? dy : dx))
        }
    }
}

/// Tracks rapid consecutive wheel notches to compute the wheel acceleration factor.
final class WheelAccelerationTracker {
    private static let streakWindow: TimeInterval = 0.08

    private var lastTimestamp: TimeInterval = 0
    private var lastDirectionPositive = true
    private var streak = 0

    /// Registers a notch and returns the acceleration multiplier for it.
    func factor(delta: Double, strength: Double, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Double {
        let positive = delta > 0
        if now - lastTimestamp < Self.streakWindow && positive == lastDirectionPositive {
            streak += 1
        } else {
            streak = 0
        }
        lastTimestamp = now
        lastDirectionPositive = positive
        return ScrollMath.accelerationFactor(streak: streak, strength: strength)
    }
}
