import Foundation
import GitHubAccessVapor
import GitHubAccessVaporTesting
import Testing
import VaporTesting

@testable import HomerunService

@Suite("Scope API", .serialized)
struct ScopeControllerTests {

    @Test("accounts lists only what the user administers")
    func accounts() async throws {
        try await ServiceHarness.run { harness in
            func accounts(_ login: String) async throws -> [ServiceAPI.Account] {
                let response = try await harness.send(.GET, "v1/accounts", session: try await harness.session(login))
                #expect(response.status == .ok)
                return try response.content.decode(ServiceAPI.Accounts.self).accounts
            }
            let damian = try await accounts("damian"), solo = try await accounts("solo"), dev = try await accounts("dev")
            #expect(damian == [ServiceAPI.Account(login: "funico-nv", type: "Organization")])
            #expect(solo == [ServiceAPI.Account(login: "solo", type: "User")])
            #expect(dev.isEmpty)
            let anonymous = try await harness.send(.GET, "v1/accounts")
            #expect(anonymous.status == .unauthorized)
        }
    }

    @Test("an org admin gets its runner groups with the public flag; others are refused")
    func runnerGroups() async throws {
        try await ServiceHarness.run { harness in
            let response = try await harness.send(.GET, "v1/orgs/funico-nv/runner-groups", session: try await harness.session("damian"))
            #expect(response.status == .ok)
            let groups = try response.content.decode(ServiceAPI.RunnerGroups.self).runner_groups
            #expect(groups.map(\.id) == [1, 3, 4])
            #expect(groups.map(\.allows_public_repositories) == [true, false, true])
            let member = try await harness.send(.GET, "v1/orgs/funico-nv/runner-groups", session: try await harness.session("dev"))
            #expect(member.status == .forbidden)
        }
    }

    @Test("repositories of an administered account, and only of that account")
    func repositories() async throws {
        try await ServiceHarness.run { harness in
            let damian = try await harness.session("damian")
            let response = try await harness.send(.GET, "v1/accounts/funico-nv/repositories", session: damian)
            #expect(response.status == .ok)
            let list = try response.content.decode(ServiceAPI.Repositories.self).repositories
            #expect(list.map(\.full_name) == ["funico-nv/app", "funico-nv/site"])
            let foreign = try await harness.send(.GET, "v1/accounts/solo/repositories", session: damian)
            #expect(foreign.status == .forbidden)
            let solo = try await harness.send(.GET, "v1/accounts/solo/repositories", session: try await harness.session("solo"))
            let soloList = try solo.content.decode(ServiceAPI.Repositories.self).repositories.map(\.full_name)
            #expect(soloList == ["solo/tool"])
            let bad = try await harness.send(.GET, "v1/accounts/a..b/repositories", session: damian)
            #expect(bad.status == .badRequest)
        }
    }
}
