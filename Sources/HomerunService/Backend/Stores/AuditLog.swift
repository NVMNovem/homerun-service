import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Appends ``AuditEntry`` lines to `audit.jsonl` (0600) in the data directory.
///
/// The log records that a runner configuration was minted, for whom and where; never the
/// configuration, a token or a session.
public actor AuditLog {

    public nonisolated let url: URL
    private let encoder: JSONEncoder

    public init(directory: URL) {
        self.url = directory.appendingPathComponent("audit.jsonl")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        self.encoder = encoder
    }

    public func record(_ entry: AuditEntry) throws {
        var line = try encoder.encode(entry)
        line.append(0x0A)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(url.path, O_WRONLY | O_CREAT | O_APPEND, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path]) }
        defer { close(descriptor) }
        _ = line.withUnsafeBytes { systemWrite(descriptor, $0.baseAddress!, $0.count) }
    }

    /// Every entry, oldest first.
    public func entries() throws -> [AuditEntry] {
        guard let data = FileManager.default.contents(atPath: url.path) else { return [] }
        let decoder = JSONFile<AuditEntry>.decoder
        return try data.split(separator: 0x0A).map { try decoder.decode(AuditEntry.self, from: Data($0)) }
    }
}
