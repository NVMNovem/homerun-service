import Foundation

/// A Mac the watchdog looks after: what it serves, how long it may be silent, and what the
/// watchdog did while it was. Kept on disk, so a restart of the service does not forget a Mac that
/// went silent.
public struct MacWatch: Codable, Sendable, Equatable {

    /// `login/mac`, lowercased: one watch per signed-in user and Mac.
    public var key: String
    public var login: String
    public var mac: String
    public var targets: [Target]
    public var variable: EventMessage.Variable?
    public var limitSeconds: Int
    /// False after `bye` or a heartbeat that says so: a Mac that stopped on purpose is not watched.
    public var serving: Bool
    public var lastSeen: Date
    /// Targets (`description`) where the watchdog set the fallback value.
    public var fallbackActive: [String]

    public struct Target: Codable, Sendable, Equatable {
        public var target: RunnerTarget
        /// The App's installation on the target's account, found by the admin check at `hello`.
        public var installationID: Int64

        public init(target: RunnerTarget, installationID: Int64) {
            self.target = target
            self.installationID = installationID
        }
    }

    public static let defaultLimit = 600
    public static let limitRange = 120...86_400

    public init(login: String, mac: String, targets: [Target], variable: EventMessage.Variable?, limitSeconds: Int? = nil,
                serving: Bool = true, lastSeen: Date = Date(), fallbackActive: [String] = []) {
        self.key = Self.key(login: login, mac: mac)
        self.login = login
        self.mac = mac
        self.targets = targets
        self.variable = variable
        self.limitSeconds = min(max(limitSeconds ?? Self.defaultLimit, Self.limitRange.lowerBound), Self.limitRange.upperBound)
        self.serving = serving
        self.lastSeen = lastSeen
        self.fallbackActive = fallbackActive
    }

    public static func key(login: String, mac: String) -> String { "\(login)/\(mac)".lowercased() }

    /// Whether a job in `repository` (`owner/name`) belongs to this Mac's targets.
    public func covers(repository: String) -> Bool {
        targets.contains { $0.target.covers(repository: repository) }
    }
}

extension RunnerTarget {
    /// An account target covers every repository of the account; a repository target only itself.
    public func covers(repository: String) -> Bool {
        let name = repository.lowercased()
        if let fullName { return fullName.lowercased() == name }
        return name.hasPrefix(owner.lowercased() + "/")
    }
}
