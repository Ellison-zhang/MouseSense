import ApplicationServices
import Foundation

/// Marker written into `eventSourceUserData` of synthetic events so our own tap ignores them.
public let mouseSenseSyntheticEventMarker: Int64 = 0x4D53_454E // "MSEN"

/// Converts discrete wheel impulses into eased pixel scroll events at ~120 Hz.
/// The timer only runs while there is distance left to glide, so it costs nothing when idle.
final class SmoothScroller {
    private static let frameInterval: TimeInterval = 1.0 / 120.0

    var smoothness: Double = 0.6
    private var remainingX: Double = 0
    private var remainingY: Double = 0
    private var carryX: Double = 0
    private var carryY: Double = 0
    private var timer: DispatchSourceTimer?
    private let source = CGEventSource(stateID: .hidSystemState)

    deinit {
        stop()
    }

    /// Queues a scroll impulse in pixels (positive Y = content moves down like a wheel-up notch).
    func add(dx: Double, dy: Double) {
        remainingX = ScrollMath.accumulate(remaining: remainingX, impulse: dx)
        remainingY = ScrollMath.accumulate(remaining: remainingY, impulse: dy)
        startTimerIfNeeded()
    }

    /// Cancels any in-flight glide immediately.
    func stop() {
        timer?.cancel()
        timer = nil
        remainingX = 0
        remainingY = 0
        carryX = 0
        carryY = 0
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now(), repeating: Self.frameInterval, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        timer = t
        t.resume()
    }

    private func tick() {
        let stepY = ScrollMath.smoothStep(remaining: remainingY, smoothness: smoothness)
        let stepX = ScrollMath.smoothStep(remaining: remainingX, smoothness: smoothness)
        remainingY = stepY.remaining
        remainingX = stepX.remaining

        let emitY = takeWholePixels(stepY.emit, carry: &carryY)
        let emitX = takeWholePixels(stepX.emit, carry: &carryX)
        if emitX != 0 || emitY != 0 {
            post(dx: emitX, dy: emitY)
        }
        if remainingX == 0 && remainingY == 0 {
            timer?.cancel()
            timer = nil
            carryX = 0
            carryY = 0
        }
    }

    /// Splits fractional pixel output into whole pixels, carrying the remainder to the next frame.
    private func takeWholePixels(_ value: Double, carry: inout Double) -> Int32 {
        let total = value + carry
        let whole = total.rounded(.towardZero)
        carry = total - whole
        return Int32(clamping: Int64(whole))
    }

    private func post(dx: Int32, dy: Int32) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: source,
            units: .pixel,
            wheelCount: 2,
            wheel1: dy,
            wheel2: dx,
            wheel3: 0
        ) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: mouseSenseSyntheticEventMarker)
        event.post(tap: .cgSessionEventTap)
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
