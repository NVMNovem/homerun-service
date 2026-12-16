import Foundation
import GitHubAccessVapor
import NIOConcurrencyHelpers

@testable import HomerunService

/// A `workflow_job` webhook, decoded as the dispatcher would.
func jobEvent(_ action: String, id: Int64, run: Int64 = 9, labels: [String] = ["homerun"],
              repository: String = "funico-nv/app") throws -> GitHubWorkflowJobEvent {
    let labelsJSON = String(decoding: try JSONEncoder().encode(labels), as: UTF8.self)
    let payload = """
    {"action":"\(action)","workflow_job":{"id":\(id),"run_id":\(run),"status":"\(action)","labels":\(labelsJSON)},
     "repository":{"full_name":"\(repository)","private":true}}
    """
    return try JSONDecoder().decode(GitHubWorkflowJobEvent.self, from: Data(payload.utf8))
}

/// Collects what the hub sends to one Mac.
final class Outbox: @unchecked Sendable {
    private let lock = NIOLock()
    private var frames: [String] = []
    private var closes = 0

    var send: EventHub.Send { { text in self.lock.withLock { self.frames.append(text) } } }
    var close: @Sendable () -> Void { { self.lock.withLock { self.closes += 1 } } }
    var sent: [String] { lock.withLock { frames } }
    var closed: Int { lock.withLock { closes } }
}

/// Records reroutes instead of calling GitHub.
final class RecordingRerouter: JobRerouter, @unchecked Sendable {
    private let lock = NIOLock()
    private var calls: [String] = []
    var runs: [String] { lock.withLock { calls } }
    func reroute(runID: Int64, in repository: String, installationID: Int64) async throws {
        lock.withLock { calls.append("\(repository)#\(runID)@\(installationID)") }
    }
}
