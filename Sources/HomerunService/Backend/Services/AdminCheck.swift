import Foundation
import GitHubAccessModels
import GitHubAccessVapor
import Vapor

/// Decides whether a signed-in GitHub user administers a target, asking GitHub as the App's
/// installation so no user token has to be kept.
///
/// - Organisation: an active organisation owner.
/// - Repository of an organisation: an organisation owner, or a repository admin.
/// - Personal account, or a repository of one: the account itself.
///
/// Decisions are reused for a minute, so a pool's polling does not turn into membership calls.
/// Anything GitHub does not answer clearly is a refusal.
public actor AdminCheck {

    public enum Decision: Sendable, Equatable {
        case admin(installationID: Int64)
        case notAdmin
        /// The App is not installed on the target's account.
        case notInstalled
    }

    /// The facts a decision is made from.
    public struct Facts: Sendable, Equatable {
        public var login: String
        public var target: RunnerTarget
        public var accountIsOrganization: Bool
        public var membership: GitHubOrganizationMembership?
        public var permission: GitHubCollaboratorPermission?

        public init(
            login: String, target: RunnerTarget, accountIsOrganization: Bool,
            membership: GitHubOrganizationMembership? = nil, permission: GitHubCollaboratorPermission? = nil
        ) {
            self.login = login
            self.target = target
            self.accountIsOrganization = accountIsOrganization
            self.membership = membership
            self.permission = permission
        }
    }

    /// The rule itself, without GitHub.
    public static func isAdmin(_ facts: Facts) -> Bool {
        guard facts.accountIsOrganization else {
            // A personal account has exactly one administrator: itself.
            return facts.login.lowercased() == facts.target.owner.lowercased()
        }
        if facts.membership?.isActiveAdmin == true { return true }
        guard facts.target.repository != nil else { return false }
        return facts.permission?.isAdmin == true
    }

    private struct Key: Hashable { var login: String; var target: RunnerTarget }
    private struct Cached { var decision: Decision; var expiresAt: Date }

    private let application: Application
    private let lifetime: TimeInterval
    private var cache: [Key: Cached] = [:]

    public init(application: Application, lifetime: TimeInterval) {
        self.application = application
        self.lifetime = lifetime
    }

    public func decide(login: String, target: RunnerTarget, now: Date = Date()) async throws -> Decision {
        let key = Key(login: login.lowercased(), target: RunnerTarget(owner: target.owner.lowercased(), repository: target.repository?.lowercased()))
        if let cached = cache[key], cached.expiresAt > now { return cached.decision }

        let decision = try await ask(login: login, target: target)
        cache[key] = Cached(decision: decision, expiresAt: now.addingTimeInterval(lifetime))
        if cache.count > 5_000 { cache = cache.filter { $0.value.expiresAt > now } }
        return decision
    }

    private func ask(login: String, target: RunnerTarget) async throws -> Decision {
        let access = application.gitHubAccess
        let installation: GitHubInstallation?
        if let fullName = target.fullName {
            installation = try await access.installation(forRepository: fullName)
        } else if let organization = try await access.installation(forOrganization: target.owner) {
            installation = organization
        } else {
            installation = try await access.installation(forUser: target.owner)
        }
        guard let installation, !installation.isSuspended else { return .notInstalled }

        let isOrganization = installation.targetType?.rawValue == "Organization" || installation.account?.type?.rawValue == "Organization"
        var facts = Facts(login: login, target: target, accountIsOrganization: isOrganization)
        if isOrganization {
            let client = access.client(for: installation.id)
            facts.membership = try await client.organizationMembership(of: login, in: target.owner)
            if facts.membership?.isActiveAdmin != true, let fullName = target.fullName {
                do {
                    facts.permission = try await client.collaboratorPermission(of: login, in: fullName)
                } catch let error as GitHubAPIError where error.kind == .notFound {
                    facts.permission = nil
                }
            }
        }
        return Self.isAdmin(facts) ? .admin(installationID: installation.id) : .notAdmin
    }
}
