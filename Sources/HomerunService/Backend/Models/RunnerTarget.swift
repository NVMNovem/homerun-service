import Foundation
import GitHubAccessVapor
import Vapor

/// An organisation or user account (`owner`), or one repository of it: what a Mac serves.
public struct RunnerTarget: Codable, Sendable, Hashable, CustomStringConvertible {

    public var owner: String
    public var repository: String?

    public init(owner: String, repository: String? = nil) {
        self.owner = owner
        self.repository = repository
    }

    /// `owner` or `owner/repository`.
    public var description: String { repository.map { "\(owner)/\($0)" } ?? owner }

    public var fullName: String? { repository.map { "\(owner)/\($0)" } }

    /// Where runners and variables live on GitHub. An account target is the organisation's runners;
    /// personal accounts have no account-level runners, so they use repository targets.
    public var scope: GitHubRunnerScope {
        fullName.map(GitHubRunnerScope.repository) ?? .organization(owner)
    }

    /// Refuses anything that is not a plain GitHub login and repository name.
    public func validated() throws -> RunnerTarget {
        guard Self.isLogin(owner), repository.map(Self.isRepositoryName) ?? true else {
            throw Abort(.badRequest, reason: "A target is an owner login and, optionally, a repository name.")
        }
        return self
    }

    /// From `?owner=…&repository=…`.
    public static func fromQuery(_ request: Request) throws -> RunnerTarget {
        guard let owner = request.query[String.self, at: "owner"] else {
            throw Abort(.badRequest, reason: "The query needs owner (and repository for a repository).")
        }
        return try RunnerTarget(owner: owner, repository: request.query[String.self, at: "repository"]).validated()
    }

    static func isLogin(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 39 && !value.hasPrefix("-")
            && value.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) && $0.isASCII || $0 == "-" }
    }

    static func isRepositoryName(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 100 && value != "." && value != ".."
            && value.unicodeScalars.allSatisfy { ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || "-_.".unicodeScalars.contains($0) }
    }
}
