import GitHubAccessModels
import GitHubAccessVapor
import Vapor

/// What a Mac's setup may offer the signed-in user: the accounts they administer where the App
/// is installed, an organisation's runner groups, and an account's repositories. Read-only, and
/// every answer is limited to what the user administers.
struct ScopeController: RouteCollection {

    let context: ServiceContext

    /// At most this many installations are checked for one listing; a public App can be
    /// installed on many accounts and each organisation costs a membership call.
    static let maxInstallations = 500

    func boot(routes: any RoutesBuilder) throws {
        let v1 = routes.grouped("v1")
            .grouped(SessionAuthenticator(sessions: context.sessions, limiter: context.apiLimiter))
            .grouped(GitHubErrorMiddleware())
        v1.get("accounts", use: accounts)
        v1.get("accounts", ":owner", "repositories", use: repositories)
        v1.get("orgs", ":org", "runner-groups", use: runnerGroups)
    }

    func accounts(request: Request) async throws -> ServiceAPI.Accounts {
        _ = try await context.requireRegistration()
        let session = try request.serviceSession
        let installations = try await request.application.gitHubAccess.installations()
            .filter { !$0.isSuspended }
            .prefix(Self.maxInstallations)
        let candidates: [(login: String, organization: Bool)] = installations.compactMap { installation in
            guard let login = installation.account?.handle else { return nil }
            let organization = installation.targetType?.rawValue == "Organization" || installation.account?.type?.rawValue == "Organization"
            // A personal account is only ever administered by itself: skip the others without a call.
            if !organization, login.lowercased() != session.login.lowercased() { return nil }
            return (login, organization)
        }
        let adminCheck = context.adminCheck
        let accounts = await withTaskGroup(of: ServiceAPI.Account?.self) { group in
            for candidate in candidates {
                group.addTask {
                    // Anything unclear (an error included) leaves the account out.
                    guard case .admin = try? await adminCheck.decide(login: session.login, target: RunnerTarget(owner: candidate.login)) else { return nil }
                    return ServiceAPI.Account(login: candidate.login, type: candidate.organization ? "Organization" : "User")
                }
            }
            var found: [ServiceAPI.Account] = []
            for await account in group { if let account { found.append(account) } }
            return found
        }
        // Organisations first, then by name.
        return ServiceAPI.Accounts(accounts: accounts.sorted {
            ($0.type == "Organization" ? 0 : 1, $0.login.lowercased()) < ($1.type == "Organization" ? 0 : 1, $1.login.lowercased())
        })
    }

    func repositories(request: Request) async throws -> ServiceAPI.Repositories {
        let target = try RunnerTarget(owner: request.parameters.get("owner") ?? "").validated()
        let github = try await context.requireAdmin(of: target, on: request)
        let list = try await github.repositories()
            .filter { $0.owner.lowercased() == target.owner.lowercased() }
            .sorted { $0.fullName.lowercased() < $1.fullName.lowercased() }
        return ServiceAPI.Repositories(repositories: list.map { ServiceAPI.RepositorySummary(full_name: $0.fullName, private: $0.isPrivate, default_branch: $0.defaultBranch) })
    }

    func runnerGroups(request: Request) async throws -> ServiceAPI.RunnerGroups {
        let target = try RunnerTarget(owner: request.parameters.get("org") ?? "").validated()
        let github = try await context.requireAdmin(of: target, on: request)
        let groups = try await github.runnerGroups(organization: target.owner)
        return ServiceAPI.RunnerGroups(runner_groups: groups.map {
            ServiceAPI.RunnerGroup(id: $0.id, name: $0.name, allows_public_repositories: $0.allowsPublicRepositories)
        })
    }
}
