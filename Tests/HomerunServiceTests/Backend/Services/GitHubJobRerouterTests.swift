import Foundation
import GitHubAccessVapor
import Testing

@testable import HomerunService

@Suite("GitHubJobRerouter")
struct GitHubJobRerouterTests {

    @Test("a waiting run is cancelled, then re-run")
    func reroutes() async throws {
        try await ServiceHarness.run { harness in
            harness.github.addJob(GitHubWorkflowJob(id: 71, runID: 710, status: "queued", labels: ["homerun"]), in: "funico-nv/app")
            try await GitHubJobRerouter(application: harness.app).reroute(runID: 710, in: "funico-nv/app", installationID: 7)
            #expect(harness.github.cancelledRuns(in: "funico-nv/app") == [710])
            #expect(harness.github.rerunRuns(in: "funico-nv/app") == [710])
        }
    }

    @Test("a run that already completed is left alone")
    func completed() async throws {
        try await ServiceHarness.run { harness in
            harness.github.addJob(GitHubWorkflowJob(id: 72, runID: 720, status: "completed", conclusion: "success"), in: "funico-nv/app")
            try await GitHubJobRerouter(application: harness.app).reroute(runID: 720, in: "funico-nv/app", installationID: 7)
            #expect(harness.github.rerunRuns(in: "funico-nv/app").isEmpty)
        }
    }
}
