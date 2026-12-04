import Foundation

/// Snapshot of live mouse polling rate, interval, pointer velocity, and sparkline history.
public struct PollingRateSnapshot: Equatable, Sendable {
    public let currentHz: Int
    public let peakHz: Int
    public let intervalMs: Double
    public let speedPxPerSec: Double
    public let history: [Double]

    public init(
        currentHz: Int,
        peakHz: Int,
        intervalMs: Double,
        speedPxPerSec: Double,
        history: [Double]
    ) {
        self.currentHz = currentHz
        self.peakHz = peakHz
        self.intervalMs = intervalMs
        self.speedPxPerSec = speedPxPerSec
        self.history = history
    }
}

/// Computes live mouse polling rate (Hz) and velocity over a sliding time window.
public struct PollingRateTracker: Sendable {
    public static let windowDuration: Double = 0.5
    public static let idleTimeout: Double = 0.35
    public static let historyCapacity: Int = 60

    private struct MoveSample: Sendable {
        let timestamp: Double
        let distance: Double
    }

    private var samples: [MoveSample] = []
    private var peakHz: Int = 0
    private var history: [Double] = Array(repeating: 0, count: PollingRateTracker.historyCapacity)

    public init() {}

    /// Records a mouse move event timestamp and relative pixel displacement.
    public mutating func recordMove(timestamp: Double, deltaX: Double = 0, deltaY: Double = 0) {
        if let last = samples.last?.timestamp {
            if timestamp <= last {
                return
            }
            if timestamp - last > 0.25 {
                samples.removeAll(keepingCapacity: true)
            }
        }
        samples.append(MoveSample(timestamp: timestamp, distance: hypot(deltaX, deltaY)))
        let cutoff = timestamp - Self.windowDuration
        samples.removeAll { $0.timestamp < cutoff }
    }

    /// Samples current polling rate and appends a point to the rolling sparkline history.
    public mutating func sample(now: Double) -> PollingRateSnapshot {
        let cutoff = now - Self.windowDuration
        samples.removeAll { $0.timestamp < cutoff }

        let currentHz: Int
        let intervalMs: Double
        let speedPxPerSec: Double

        if let last = samples.last?.timestamp,
           (now - last) <= Self.idleTimeout,
           samples.count >= 4,
           let first = samples.first?.timestamp,
           (last - first) > 0.001 {
            let span = last - first
            let hz = Int((Double(samples.count - 1) / span).rounded())
            currentHz = max(0, hz)
            peakHz = max(peakHz, currentHz)
            intervalMs = currentHz > 0 ? (1000.0 / Double(currentHz)) : 0
            let totalDist = samples.dropFirst().reduce(0.0) { $0 + $1.distance }
            speedPxPerSec = totalDist / span
        } else {
            currentHz = 0
            intervalMs = 0
            speedPxPerSec = 0
        }

        history.append(Double(currentHz))
        if history.count > Self.historyCapacity {
            history.removeFirst(history.count - Self.historyCapacity)
        }

        return PollingRateSnapshot(
            currentHz: currentHz,
            peakHz: peakHz,
            intervalMs: intervalMs,
            speedPxPerSec: speedPxPerSec,
            history: history
        )
    }

    /// Clears recorded samples, peak Hz, and rolling history.
    public mutating func reset() {
        samples.removeAll()
        peakHz = 0
        history = Array(repeating: 0, count: Self.historyCapacity)
    }
}

/// One time-slice bucket comparing raw wheel impulse vs smoothed pixel output.
public struct ScrollWaveBucket: Equatable, Sendable {
    public let raw: Double
    public let smooth: Double

    public init(raw: Double, smooth: Double) {
        self.raw = raw
        self.smooth = smooth
    }
}

/// Fixed-capacity ring buffer powering the 3-second scroll waveform oscilloscope.
public struct ScrollWaveformBuffer: Sendable {
    public let capacity: Int
    public private(set) var buckets: [ScrollWaveBucket]
    public private(set) var lastRaw: Double = 0
    public private(set) var lastSmooth: Double = 0

    private var pendingRaw: Double = 0
    private var pendingSmooth: Double = 0

    public init(capacity: Int = 90) {
        self.capacity = max(1, capacity)
        self.buckets = Array(repeating: ScrollWaveBucket(raw: 0, smooth: 0), count: self.capacity)
    }

    /// Accumulates raw and/or smooth deltas into the current frame bucket.
    public mutating func record(raw: Double, smooth: Double) {
        pendingRaw += raw
        pendingSmooth += smooth
        if raw != 0 {
            lastRaw = raw
        }
        if smooth != 0 {
            lastSmooth = smooth
        }
    }

    /// Flushes the pending bucket into the rolling ring buffer and returns updated buckets.
    @discardableResult
    public mutating func advanceBucket() -> [ScrollWaveBucket] {
        if !buckets.isEmpty {
            buckets.removeFirst()
        }
        buckets.append(ScrollWaveBucket(raw: pendingRaw, smooth: pendingSmooth))
        pendingRaw = 0
        pendingSmooth = 0
        return buckets
    }

    /// Peak amplitude across all buckets (floored at 20px for clean auto-scaling).
    public var peakMagnitude: Double {
        let maxAbs = buckets.reduce(0.0) { partial, bucket in
            max(partial, max(abs(bucket.raw), abs(bucket.smooth)))
        }
        return max(20.0, maxAbs)
    }

    /// Clears all waveform buckets and pending accumulators.
    public mutating func reset() {
        buckets = Array(repeating: ScrollWaveBucket(raw: 0, smooth: 0), count: capacity)
        pendingRaw = 0
        pendingSmooth = 0
        lastRaw = 0
        lastSmooth = 0
    }
}
