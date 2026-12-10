import Foundation

/// The Macs signed in to this service, by the SHA-256 of their bearer value, in `sessions.json`.
public actor SessionStore {

    private let file: JSONFile<[String: ServiceSession]>
    private let lifetime: TimeInterval
    private var sessions: [String: ServiceSession]?
    /// Last-used times are written at most this often, so every request is not a disk write.
    private let touchInterval: TimeInterval = 3600

    public init(directory: URL, lifetime: TimeInterval) {
        self.file = JSONFile(url: directory.appendingPathComponent("sessions.json"))
        self.lifetime = lifetime
    }

    private func loaded() throws -> [String: ServiceSession] {
        if let sessions { return sessions }
        let read = try file.read() ?? [:]
        sessions = read
        return read
    }

    /// Creates a session and returns its bearer value, which exists only in this return value.
    public func create(login: String, machine: String?, now: Date = Date()) throws -> String {
        var all = try loaded().filter { now.timeIntervalSince($0.value.lastUsedAt) < lifetime }
        let bearer = ServiceSession.newBearer()
        let hash = ServiceSession.hash(of: bearer)
        all[hash] = ServiceSession(hash: hash, login: login, machine: machine, createdAt: now, lastUsedAt: now)
        try file.write(all)
        sessions = all
        return bearer
    }

    /// The session for `bearer`, or `nil` when it is unknown or has not been used for too long.
    public func session(for bearer: String, now: Date = Date()) throws -> ServiceSession? {
        guard bearer.hasPrefix("hrs_"), bearer.count < 200 else { return nil }
        var all = try loaded()
        let hash = ServiceSession.hash(of: bearer)
        guard var session = all[hash] else { return nil }
        guard now.timeIntervalSince(session.lastUsedAt) < lifetime else {
            all[hash] = nil
            try file.write(all)
            sessions = all
            return nil
        }
        if now.timeIntervalSince(session.lastUsedAt) > touchInterval {
            session.lastUsedAt = now
            all[hash] = session
            try file.write(all)
            sessions = all
        }
        return session
    }

    /// Signs a Mac out.
    public func revoke(bearer: String) throws {
        var all = try loaded()
        all[ServiceSession.hash(of: bearer)] = nil
        try file.write(all)
        sessions = all
    }

    public func count() throws -> Int { try loaded().count }
}
