import Foundation
import Testing

@testable import HomerunService

@Suite("Audit log")
struct AuditLogTests {

    @Test("entries are appended as JSON lines in a 0600 file and read back in order")
    func appends() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("audit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let log = AuditLog(directory: directory)
        try await log.record(AuditEntry(actor: "damian", action: .runnerMinted, target: "funico-nv", runnerID: 1))
        try await log.record(AuditEntry(actor: "damian", action: .runnerRemoved, target: "funico-nv", runnerID: 1))
        let entries = try await log.entries()
        #expect(entries.map(\.action) == [.runnerMinted, .runnerRemoved])
        let permissions = try FileManager.default.attributesOfItem(atPath: log.url.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }
}
