import Foundation
import GitHubAccessVapor

/// Jobs waiting for a self-hosted runner, as `workflow_job` webhooks report them, per repository.
///
/// Kept in memory: after a restart GitHub is asked instead, until webhooks have filled it again.
public actor JobBoard {

    private var queued: [String: [Int64: GitHubWorkflowJob]] = [:]
    /// Repositories this board has heard about since start-up.
    private var seen: Set<String> = []

    public init() {}

    public func apply(_ event: GitHubWorkflowJobEvent) {
        let repository = event.repository.fullName.lowercased()
        seen.insert(repository)
        if event.action == .queued {
            queued[repository, default: [:]][event.workflowJob.id] = event.workflowJob
        } else {
            queued[repository]?[event.workflowJob.id] = nil
        }
    }

    /// The queued jobs of `repository`, or `nil` when no webhook has mentioned it since start-up.
    public func jobs(in repository: String) -> [GitHubWorkflowJob]? {
        let key = repository.lowercased()
        guard seen.contains(key) else { return nil }
        return (queued[key] ?? [:]).values.sorted { $0.id < $1.id }
    }

    /// Every queued job, by lowercased `owner/name`.
    public func allQueued() -> [String: [GitHubWorkflowJob]] {
        queued.compactMapValues { $0.isEmpty ? nil : $0.values.sorted { $0.id < $1.id } }
    }

    /// The queued jobs of every repository of `owner`.
    public func jobs(ofOwner owner: String) -> [GitHubWorkflowJob] {
        let prefix = owner.lowercased() + "/"
        return queued.filter { $0.key.hasPrefix(prefix) }.flatMap(\.value.values).sorted { $0.id < $1.id }
    }
}
