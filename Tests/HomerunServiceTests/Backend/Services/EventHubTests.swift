import Foundation
import Testing

@testable import HomerunService

@Suite("EventHub")
struct EventHubTests {

    func hub() -> (EventHub, MacWatchStore, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hub-\(UUID().uuidString)")
        let store = MacWatchStore(directory: directory)
        return (EventHub(watches: store), store, directory)
    }

    func watch(_ mac: String, _ target: RunnerTarget) -> MacWatch {
        MacWatch(login: "damian", mac: mac, targets: [MacWatch.Target(target: target, installationID: 7)], variable: nil)
    }

    @Test("job events reach only the Macs serving the repository, and only when they name homerun")
    func routing() async throws {
        let (hub, _, _) = hub()
        let org = Outbox(), repo = Outbox(), other = Outbox()
        _ = try await hub.connect(watch("org", RunnerTarget(owner: "funico-nv")), send: org.send, close: org.close)
        _ = try await hub.connect(watch("repo", RunnerTarget(owner: "funico-nv", repository: "app")), send: repo.send, close: repo.close)
        _ = try await hub.connect(watch("other", RunnerTarget(owner: "solo")), send: other.send, close: other.close)

        #expect(try await hub.route(jobEvent("queued", id: 5)) == 2)
        #expect(try await hub.route(jobEvent("queued", id: 6, repository: "funico-nv/site")) == 1)
        #expect(try await hub.route(jobEvent("queued", id: 7, labels: ["ubuntu-24.04"])) == 0)

        #expect(org.sent.count == 2 && repo.sent.count == 1 && other.sent.isEmpty)
        let job = try JSONDecoder().decode(EventMessage.Job.self, from: Data(repo.sent[0].utf8))
        #expect(job == EventMessage.Job(action: "queued", repository: "funico-nv/app", id: 5, run_id: 9, labels: ["homerun"]))
    }

    @Test("a reconnect closes the old socket and hands back the targets the watchdog switched")
    func reconnect() async throws {
        let (hub, store, _) = hub()
        let first = Outbox(), second = Outbox()
        let target = RunnerTarget(owner: "funico-nv")
        let one = try await hub.connect(watch("mini", target), send: first.send, close: first.close)
        #expect(one.welcome.fallback_active.isEmpty)
        var saved = try await store.watch("damian/mini")!
        saved.fallbackActive = ["funico-nv"]
        try await store.save(saved)

        let two = try await hub.connect(watch("mini", target), send: second.send, close: second.close)
        #expect(first.closed == 1)
        #expect(two.welcome.fallback_active == ["funico-nv"])
        #expect(try await store.watch("damian/mini")?.fallbackActive == [])
        #expect(await hub.liveKeys() == ["damian/mini"])
    }

    @Test("bye ends the watch; a dropped socket keeps it, with its last sign of life")
    func disconnects() async throws {
        let (hub, store, _) = hub()
        let box = Outbox()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let link = try await hub.connect(watch("mini", RunnerTarget(owner: "funico-nv")), send: box.send, close: box.close, now: start)
        try await hub.seen(link.id, serving: true, now: start.addingTimeInterval(90))
        try await hub.disconnect(link.id, clean: false)
        let dropped = try await store.watch("damian/mini")!
        #expect(dropped.serving && dropped.lastSeen == start.addingTimeInterval(90))
        #expect(await hub.liveKeys().isEmpty)

        let again = try await hub.connect(watch("mini", RunnerTarget(owner: "funico-nv")), send: box.send, close: box.close)
        try await hub.disconnect(again.id, clean: true)
        #expect(try await store.watch("damian/mini")?.serving == false)
    }

    @Test("after a restart every limit starts again; long-gone Macs are forgotten")
    func restart() async throws {
        let (_, store, directory) = hub()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var old = watch("old", RunnerTarget(owner: "funico-nv")); old.lastSeen = start.addingTimeInterval(-40 * 86_400)
        var recent = watch("recent", RunnerTarget(owner: "funico-nv")); recent.lastSeen = start.addingTimeInterval(-300)
        try await store.save(old)
        try await store.save(recent)
        let reopened = MacWatchStore(directory: directory)
        try await reopened.restart(now: start)
        #expect(try await reopened.all().map(\.key) == ["damian/recent"])
        #expect(try await reopened.watch("damian/recent")?.lastSeen == start)
    }
}
