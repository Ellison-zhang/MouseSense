import CIOKitHID
import Foundation
import os.lock

/// Normalized touch coordinate (`0...1`) on Magic Mouse's top glass surface.
public struct TouchSample: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Recognized multi-touch gestures on Magic Mouse.
public enum MagicMouseGestureEvent: Equatable, Sendable {
    case threeFingerTap
    case swipeUp
    case swipeDown
    case swipeLeft
    case swipeRight
}

/// Pure, unit-testable state machine detecting 3-finger tap and 3-finger swipe gestures.
public struct MagicMouseGestureRecognizer: Sendable {
    public static let tapMaxDuration: Double = 0.45
    public static let tapMaxDrift: Double = 0.11
    public static let swipeThreshold: Double = 0.12

    private var peakFingers = 0
    private var threeFingerStartTime: Double?
    private var threeFingerStartCentroid: TouchSample?
    private var maxDrift: Double = 0
    private var physicalClickOccurred = false
    private var swipeFired = false

    public init() {}

    /// Marks that a physical click occurred during the current touch session, suppressing tap/swipe emission.
    public mutating func markPhysicalClick() {
        physicalClickOccurred = true
    }

    public mutating func reset() {
        peakFingers = 0
        threeFingerStartTime = nil
        threeFingerStartCentroid = nil
        maxDrift = 0
        physicalClickOccurred = false
        swipeFired = false
    }

    /// Processes one touch frame and returns any recognized gesture event.
    public mutating func process(
        touches: [TouchSample],
        timestamp: Double,
        swipesEnabled: Bool
    ) -> MagicMouseGestureEvent? {
        if touches.isEmpty {
            let validTap: Bool
            if peakFingers == 3,
               !physicalClickOccurred,
               !swipeFired,
               let startTime = threeFingerStartTime,
               (timestamp - startTime) <= Self.tapMaxDuration,
               maxDrift <= Self.tapMaxDrift {
                validTap = true
            } else {
                validTap = false
            }
            reset()
            return validTap ? .threeFingerTap : nil
        }

        peakFingers = max(peakFingers, touches.count)

        if touches.count == 3 {
            let sumX = touches.reduce(0.0) { $0 + $1.x }
            let sumY = touches.reduce(0.0) { $0 + $1.y }
            let centroid = TouchSample(x: sumX / 3.0, y: sumY / 3.0)

            if threeFingerStartTime == nil {
                threeFingerStartTime = timestamp
                threeFingerStartCentroid = centroid
            } else if let origin = threeFingerStartCentroid {
                let dx = centroid.x - origin.x
                let dy = centroid.y - origin.y
                let dist = hypot(dx, dy)
                maxDrift = max(maxDrift, dist)

                if swipesEnabled && !swipeFired && !physicalClickOccurred && dist >= Self.swipeThreshold {
                    swipeFired = true
                    if abs(dx) >= abs(dy) {
                        return dx > 0 ? .swipeRight : .swipeLeft
                    } else {
                        return dy > 0 ? .swipeUp : .swipeDown
                    }
                }
            }
        }

        return nil
    }
}

/// Monitors Magic Mouse multi-touch contact frames via `MultitouchSupport` and emits gestures on the main queue.
public final class MagicMouseTouchMonitor {
    public var onGesture: ((MagicMouseGestureEvent) -> Void)?
    public var onFingerCountChanged: ((Int) -> Void)?
    public var onTouchSamples: (([TouchSample]) -> Void)?

    private let lock: UnsafeMutablePointer<os_unfair_lock>
    private var recognizer = MagicMouseGestureRecognizer()
    private var _activeFingerCount = 0
    private var swipesEnabled = false
    private var isRunning = false

    public init() {
        self.lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
        self.lock.initialize(to: os_unfair_lock())
    }

    deinit {
        stop()
        lock.deallocate()
    }

    /// Number of connected external Magic Mouse touch surfaces.
    public static var connectedMagicMouseCount: Int {
        Int(msmt_magic_mouse_device_count())
    }

    /// Current number of active fingers resting on Magic Mouse (thread-safe for CGEventTap).
    public var activeFingerCount: Int {
        os_unfair_lock_lock(lock)
        let count = _activeFingerCount
        os_unfair_lock_unlock(lock)
        return count
    }

    @discardableResult
    public func start(swipesEnabled: Bool, forceRestart: Bool = false) -> Int {
        os_unfair_lock_lock(lock)
        self.swipesEnabled = swipesEnabled
        let alreadyRunning = self.isRunning
        os_unfair_lock_unlock(lock)

        if alreadyRunning && !forceRestart {
            return Self.connectedMagicMouseCount
        }

        let context = Unmanaged.passUnretained(self).toOpaque()
        let count = Int(msmt_start_magic_mouse_monitoring({ _, pointsPtr, count, timestamp, ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<MagicMouseTouchMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.handleFrame(pointsPtr: pointsPtr, count: count, timestamp: timestamp)
        }, context))

        os_unfair_lock_lock(lock)
        self.isRunning = count > 0
        if count == 0 {
            self._activeFingerCount = 0
            self.recognizer.reset()
        }
        os_unfair_lock_unlock(lock)
        return count
    }

    public func stop() {
        msmt_stop_magic_mouse_monitoring()
        os_unfair_lock_lock(lock)
        let hadFingers = _activeFingerCount != 0
        let fingerHandler = onFingerCountChanged
        let sampleHandler = onTouchSamples
        isRunning = false
        _activeFingerCount = 0
        recognizer.reset()
        os_unfair_lock_unlock(lock)

        if hadFingers {
            DispatchQueue.main.async {
                fingerHandler?(0)
                sampleHandler?([])
            }
        }
    }

    public func markPhysicalClick() {
        os_unfair_lock_lock(lock)
        recognizer.markPhysicalClick()
        os_unfair_lock_unlock(lock)
    }

    private func handleFrame(pointsPtr: UnsafePointer<MSMTTouchPoint>?, count: Int32, timestamp: Double) {
        var samples: [TouchSample] = []
        let n = Int(count)
        if let pointsPtr, n > 0 {
            samples.reserveCapacity(n)
            for i in 0..<n {
                let p = pointsPtr[i]
                samples.append(TouchSample(x: Double(p.x), y: Double(p.y)))
            }
        }

        os_unfair_lock_lock(lock)
        let previousCount = _activeFingerCount
        _activeFingerCount = samples.count
        let gesture = recognizer.process(touches: samples, timestamp: timestamp, swipesEnabled: swipesEnabled)
        let handler = onGesture
        let fingerHandler = onFingerCountChanged
        let sampleHandler = onTouchSamples
        os_unfair_lock_unlock(lock)

        if let sampleHandler {
            DispatchQueue.main.async {
                sampleHandler(samples)
            }
        }
        if samples.count != previousCount {
            let newCount = samples.count
            DispatchQueue.main.async {
                fingerHandler?(newCount)
            }
        }
        if let gesture {
            DispatchQueue.main.async {
                handler?(gesture)
            }
        }
    }
}
