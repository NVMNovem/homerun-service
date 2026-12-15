import Foundation
import GitHubAccessVapor
import Testing

@testable import HomerunService

@Suite("Admin check")
struct AdminCheckTests {

    typealias Facts = AdminCheck.Facts
    static let org = RunnerTarget(owner: "funico-nv")
    static let repo = RunnerTarget(owner: "funico-nv", repository: "app")
    static let owner = GitHubOrganizationMembership(state: "active", role: "admin")

    @Test("decisions", arguments: [
        (Facts(login: "damian", target: org, accountIsOrganization: true, membership: owner), true),
        (Facts(login: "damian", target: repo, accountIsOrganization: true, membership: owner), true),
        (Facts(login: "dev", target: org, accountIsOrganization: true, membership: .init(state: "active", role: "member")), false),
        (Facts(login: "new", target: org, accountIsOrganization: true, membership: .init(state: "pending", role: "admin")), false),
        (Facts(login: "dev", target: org, accountIsOrganization: true, permission: .init(permission: "admin")), false),
        (Facts(login: "dev", target: repo, accountIsOrganization: true, permission: .init(permission: "admin", roleName: "admin")), true),
        (Facts(login: "dev", target: repo, accountIsOrganization: true, permission: .init(permission: "write", roleName: "maintain")), false),
        (Facts(login: "stranger", target: repo, accountIsOrganization: true), false),
        (Facts(login: "Solo", target: RunnerTarget(owner: "solo", repository: "tool"), accountIsOrganization: false), true),
        (Facts(login: "damian", target: RunnerTarget(owner: "solo"), accountIsOrganization: false, membership: owner), false),
    ])
    func decides(facts: Facts, expected: Bool) {
        #expect(AdminCheck.isAdmin(facts) == expected)
    }

    @Test("against GitHub: installed accounts are checked, others are not installed; decisions are cached")
    func againstGitHub() async throws {
        try await ServiceHarness.run { harness in
            let check = harness.app.homerun.adminCheck
            do { let value = try await check.decide(login: "damian", target: Self.org); #expect(value == .admin(installationID: 7)) }
            do { let value = try await check.decide(login: "dev", target: Self.repo); #expect(value == .notAdmin) }
            do { let value = try await check.decide(login: "solo", target: RunnerTarget(owner: "solo", repository: "tool")); #expect(value == .admin(installationID: 8)) }
            do { let value = try await check.decide(login: "damian", target: RunnerTarget(owner: "elsewhere")); #expect(value == .notInstalled) }

            let calls = harness.github.requests.count
            do { let value = try await check.decide(login: "damian", target: Self.org); #expect(value == .admin(installationID: 7)) }
            #expect(harness.github.requests.count == calls)
        }
    }
}
