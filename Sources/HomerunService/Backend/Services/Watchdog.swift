import Foundation
import GitHubAccessVapor
import Vapor

/// Every ``interval`` seconds, applies ``WatchdogPolicy`` to the watched Macs: sets the routing
/// variable of a silent Mac to its fallback value and reroutes the jobs that were waiting for it.
/// The Mac takes the variable back when it connects again (`welcome.fallback_active`).
public actor Watchdog {

    public static let interval = 30

    private let hub: EventHub
    private let store: MacWatchStore
    private let board: JobBoard
    private let application: Application
    private let audit: AuditLog
    private let rerouter: any JobRerouter
    private var rerouted: Set<Int64> = []

    public init(hub: EventHub, store: MacWatchStore, board: JobBoard, application: Application, audit: AuditLog,
                rerouter: any JobRerouter) {
        self.hub = hub
        self.store = store
        self.board = board
        self.application = application
        self.audit = audit
        self.rerouter = rerouter
    }

    /// One pass. Returns what it decided, for tests and the log.
    @discardableResult
    public func tick(now: Date = Date()) async -> [WatchdogPolicy.Decision] {
        let logger = application.logger
        do {
            let watches = try await hub.currentWatches()
            let live = await hub.liveKeys()
            let overdue = watches.filter { WatchdogPolicy.isOverdue($0, live: live, now: now) && $0.variable != nil }
            guard !overdue.isEmpty else { return [] }
            let jobs = await queuedJobs(for: overdue)
            let decisions = WatchdogPolicy.decide(watches: watches, live: live, jobs: jobs, rerouted: rerouted, now: now)
            for decision in decisions { await apply(decision, watches: watches, logger: logger) }
            return decisions
        } catch {
            logger.error("Watchdog pass failed: \(error)")
            return []
        }
    }

    private func queuedJobs(for watches: [MacWatch]) async -> [String: [GitHubWorkflowJob]] {
        var jobs = await board.allQueued()
        for watch in watches {
            for target in watch.targets {
                // A repository no webhook mentioned since start-up: ask GitHub once per pass.
                guard let fullName = target.target.fullName, await board.jobs(in: fullName) == nil, jobs[fullName.lowercased()] == nil
                else { continue }
                let client = application.gitHubAccess.client(for: target.installationID)
                if let fetched = try? await client.queuedJobs(in: fullName) { jobs[fullName.lowercased()] = fetched }
            }
        }
        return jobs
    }

    private func apply(_ decision: WatchdogPolicy.Decision, watches: [MacWatch], logger: Logger) async {
        switch decision {
        case let .fallback(key, target):
            guard let watch = watches.first(where: { $0.key == key }), let variable = watch.variable else { return }
            // The Mac may have come back during this pass.
            guard await !hub.liveKeys().contains(key) else { return }
            do {
                let client = application.gitHubAccess.client(for: target.installationID)
                try await client.setVariable(variable.name, value: variable.fallback_value, in: target.target.scope)
                var saved = try await store.watch(key) ?? watch
                saved.fallbackActive.append(target.target.description)
                try await store.save(saved)
                logger.notice("Watchdog: \(watch.mac) of \(watch.login) silent for \(watch.limitSeconds) s with jobs waiting; \(variable.name) at \(target.target) set to its fallback.")
                await record(AuditEntry(actor: "watchdog", machine: watch.mac, action: .fallbackSet, target: target.target.description,
                                        variable: variable.name, reason: "silent for more than \(watch.limitSeconds) s"), logger: logger)
            } catch {
                logger.error("Watchdog could not set \(variable.name) at \(target.target): \(error)")
            }
        case let .reroute(key, target, repository, job):
            rerouted.insert(job.id)
            guard let watch = watches.first(where: { $0.key == key }),
                  let installation = watch.targets.first(where: { $0.target == target })?.installationID else { return }
            do {
                try await rerouter.reroute(runID: job.runID, in: repository, installationID: installation)
                logger.notice("Watchdog: run \(job.runID) in \(repository) cancelled and re-run on the fallback.")
                await record(AuditEntry(actor: "watchdog", machine: watch.mac, action: .jobRerouted, target: repository,
                                        labels: job.labels, reason: "run \(job.runID), job \(job.id)"), logger: logger)
            } catch {
                logger.warning("Watchdog left job \(job.id) in \(repository) waiting: \(error)")
            }
        }
    }

    private func record(_ entry: AuditEntry, logger: Logger) async {
        do { try await audit.record(entry) } catch { logger.error("Could not write the audit log: \(error)") }
    }

    /// Runs ``tick(now:)`` until the application shuts down.
    struct Lifecycle: LifecycleHandler {
        let watchdog: Watchdog
        let task = TaskBox()

        func didBootAsync(_ application: Application) async throws {
            let watchdog = watchdog
            task.set(Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Watchdog.interval))
                    guard !Task.isCancelled else { return }
                    await watchdog.tick()
                }
            })
        }

        func shutdownAsync(_ application: Application) async {
            task.cancel()
        }
    }

    final class TaskBox: @unchecked Sendable {
        private let lock = NSLock()
        private var task: Task<Void, Never>?
        func set(_ task: Task<Void, Never>) { lock.lock(); self.task = task; lock.unlock() }
        func cancel() { lock.lock(); task?.cancel(); task = nil; lock.unlock() }
    }
}
