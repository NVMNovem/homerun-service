import Foundation
import GitHubAccessVapor
import Vapor

/// Reroutes through GitHub: cancels the run, waits until it has completed (cancelling is
/// asynchronous), then re-runs its failed and cancelled jobs. Needs the App's `actions: write`.
public struct GitHubJobRerouter: JobRerouter {

    let application: Application
    /// Polls of the run's state while it finishes cancelling, `pollSeconds` apart.
    var attempts = 20
    var pollSeconds = 3

    public init(application: Application) {
        self.application = application
    }

    public func reroute(runID: Int64, in repository: String, installationID: Int64) async throws {
        let github = application.gitHubAccess.client(for: installationID)
        // false: the run already completed (it was cancelled by hand, or found a runner after all).
        guard try await github.cancelWorkflowRun(id: runID, in: repository) else { return }
        for _ in 0..<attempts {
            if try await github.workflowRun(id: runID, in: repository)?.isCompleted != false { break }
            try await Task.sleep(for: .seconds(pollSeconds))
        }
        try await github.rerunFailedJobs(ofRun: runID, in: repository)
    }
}
