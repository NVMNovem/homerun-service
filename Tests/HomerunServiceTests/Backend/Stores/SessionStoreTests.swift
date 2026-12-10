import Foundation
import Testing

@testable import HomerunService

@Suite("Sessions")
struct SessionStoreTests {

    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("sessions-\(UUID().uuidString)")
    }

    @Test("only the hash is written, with 0600, and a new store reads it back")
    func persistsHashOnly() async throws {
        let directory = directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bearer = try await SessionStore(directory: directory, lifetime: 3600).create(login: "damian", machine: nil)
        #expect(bearer.hasPrefix("hrs_") && bearer.count > 40)
        let file = directory.appendingPathComponent("sessions.json")
        let text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
        #expect(!text.contains(bearer))
        let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        let reread = try await SessionStore(directory: directory, lifetime: 3600).session(for: bearer)
        #expect(reread?.login == "damian")
    }

    @Test("a session unused for longer than its lifetime is gone")
    func expires() async throws {
        let directory = directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SessionStore(directory: directory, lifetime: 60)
        let now = Date()
        let bearer = try await store.create(login: "damian", machine: nil, now: now)
        let early = try await store.session(for: bearer, now: now.addingTimeInterval(59))
        #expect(early != nil)
        let late = try await store.session(for: bearer, now: now.addingTimeInterval(61))
        #expect(late == nil)
        let count = try await store.count()
        #expect(count == 0)
    }

    @Test("values that are not sessions are refused without a lookup")
    func refusesGarbage() async throws {
        let store = SessionStore(directory: directory(), lifetime: 60)
        let token = try await store.session(for: "ghs_token")
        #expect(token == nil)
        let long = try await store.session(for: "hrs_" + String(repeating: "a", count: 500))
        #expect(long == nil)
    }
}
