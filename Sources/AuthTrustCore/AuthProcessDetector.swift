import Foundation

public struct ObservedApplication: Equatable {
    public let processIdentifier: pid_t
    public let bundleIdentifier: String?
    public let localizedName: String?
    public let executablePath: String?

    public init(
        processIdentifier: pid_t,
        bundleIdentifier: String?,
        localizedName: String?,
        executablePath: String?
    ) {
        self.processIdentifier = processIdentifier
        self.bundleIdentifier = bundleIdentifier
        self.localizedName = localizedName
        self.executablePath = executablePath
    }
}

public final class AuthProcessDetector {
    public private(set) var activeAuthPIDs: Set<pid_t> = []

    private let trustedProcessNames: Set<String> = [
        "SecurityAgent",
        "SecurityAgentHelper"
    ]

    private let trustedBundleIdentifiers: Set<String> = [
        "com.apple.SecurityAgent"
    ]

    public init() {}

    public var currentState: AuthState {
        if let pid = activeAuthPIDs.first {
            return .authInProgress(pid: pid)
        }
        return .idle
    }

    public func seed(with apps: [ObservedApplication]) {
        for app in apps where isTrustedAuthProcess(app) {
            activeAuthPIDs.insert(app.processIdentifier)
        }
    }

    @discardableResult
    public func handleLaunch(_ app: ObservedApplication) -> Bool {
        guard isTrustedAuthProcess(app) else {
            return false
        }

        return activeAuthPIDs.insert(app.processIdentifier).inserted
    }

    @discardableResult
    public func handleTermination(pid: pid_t) -> Bool {
        activeAuthPIDs.remove(pid) != nil
    }

    public func reset() {
        activeAuthPIDs.removeAll()
    }

    public func isTrustedAuthProcess(_ app: ObservedApplication) -> Bool {
        guard app.processIdentifier > 0 else {
            return false
        }

        guard matchesKnownAuthIdentity(app) else {
            return false
        }

        guard let executablePath = app.executablePath else {
            return false
        }

        return hasTrustedSystemPrefix(executablePath)
    }

    private func matchesKnownAuthIdentity(_ app: ObservedApplication) -> Bool {
        if let bundleIdentifier = app.bundleIdentifier,
           trustedBundleIdentifiers.contains(bundleIdentifier) {
            return true
        }

        if let localizedName = app.localizedName,
           trustedProcessNames.contains(localizedName) {
            return true
        }

        if let executablePath = app.executablePath {
            let executableName = URL(fileURLWithPath: executablePath).lastPathComponent
            return trustedProcessNames.contains(executableName)
        }

        return false
    }

    private func hasTrustedSystemPrefix(_ path: String) -> Bool {
        path.hasPrefix("/System/Library/") || path.hasPrefix("/usr/libexec/")
    }
}
