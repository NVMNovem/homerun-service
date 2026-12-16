import Foundation

/// Moves a waiting job off this Mac: cancels its workflow run and re-runs the cancelled jobs, so
/// `runs-on` is evaluated again with the routing variable's fallback value.
public protocol JobRerouter: Sendable {
    func reroute(runID: Int64, in repository: String, installationID: Int64) async throws
}

/// Until the App may write Actions, jobs that already wait stay where they are.
public struct NoJobRerouter: JobRerouter {
    public init() {}
    public func reroute(runID: Int64, in repository: String, installationID: Int64) async throws {
        throw RerouteUnavailable()
    }
}

struct RerouteUnavailable: Error, CustomStringConvertible {
    var description: String { "this service does not reroute waiting jobs" }
}
