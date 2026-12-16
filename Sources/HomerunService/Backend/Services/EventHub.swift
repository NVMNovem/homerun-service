import Foundation
import GitHubAccessVapor

/// The Macs connected to `GET /v1/events`, and the watches behind them.
///
/// Forwards each `workflow_job` webhook that names `homerun` to every connected Mac that serves
/// the job's repository, so a Mac starts a runner within a second instead of at its next poll.
/// Records every sign of life for the ``Watchdog``.
public actor EventHub {

    public typealias Send = @Sendable (String) -> Void

    private struct Link {
        var key: String
        var send: Send
        var close: @Sendable () -> Void
    }

    public static let heartbeatSeconds = 30

    private let watches: MacWatchStore
    private var links: [UUID: Link] = [:]
    /// Signs of life since the watch was last saved; written to disk only on connect, disconnect
    /// and by the watchdog, so a heartbeat is not a disk write.
    private var lastSeen: [String: Date] = [:]
    private var servingNow: [String: Bool] = [:]

    public init(watches: MacWatchStore) {
        self.watches = watches
    }

    /// Registers a Mac that said `hello`. An older socket of the same watch is closed. Returns the
    /// welcome: targets where the watchdog set the fallback value, which the Mac takes back.
    public func connect(_ watch: MacWatch, send: @escaping Send, close: @escaping @Sendable () -> Void,
                        now: Date = Date()) async throws -> (id: UUID, welcome: EventMessage.Welcome) {
        for (id, link) in links where link.key == watch.key {
            links[id] = nil
            link.close()
        }
        var watch = watch
        let previous = try await watches.watch(watch.key)
        let handBack = previous?.fallbackActive ?? []
        watch.fallbackActive = []
        watch.lastSeen = now
        try await watches.save(watch)
        lastSeen[watch.key] = now
        servingNow[watch.key] = watch.serving
        let id = UUID()
        links[id] = Link(key: watch.key, send: send, close: close)
        return (id, EventMessage.Welcome(heartbeat_seconds: Self.heartbeatSeconds, limit_seconds: watch.limitSeconds,
                                         fallback_active: handBack))
    }

    /// Any frame from the Mac. `serving` comes with a heartbeat.
    public func seen(_ id: UUID, serving: Bool? = nil, now: Date = Date()) async throws {
        guard let link = links[id] else { return }
        lastSeen[link.key] = now
        if let serving, servingNow[link.key] != serving {
            servingNow[link.key] = serving
            if var watch = try await watches.watch(link.key) {
                watch.serving = serving
                watch.lastSeen = now
                try await watches.save(watch)
            }
        }
    }

    /// The socket closed. After `bye` (`clean`) the Mac is no longer watched; otherwise its limit
    /// runs from the last sign of life.
    public func disconnect(_ id: UUID, clean: Bool) async throws {
        guard let link = links.removeValue(forKey: id) else { return }
        guard var watch = try await watches.watch(link.key) else { return }
        if clean { watch.serving = false }
        if let seen = lastSeen[link.key] { watch.lastSeen = max(watch.lastSeen, seen) }
        try await watches.save(watch)
    }

    /// Keys of watches with an open socket.
    public func liveKeys() -> Set<String> { Set(links.values.map(\.key)) }

    /// The watches with the latest signs of life folded in.
    public func currentWatches() async throws -> [MacWatch] {
        try await watches.all().map { watch in
            var watch = watch
            if let seen = lastSeen[watch.key] { watch.lastSeen = max(watch.lastSeen, seen) }
            if let serving = servingNow[watch.key] { watch.serving = serving }
            return watch
        }
    }

    /// Forwards a `workflow_job` webhook to the Macs serving its repository.
    @discardableResult
    public func route(_ event: GitHubWorkflowJobEvent) async throws -> Int {
        let job = event.workflowJob
        guard WatchdogPolicy.isForHomerun(job) else { return 0 }
        let repository = event.repository.fullName
        let watchesByKey = Dictionary(try await watches.all().map { ($0.key, $0) }, uniquingKeysWith: { $1 })
        let message = EventMessage.encode(EventMessage.Job(action: event.action.rawValue, repository: repository, id: job.id,
                                                           run_id: job.runID, labels: job.labels))
        var sent = 0
        for link in links.values where watchesByKey[link.key]?.covers(repository: repository) == true {
            link.send(message)
            sent += 1
        }
        return sent
    }
}
