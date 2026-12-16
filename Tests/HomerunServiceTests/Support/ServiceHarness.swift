import Foundation
import GitHubAccessModels
import GitHubAccessVapor
import GitHubAccessVaporTesting
import NIOConcurrencyHelpers
import Testing
import VaporTesting

@testable import HomerunService

/// A device flow that answers what the test scripts, without GitHub.
final class ScriptedDeviceAuthorizer: DeviceAuthorizer, @unchecked Sendable {
    private let lock = NIOLock()
    private var outcomes: [DevicePollOutcome] = []

    func script(_ outcomes: DevicePollOutcome...) { lock.withLock { self.outcomes = outcomes } }

    func start(clientID: String) async throws -> DeviceAuthorization {
        DeviceAuthorization(deviceCode: "device-123", userCode: "ABCD-1234", verificationURI: "https://github.com/login/device",
                            expiresIn: 900, interval: 5)
    }

    func poll(clientID: String, clientSecret: String?, deviceCode: String) async throws -> DevicePollOutcome {
        lock.withLock { outcomes.isEmpty ? .pending : outcomes.removeFirst() }
    }
}

/// The service against a FakeGitHub, with:
/// - organisation `funico-nv` (installation 7) with repositories `funico-nv/app` (private) and
///   `funico-nv/site` (public), owner `damian`, member `dev`, runner group 3 (private only) and
///   group 4 (allows public);
/// - personal account `solo` (installation 8) with `solo/tool`.
struct ServiceHarness {
    let app: Application
    let github: FakeGitHub
    let directory: URL
    let device: ScriptedDeviceAuthorizer
    let rerouter: RecordingRerouter

    static let webhookSecret = "whsec-test"

    static func run(
        registered: Bool = true, setupCode: String = "SETUPCODE", publicApp: Bool = false,
        limits: ServiceConfiguration.RateLimits = .init(), slugOnGitHub: String = "homerun-funico",
        _ body: (ServiceHarness) async throws -> Void
    ) async throws {
        let github = try await FakeGitHub()
        github.appSlug = slugOnGitHub
        let app = try await Application.make(.testing)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("homerun-service-\(UUID().uuidString)")
        let device = ScriptedDeviceAuthorizer()
        let rerouter = RecordingRerouter()
        do {
            if registered {
                try await AppRegistrationStore(directory: directory).saveIfAbsent(AppRegistration(
                    appID: Int64(github.appID)!, slug: "homerun-funico", clientID: "Iv1.client", clientSecret: "client-secret-value",
                    webhookSecret: webhookSecret, privateKeyPEM: TestAppKey.pem, ownerLogin: "funico-nv"
                ))
            }
            github.addInstallation(
                GitHubInstallation(id: 7, account: GitHubAccount(login: "funico-nv", type: "Organization"), targetType: "Organization"),
                repositories: [GitHubRepositoryRef(fullName: "funico-nv/app"), GitHubRepositoryRef(fullName: "funico-nv/site")]
            )
            github.addInstallation(
                GitHubInstallation(id: 8, account: GitHubAccount(login: "solo", type: "User"), targetType: "User"),
                repositories: [GitHubRepositoryRef(fullName: "solo/tool")]
            )
            github.setMembership(GitHubOrganizationMembership(state: "active", role: "admin"), of: "damian", in: "funico-nv")
            github.setMembership(GitHubOrganizationMembership(state: "active", role: "member"), of: "dev", in: "funico-nv")
            github.addRepositoryDetails(GitHubRepositoryDetails(fullName: "funico-nv/app", isPrivate: true), runsForkPullRequestWorkflows: false)
            github.addRepositoryDetails(GitHubRepositoryDetails(fullName: "funico-nv/site", isPrivate: false))
            github.addRepositoryDetails(GitHubRepositoryDetails(fullName: "solo/tool", isPrivate: true))
            github.addRunnerGroup(GitHubRunnerGroup(id: 1, name: "Default", allowsPublicRepositories: true), organization: "funico-nv")
            github.addRunnerGroup(GitHubRunnerGroup(id: 3, name: "homerun", allowsPublicRepositories: false), organization: "funico-nv")
            github.addRunnerGroup(GitHubRunnerGroup(id: 4, name: "open", allowsPublicRepositories: true), organization: "funico-nv")

            var configuration = ServiceConfiguration(
                publicURL: URL(string: "https://homerun.example.com")!, dataDirectory: directory, setupCode: setupCode,
                gitHubURL: github.baseURL, gitHubAPIURL: github.baseURL
            )
            configuration.limits = limits
            configuration.publicApp = publicApp
            try await HomerunService.configure(app, configuration: configuration, deviceAuthorizer: device,
                                               rerouter: rerouter, runsWatchdog: false)
            try await body(ServiceHarness(app: app, github: github, directory: directory, device: device, rerouter: rerouter))
        } catch {
            try? await app.asyncShutdown()
            await github.shutdown()
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
        try await app.asyncShutdown()
        await github.shutdown()
        try? FileManager.default.removeItem(at: directory)
    }

    /// A session for `login`, as the device flow would create it.
    func session(_ login: String, machine: String? = "test-mac") async throws -> String {
        try await app.homerun.sessions.create(login: login, machine: machine)
    }

    /// Sends a request and returns the response.
    @discardableResult
    func send(
        _ method: HTTPMethod, _ path: String, session: String? = nil, json: (any Encodable & Sendable)? = nil,
        headers: HTTPHeaders = [:], body: ByteBuffer? = nil
    ) async throws -> TestingHTTPResponse {
        var headers = headers
        if let session { headers.bearerAuthorization = .init(token: session) }
        var buffer = body
        if let json {
            headers.contentType = .json
            buffer = ByteBuffer(data: try JSONEncoder().encode(json))
        }
        var captured: TestingHTTPResponse?
        try await app.testing().test(method, path, headers: headers, body: buffer) { response in
            captured = response
        }
        return captured!
    }

    /// Everything the service wrote to its data directory, as one string.
    func dataDirectoryText() throws -> String {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        return try files.map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }.joined(separator: "\n")
    }

    func audit() async throws -> [AuditEntry] { try await app.homerun.audit.entries() }
}

/// A mint request body.
struct Mint: Encodable, Sendable {
    var target: RunnerTarget
    var name: String = "homerun-mac-1"
    var labels: [String] = ["self-hosted", "linux", "arm64", "homerun"]
    var runner_group_id: Int64? = 3
    var allow_public_repository: Bool? = nil
}
