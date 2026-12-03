import AppKit
import Foundation

/// Observes frontmost application switches without requiring Accessibility permissions.
public final class ActiveAppMonitor {
    private var observer: NSObjectProtocol?
    private let onActivate: (_ bundleID: String, _ appName: String) -> Void

    public init(onActivate: @escaping (_ bundleID: String, _ appName: String) -> Void) {
        self.onActivate = onActivate
    }

    deinit {
        stop()
    }

    public func start() {
        stop()
        if let current = Self.currentFrontmostApp() {
            onActivate(current.bundleID, current.appName)
        }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleID = app.bundleIdentifier,
                  bundleID != Bundle.main.bundleIdentifier,
                  bundleID != "com.mousesense.app" else {
                return
            }
            let name = app.localizedName ?? bundleID
            self?.onActivate(bundleID, name)
        }
    }

    public func stop() {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            self.observer = nil
        }
    }

    public static func currentFrontmostApp() -> (bundleID: String, appName: String)? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundleID = app.bundleIdentifier,
              bundleID != Bundle.main.bundleIdentifier,
              bundleID != "com.mousesense.app" else {
            return nil
        }
        return (bundleID, app.localizedName ?? bundleID)
    }
}
