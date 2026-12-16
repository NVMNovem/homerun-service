import Foundation

/// The frames of `GET /v1/events`, a WebSocket each serving Mac keeps open (`Docs/API.md`). Text
/// frames, one JSON object each, told apart by `type`. Nothing here carries a token or a runner
/// configuration.
public enum EventMessage {

    /// Mac → service, first frame: what this Mac serves and how the watchdog may route around it.
    public struct Hello: Codable, Sendable, Equatable {
        public var type = "hello"
        /// The Mac's own short id (its runner-name prefix). With the login it names the watch.
        public var mac: String
        public var targets: [RunnerTarget]
        /// The routing variable the Mac maintains; without one the watchdog has nothing to flip.
        public var variable: Variable?
        /// Silence the watchdog tolerates before it routes jobs elsewhere. Clamped to 2 min–24 h.
        public var limit_seconds: Int?
        public var serving: Bool

        public init(mac: String, targets: [RunnerTarget], variable: Variable? = nil, limit_seconds: Int? = nil, serving: Bool = true) {
            self.mac = mac
            self.targets = targets
            self.variable = variable
            self.limit_seconds = limit_seconds
            self.serving = serving
        }
    }

    public struct Variable: Codable, Sendable, Equatable {
        public var name: String
        public var serving_value: String
        public var fallback_value: String

        public init(name: String, serving_value: String, fallback_value: String) {
            self.name = name
            self.serving_value = serving_value
            self.fallback_value = fallback_value
        }
    }

    /// Mac → service, every `heartbeat_seconds`. Any frame counts as a sign of life; this one
    /// also says whether the Mac is still serving.
    public struct Heartbeat: Codable, Sendable, Equatable {
        public var type = "heartbeat"
        public var serving: Bool
        public init(serving: Bool) { self.serving = serving }
    }

    /// Mac → service when it stops serving on purpose (quit, drain, sign-out): no watchdog then.
    public struct Bye: Codable, Sendable, Equatable {
        public var type = "bye"
        public init() {}
    }

    /// Service → Mac, the answer to `hello`.
    public struct Welcome: Codable, Sendable, Equatable {
        public var type = "welcome"
        public var heartbeat_seconds: Int
        public var limit_seconds: Int
        /// Targets (`owner` or `owner/repo`) where the watchdog set the fallback value while this
        /// Mac was silent. The Mac sets its serving value there again.
        public var fallback_active: [String]
    }

    /// Service → Mac: a `workflow_job` webhook for one of its targets that names `homerun`.
    public struct Job: Codable, Sendable, Equatable {
        public var type = "job"
        /// `queued`, `in_progress`, `completed` or `waiting`.
        public var action: String
        public var repository: String
        public var id: Int64
        public var run_id: Int64
        public var labels: [String]
    }

    /// Service → Mac before it closes the socket.
    public struct Refusal: Codable, Sendable, Equatable {
        public var type = "error"
        public var reason: String
    }

    /// Only `type`, to pick the decoder.
    struct Envelope: Decodable { var type: String }

    static func encode(_ value: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: (try? encoder.encode(value)) ?? Data("{}".utf8), as: UTF8.self)
    }
}
