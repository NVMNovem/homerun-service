import Foundation
import GitHubAccessVapor

/// What the watchdog does about Macs that went silent, decided without GitHub.
///
/// A Mac is **overdue** once it has sent nothing for its limit (10 minutes by default) while it
/// said it was serving. A short outage stays under the limit and changes nothing. An overdue Mac
/// with jobs waiting for it gets, per target:
///
/// 1. **Fallback:** its routing variable set to the fallback value, so new runs go to
///    GitHub-hosted runners. Not where another Mac is connected and serves the same target.
/// 2. **Reroute:** each waiting job that was routed by the variable (its labels are exactly the
///    serving value) is cancelled and re-run, which evaluates `runs-on` again with the fallback.
///    Jobs that name Homerun's labels directly (macOS jobs, `[self-hosted, homerun]`) keep waiting
///    for the Mac, as their workflow asks.
///
/// Without a routing variable there is nothing to switch, so nothing happens.
public enum WatchdogPolicy {

    public enum Decision: Sendable, Equatable {
        case fallback(watch: String, target: MacWatch.Target)
        case reroute(watch: String, target: RunnerTarget, repository: String, job: GitHubWorkflowJob)
    }

    /// - Parameters:
    ///   - live: Keys of watches with an open socket.
    ///   - jobs: Queued jobs per repository (`owner/name`, any case).
    ///   - rerouted: Job ids already cancelled for a re-run.
    public static func decide(watches: [MacWatch], live: Set<String>, jobs: [String: [GitHubWorkflowJob]],
                              rerouted: Set<Int64>, now: Date) -> [Decision] {
        let servingElsewhere = Set(watches.filter { $0.serving && live.contains($0.key) }
            .flatMap { $0.targets.map { $0.target.description.lowercased() } })
        var decisions: [Decision] = []
        for watch in watches where isOverdue(watch, live: live, now: now) {
            guard let variable = watch.variable else { continue }
            let routed = Set(servingLabels(variable.serving_value).map { $0.lowercased() })
            for target in watch.targets {
                let name = target.target.description.lowercased()
                guard !servingElsewhere.contains(name) else { continue }
                var waiting: [(repository: String, job: GitHubWorkflowJob)] = []
                for (repository, list) in jobs where target.target.covers(repository: repository) {
                    for job in list where isForHomerun(job) { waiting.append((repository, job)) }
                }
                guard !waiting.isEmpty else { continue }
                if !watch.fallbackActive.contains(where: { $0.lowercased() == name }) {
                    decisions.append(.fallback(watch: watch.key, target: target))
                }
                for (repository, job) in waiting.sorted(by: { $0.job.id < $1.job.id })
                where !rerouted.contains(job.id) && Set(job.labels.map { $0.lowercased() }) == routed {
                    decisions.append(.reroute(watch: watch.key, target: target.target, repository: repository, job: job))
                }
            }
        }
        return decisions
    }

    public static func isOverdue(_ watch: MacWatch, live: Set<String>, now: Date) -> Bool {
        watch.serving && !live.contains(watch.key) && now.timeIntervalSince(watch.lastSeen) >= TimeInterval(watch.limitSeconds)
    }

    /// The labels Homerun runners carry: `homerun` on Linux, `homerun-macos` on macOS and
    /// `homerun-x64` on Intel (X64) Linux, so neither is ever given a job meant for plain Linux.
    public static let productLabels: Set<String> = ["homerun", "homerun-macos", "homerun-x64"]

    /// A job a Homerun runner could take: it names one of ``productLabels``.
    public static func isForHomerun(_ job: GitHubWorkflowJob) -> Bool {
        job.labels.contains { productLabels.contains($0.lowercased()) }
    }

    /// The labels `runs-on: ${{ vars.X }}` gives a job: a JSON array (with `fromJSON`) or one label.
    public static func servingLabels(_ value: String) -> [String] {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("["), let labels = try? JSONDecoder().decode([String].self, from: Data(trimmed.utf8)) {
            return labels
        }
        return [trimmed]
    }
}
