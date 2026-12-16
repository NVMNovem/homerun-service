import Foundation
import GitHubAccessVapor
import Testing

@testable import HomerunService

@Suite("Watchdog")
struct WatchdogTests {

    let variable = EventMessage.Variable(name: "HOMERUN_RUNNER", serving_value: "homerun", fallback_value: "ubuntu-24.04")

    /// A Mac serving `funico-nv/app` that connected at `start` and then dropped off.
    func silentMac(_ harness: ServiceHarness, start: Date) async throws {
        let box = Outbox()
        let watch = MacWatch(login: "damian", mac: "mini",
                             targets: [MacWatch.Target(target: RunnerTarget(owner: "funico-nv", repository: "app"), installationID: 7)],
                             variable: variable)
        let link = try await harness.app.homerun.events.connect(watch, send: box.send, close: box.close, now: start)
        try await harness.app.homerun.events.disconnect(link.id, clean: false)
    }

    @Test("a silent Mac with a waiting job: nothing before the limit; then the fallback, the reroute and the audit")
    func flipsAfterLimit() async throws {
        try await ServiceHarness.run { harness in
            let start = Date()
            try await silentMac(harness, start: start)
            await harness.app.homerun.jobs.apply(try jobEvent("queued", id: 41, run: 410, labels: ["homerun"]))
            await harness.app.homerun.jobs.apply(try jobEvent("queued", id: 42, run: 420, labels: ["self-hosted", "macOS", "homerun"]))
            let watchdog = harness.app.homerun.watchdog
            let scope = GitHubRunnerScope.repository("funico-nv/app")

            #expect(await watchdog.tick(now: start.addingTimeInterval(300)).isEmpty)
            #expect(harness.github.variables(in: scope)["HOMERUN_RUNNER"] == nil)

            #expect(await watchdog.tick(now: start.addingTimeInterval(601)).count == 2)
            #expect(harness.github.variables(in: scope)["HOMERUN_RUNNER"] == "ubuntu-24.04")
            #expect(harness.rerouter.runs == ["funico-nv/app#410@7"])
            let actions = try await harness.audit().map(\.action)
            #expect(actions == [.fallbackSet, .jobRerouted])

            // Nothing twice.
            #expect(await watchdog.tick(now: start.addingTimeInterval(700)).isEmpty)

            // The Mac comes back: it is told to take the variable back, and is no longer overdue.
            let box = Outbox()
            let watch = MacWatch(login: "damian", mac: "mini",
                                 targets: [MacWatch.Target(target: RunnerTarget(owner: "funico-nv", repository: "app"), installationID: 7)],
                                 variable: variable)
            let back = try await harness.app.homerun.events.connect(watch, send: box.send, close: box.close)
            #expect(back.welcome.fallback_active == ["funico-nv/app"])
            #expect(await watchdog.tick(now: Date().addingTimeInterval(3_600)).isEmpty)
        }
    }

    @Test("a repository no webhook mentioned is asked on GitHub")
    func asksGitHub() async throws {
        try await ServiceHarness.run { harness in
            let start = Date()
            try await silentMac(harness, start: start)
            harness.github.addJob(GitHubWorkflowJob(id: 51, runID: 510, status: "queued", labels: ["homerun"]), in: "funico-nv/app")
            let decisions = await harness.app.homerun.watchdog.tick(now: start.addingTimeInterval(601))
            #expect(decisions.count == 2)
            #expect(harness.github.variables(in: .repository("funico-nv/app"))["HOMERUN_RUNNER"] == "ubuntu-24.04")
        }
    }

    @Test("the hello check refuses targets the user does not administer and foreign variables")
    func helloChecks() async throws {
        try await ServiceHarness.run { harness in
            let context = harness.app.homerun
            let damian = try await context.sessions.session(for: try await harness.session("damian"))!
            let dev = try await context.sessions.session(for: try await harness.session("dev"))!
            let hello = EventMessage.Hello(mac: "mini", targets: [RunnerTarget(owner: "funico-nv")], variable: variable)

            let watch = try await EventController.watch(for: hello, session: damian, context: context)
            #expect(watch.targets == [MacWatch.Target(target: RunnerTarget(owner: "funico-nv"), installationID: 7)])

            await #expect(throws: EventController.Refused.self) {
                _ = try await EventController.watch(for: hello, session: dev, context: context)
            }
            var foreign = hello
            foreign.variable = EventMessage.Variable(name: "DEPLOY_TARGET", serving_value: "a", fallback_value: "b")
            await #expect(throws: EventController.Refused.self) {
                _ = try await EventController.watch(for: foreign, session: damian, context: context)
            }
        }
    }
}
