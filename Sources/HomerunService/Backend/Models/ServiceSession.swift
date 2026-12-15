import Crypto
import Foundation

/// A Mac signed in through the device flow. Only the SHA-256 of the bearer value is kept, so a
/// copy of the data directory does not let anyone act as a Mac.
public struct ServiceSession: Codable, Sendable, Equatable {

    /// Lowercase hex SHA-256 of the bearer value.
    public var hash: String
    public var login: String
    /// A name the Mac gave itself, for the audit log.
    public var machine: String?
    public var createdAt: Date
    public var lastUsedAt: Date

    public init(hash: String, login: String, machine: String? = nil, createdAt: Date, lastUsedAt: Date) {
        self.hash = hash
        self.login = login
        self.machine = machine
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
    }

    /// A fresh bearer value: `hrs_` and 32 random bytes, base64url.
    public static func newBearer() -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        let encoded = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "hrs_" + encoded
    }

    public static func hash(of bearer: String) -> String {
        SHA256.hash(data: Data(bearer.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
