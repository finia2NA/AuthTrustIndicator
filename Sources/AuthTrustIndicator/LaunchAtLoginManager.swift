import Foundation

final class LaunchAtLoginManager {
    private let fileManager = FileManager.default
    private let label: String
    private let sessionDomain: String

    init(bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "com.authtrustindicator.app") {
        self.label = "\(bundleIdentifier).launchAtLogin"
        self.sessionDomain = "gui/\(getuid())"
    }

    var isSupported: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    var isEnabled: Bool {
        fileManager.fileExists(atPath: launchAgentURL.path)
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try enable()
        } else {
            try disable()
        }
    }

    private var launchAgentURL: URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(label).plist", isDirectory: false)
    }

    private func enable() throws {
        let executablePath = try bundledExecutablePath()

        try fileManager.createDirectory(
            at: launchAgentURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executablePath],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive"
        ]

        let plistData = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try plistData.write(to: launchAgentURL, options: .atomic)

        try bootoutIgnoringNotLoaded()
        try launchctl(arguments: ["bootstrap", sessionDomain, launchAgentURL.path], ignoreFailure: false)
    }

    private func disable() throws {
        try bootoutIgnoringNotLoaded()

        if fileManager.fileExists(atPath: launchAgentURL.path) {
            try fileManager.removeItem(at: launchAgentURL)
        }
    }

    private func bundledExecutablePath() throws -> String {
        guard isSupported else {
            throw NSError(
                domain: "LaunchAtLoginManager",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Launch at login requires running from a .app bundle."]
            )
        }

        guard let executablePath = Bundle.main.executablePath else {
            throw NSError(
                domain: "LaunchAtLoginManager",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Could not resolve the app executable path."]
            )
        }

        return executablePath
    }

    private func bootoutIgnoringNotLoaded() throws {
        try launchctl(
            arguments: ["bootout", sessionDomain, launchAgentURL.path],
            ignoreFailure: true
        )
    }

    private func launchctl(arguments: [String], ignoreFailure: Bool) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments

        let stderr = Pipe()
        process.standardError = stderr
        process.standardOutput = Pipe()

        try process.run()
        process.waitUntilExit()

        guard !ignoreFailure || process.terminationStatus == 0 else {
            return
        }

        if process.terminationStatus != 0 {
            let data = stderr.fileHandleForReading.readDataToEndOfFile()
            let message = String(data: data, encoding: .utf8) ?? "launchctl failed"
            throw NSError(
                domain: "LaunchAtLoginManager",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: message.trimmingCharacters(in: .whitespacesAndNewlines)]
            )
        }
    }
}
