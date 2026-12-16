import Foundation

/// The watches, in `watches.json` (0600) in the data directory.
public actor MacWatchStore {

    private let file: JSONFile<[MacWatch]>
    private var watches: [String: MacWatch]?

    public init(directory: URL) {
        file = JSONFile(url: directory.appendingPathComponent("watches.json"))
    }

    public func all() throws -> [MacWatch] {
        try load().values.sorted { $0.key < $1.key }
    }

    public func watch(_ key: String) throws -> MacWatch? { try load()[key] }

    public func save(_ watch: MacWatch) throws {
        var all = try load()
        all[watch.key] = watch
        try persist(all)
    }

    public func remove(_ key: String) throws {
        var all = try load()
        guard all.removeValue(forKey: key) != nil else { return }
        try persist(all)
    }

    /// After a restart nobody knows how long a Mac was silent while the service was down: each
    /// watch starts its limit again from `now`. Watches unseen for `forgetAfter` are dropped.
    public func restart(now: Date = Date(), forgetAfter: TimeInterval = 30 * 24 * 3600) throws {
        var all = try load()
        all = all.filter { now.timeIntervalSince($0.value.lastSeen) < forgetAfter }
        for key in all.keys { all[key]?.lastSeen = max(all[key]!.lastSeen, now) }
        try persist(all)
    }

    private func load() throws -> [String: MacWatch] {
        if let watches { return watches }
        let loaded = Dictionary((try file.read() ?? []).map { ($0.key, $0) }, uniquingKeysWith: { $1 })
        watches = loaded
        return loaded
    }

    private func persist(_ all: [String: MacWatch]) throws {
        watches = all
        try file.write(all.values.sorted { $0.key < $1.key })
    }
}
