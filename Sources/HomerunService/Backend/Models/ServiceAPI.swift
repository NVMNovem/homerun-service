import Foundation
import Vapor

/// The JSON bodies of the `/v1` API, as `Docs/ServiceAPI.md` specifies them. Field names are
/// snake_case on the wire.
public enum ServiceAPI {

    public struct MintRequest: Content {
        public var target: RunnerTarget
        public var name: String
        public var labels: [String]
        public var runner_group_id: Int64?
        /// Set by a Mac whose owner typed the confirmation to serve a public repository.
        public var allow_public_repository: Bool?
    }

    public struct MintResponse: Content {
        public var runner_id: Int64
        public var encoded_jit_config: String
    }

    public struct Runner: Content, Equatable {
        public var id: Int64
        public var name: String
        public var status: String
        public var busy: Bool
        public var labels: [String]
    }

    public struct Runners: Content {
        public var runners: [Runner]
    }

    public struct VariableRequest: Content {
        public var target: RunnerTarget
        public var value: String
    }

    public struct Repository: Content {
        public var full_name: String
        public var visibility: String
        public var fork_pull_request_workflows: Bool?
    }

    public struct RunnerGroup: Content {
        public var id: Int64
        public var name: String
        public var allows_public_repositories: Bool
    }

    public struct RunnerGroups: Content {
        public var runner_groups: [RunnerGroup]
    }

    /// An account the signed-in user administers and the App is installed on.
    public struct Account: Content, Equatable {
        public var login: String
        /// `Organization` or `User`.
        public var type: String
    }

    public struct Accounts: Content {
        public var accounts: [Account]
    }

    public struct RepositorySummary: Content, Equatable {
        public var full_name: String
        public var `private`: Bool
        public var default_branch: String?
    }

    public struct Repositories: Content {
        public var repositories: [RepositorySummary]
    }

    public struct QueuedJob: Content, Equatable {
        public var id: Int64
        public var run_id: Int64
        public var labels: [String]
    }

    public struct QueuedJobs: Content {
        public var jobs: [QueuedJob]
    }

    public struct DeviceStart: Content {
        public var device_code: String
        public var user_code: String
        public var verification_uri: String
        public var expires_in: Int
        public var interval: Int
    }

    public struct DevicePollRequest: Content {
        public var device_code: String
        /// A name for this Mac, shown in the audit log.
        public var machine: String?
    }

    public struct DevicePollResponse: Content {
        /// `pending`, `slow_down`, or `complete`.
        public var status: String
        public var login: String?
        public var session: String?
        public var interval: Int?
    }

    public struct Status: Content {
        public var version: String
        public var configured: Bool
        public var app_slug: String?
    }
}
