import Foundation
import IOKit

/// Battery level reported by a Bluetooth pointing device.
public struct MouseBatteryInfo: Equatable, Sendable {
    public let name: String
    public let percent: Int

    public init(name: String, percent: Int) {
        self.name = name
        self.percent = percent
    }
}

/// Reads Bluetooth mouse battery levels from the IORegistry (no special permission needed).
public enum BatteryReader {
    /// Apple's battery-reporting HID service class (Magic Mouse and most BT HID devices).
    private static let serviceClass = "AppleDeviceManagementHIDEventService"

    /// Returns battery info for pointing devices, excluding keyboards and trackpads.
    public static func readMouseBatteries() -> [MouseBatteryInfo] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(serviceClass), &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var results: [MouseBatteryInfo] = []
        var service = IOIteratorNext(iterator)
        while service != 0 {
            if let info = batteryInfo(for: service), isPointingDevice(name: info.name) {
                results.append(info)
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return results
    }

    /// Whether a device name looks like a mouse rather than a keyboard or trackpad.
    public static func isPointingDevice(name: String) -> Bool {
        let lower = name.lowercased()
        return !lower.contains("keyboard") && !lower.contains("trackpad")
    }

    /// Finds the battery entry for a detected mouse by product name.
    public static func match(_ device: MouseDeviceInfo, in batteries: [MouseBatteryInfo]) -> MouseBatteryInfo? {
        batteries.first { $0.name == device.name }
    }

    private static func batteryInfo(for service: io_object_t) -> MouseBatteryInfo? {
        guard let percent = property(service, "BatteryPercent") as? NSNumber else { return nil }
        let name = (property(service, "Product") as? String) ?? "Mouse"
        return MouseBatteryInfo(name: name, percent: percent.intValue)
    }

    private static func property(_ service: io_object_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
