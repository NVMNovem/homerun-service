import Foundation

/// One line of the audit log: who did what to which target, and how it ended.
///
/// Built only from the fields below, so a secret cannot slip in through a free-form value: there is
/// no field for a token, a session or a runner configuration.
public struct AuditEntry: Codable, Sendable, Equatable {

    public enum Action: String, Codable, Sendable {
        case setupAppCreated = "setup.app_created"
        case sessionCreated = "session.created"
        case runnerMinted = "runner.minted"
        case runnerRemoved = "runner.removed"
        case variableSet = "variable.set"
        /// The watchdog set a silent Mac's routing variable to its fallback value.
        case fallbackSet = "watchdog.fallback"
        /// The watchdog cancelled and re-ran a job that waited for a silent Mac.
        case jobRerouted = "watchdog.rerouted"
        case refused = "refused"
    }

    public var at: Date
    /// The GitHub login, or `setup` for the manifest flow.
    public var actor: String
    public var machine: String?
    public var action: Action
    public var target: String?
    public var runnerID: Int64?
    public var runnerName: String?
    public var labels: [String]?
    public var variable: String?
    /// Why a request was refused, in words.
    public var reason: String?

    public init(
        at: Date = Date(), actor: String, machine: String? = nil, action: Action, target: String? = nil, runnerID: Int64? = nil,
        runnerName: String? = nil, labels: [String]? = nil, variable: String? = nil, reason: String? = nil
    ) {
        self.at = at
        self.actor = actor
        self.machine = machine
        self.action = action
        self.target = target
        self.runnerID = runnerID
        self.runnerName = runnerName
        self.labels = labels
        self.variable = variable
        self.reason = reason
    }
}
