import Foundation

/// Manages a per-user LaunchAgent plist for Launch at Login.
public final class LaunchAgentManager {
    public static let bundleLabel = "com.mousesense.app"

    private let launchAgentsDirectory: URL
    private let executablePathProvider: () -> String?
    private let fileManager: FileManager

    public init(
        launchAgentsDirectory: URL? = nil,
        fileManager: FileManager = .default,
        executablePathProvider: @escaping () -> String? = { Bundle.main.executablePath ?? CommandLine.arguments.first }
    ) {
        self.fileManager = fileManager
        self.launchAgentsDirectory = launchAgentsDirectory
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        self.executablePathProvider = executablePathProvider
    }

    public var plistURL: URL {
        launchAgentsDirectory.appendingPathComponent("\(Self.bundleLabel).plist")
    }

    public func isEnabled() -> Bool {
        fileManager.fileExists(atPath: plistURL.path)
    }

    @discardableResult
    public func setEnabled(_ enabled: Bool) throws -> Bool {
        if enabled {
            guard let execPath = executablePathProvider(), !execPath.isEmpty else {
                return false
            }
            try fileManager.createDirectory(at: launchAgentsDirectory, withIntermediateDirectories: true)
            let plist: [String: Any] = [
                "Label": Self.bundleLabel,
                "ProgramArguments": [execPath],
                "RunAtLoad": true,
                "KeepAlive": false
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL, options: .atomic)
            return true
        } else {
            if fileManager.fileExists(atPath: plistURL.path) {
                try fileManager.removeItem(at: plistURL)
            }
            return true
        }
    }
}
