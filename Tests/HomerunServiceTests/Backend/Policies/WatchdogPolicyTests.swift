import Foundation
import GitHubAccessVapor
import Testing

@testable import HomerunService

@Suite("WatchdogPolicy")
struct WatchdogPolicyTests {

    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let org = MacWatch.Target(target: RunnerTarget(owner: "funico-nv"), installationID: 7)
    let variable = EventMessage.Variable(name: "HOMERUN_RUNNER", serving_value: "homerun", fallback_value: "ubuntu-24.04")
    let routed = GitHubWorkflowJob(id: 1, runID: 10, labels: ["homerun"])
    let pinned = GitHubWorkflowJob(id: 2, runID: 20, labels: ["self-hosted", "macOS", "homerun-macos"])
    let hosted = GitHubWorkflowJob(id: 3, runID: 30, labels: ["ubuntu-24.04"])

    func watch(_ mac: String = "mini", variable: EventMessage.Variable?? = nil, serving: Bool = true,
               flipped: [String] = []) -> MacWatch {
        MacWatch(login: "damian", mac: mac, targets: [org], variable: variable ?? self.variable, serving: serving,
                 lastSeen: start, fallbackActive: flipped)
    }

    func decide(_ watches: [MacWatch], live: Set<String> = [], jobs: [GitHubWorkflowJob]? = nil, after seconds: TimeInterval,
                rerouted: Set<Int64> = []) -> [WatchdogPolicy.Decision] {
        WatchdogPolicy.decide(watches: watches, live: live, jobs: ["funico-nv/app": jobs ?? [routed, pinned, hosted]],
                              rerouted: rerouted, now: start.addingTimeInterval(seconds))
    }

    @Test("a short outage changes nothing")
    func briefOffline() {
        #expect(decide([watch()], after: 599).isEmpty)
        #expect(decide([watch()], after: 60).isEmpty)
    }

    @Test("past the limit with jobs waiting: fallback, and only the variable-routed job is rerouted")
    func overdue() {
        let decisions = decide([watch()], after: 600)
        #expect(decisions == [
            .fallback(watch: "damian/mini", target: org),
            .reroute(watch: "damian/mini", target: org.target, repository: "funico-nv/app", job: routed),
        ])
    }

    @Test("a macOS job counts as waiting for Homerun")
    func macJob() {
        #expect(WatchdogPolicy.isForHomerun(pinned))
        #expect(!WatchdogPolicy.isForHomerun(hosted))
        #expect(decide([watch()], jobs: [pinned], after: 600) == [.fallback(watch: "damian/mini", target: org)])
    }

    @Test("no jobs waiting for Homerun: nothing, however long the silence")
    func noJobs() {
        #expect(decide([watch()], jobs: [hosted], after: 86_400).isEmpty)
        #expect(decide([watch()], jobs: [], after: 86_400).isEmpty)
    }

    @Test("a connected Mac, a Mac that stopped on purpose, or one without a variable is left alone")
    func leftAlone() {
        #expect(decide([watch()], live: ["damian/mini"], after: 3_600).isEmpty)
        #expect(decide([watch(serving: false)], after: 3_600).isEmpty)
        #expect(decide([watch(variable: .some(nil))], after: 3_600).isEmpty)
    }

    @Test("another connected Mac serving the same target keeps it")
    func servedElsewhere() {
        #expect(decide([watch("mini"), watch("studio")], live: ["damian/studio"], after: 3_600).isEmpty)
    }

    @Test("the fallback is set once; a job is rerouted once")
    func once() {
        let decisions = decide([watch(flipped: ["funico-nv"])], after: 3_600, rerouted: [1])
        #expect(decisions.isEmpty)
        #expect(decide([watch(flipped: ["funico-nv"])], after: 3_600).count == 1)
    }

    @Test("the limit is clamped and defaults to ten minutes")
    func limits() {
        #expect(MacWatch(login: "a", mac: "b", targets: [], variable: nil).limitSeconds == 600)
        #expect(MacWatch(login: "a", mac: "b", targets: [], variable: nil, limitSeconds: 5).limitSeconds == 120)
        #expect(MacWatch(login: "a", mac: "b", targets: [], variable: nil, limitSeconds: 999_999).limitSeconds == 86_400)
    }

    @Test("serving values: one label, or a JSON array for fromJSON")
    func servingLabels() {
        #expect(WatchdogPolicy.servingLabels("homerun") == ["homerun"])
        #expect(WatchdogPolicy.servingLabels(#" ["self-hosted","homerun"] "#) == ["self-hosted", "homerun"])
    }

    @Test("targets cover their repositories")
    func covers() {
        #expect(RunnerTarget(owner: "Funico-NV").covers(repository: "funico-nv/app"))
        #expect(!RunnerTarget(owner: "funico").covers(repository: "funico-nv/app"))
        #expect(RunnerTarget(owner: "solo", repository: "tool").covers(repository: "Solo/Tool"))
        #expect(!RunnerTarget(owner: "solo", repository: "tool").covers(repository: "solo/tools"))
    }
}
