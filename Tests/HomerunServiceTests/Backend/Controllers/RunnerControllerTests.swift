import Foundation
import GitHubAccessVapor
import GitHubAccessVaporTesting
import Testing
import VaporTesting

@testable import HomerunService

@Suite("Runner API", .serialized)
struct RunnerControllerTests {

    @Test("an org admin gets a one-job config and nothing else; GitHub got the labels and group")
    func mintsForAdmin() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            let response = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: RunnerTarget(owner: "funico-nv")))
            #expect(response.status == .created)
            let body = try response.content.decode(ServiceAPI.MintResponse.self)
            #expect(body.encoded_jit_config == harness.github.jitConfig(forRunner: body.runner_id))
            let raw = response.body.string
            #expect(!raw.contains("ghs_"))
            let keys = Set((try JSONSerialization.jsonObject(with: Data(raw.utf8)) as! [String: Any]).keys)
            #expect(keys == ["runner_id", "encoded_jit_config"])
            #expect(response.headers.cacheControl?.noStore == true)
            let runner = try #require(harness.github.runners(in: .organization("funico-nv")).first)
            #expect(runner.labels.map(\.name) == ["self-hosted", "linux", "arm64", "homerun"])
        }
    }

    @Test("the audit log and data directory hold no config, token or session")
    func auditHoldsNoSecret() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            let response = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: RunnerTarget(owner: "funico-nv")))
            let config = try response.content.decode(ServiceAPI.MintResponse.self).encoded_jit_config
            try await harness.send(.PUT, "v1/variables/HOMERUN_RUNNER", session: session,
                                   json: ["target": ["owner": "funico-nv"], "value": "homerun"] as [String: AnyCodableValue])

            let audit = try await harness.audit()
            #expect(audit.map(\.action) == [.runnerMinted, .variableSet])
            #expect(audit.first?.actor == "damian")
            #expect(audit.first?.machine == "test-mac")

            let text = try harness.dataDirectoryText()
            #expect(!text.contains(config))
            #expect(!text.contains(session))
            for token in harness.github.issuedTokens { #expect(!text.contains(token)) }
        }
    }

    @Test("a member who is not an owner is refused with 403, and the refusal is audited")
    func refusesNonAdmin() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("dev")
            let response = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: RunnerTarget(owner: "funico-nv")))
            #expect(response.status == .forbidden)
            #expect(harness.github.runners(in: .organization("funico-nv")).isEmpty)
            let audit = try await harness.audit()
            #expect(audit.map(\.action) == [.refused])
            #expect(audit.first?.reason == "not an admin")
        }
    }

    @Test("a repository admin who is not an org owner may serve that repository")
    func repositoryAdmin() async throws {
        try await ServiceHarness.run { harness in
            harness.github.setPermission(GitHubCollaboratorPermission(permission: "admin", roleName: "admin"), of: "dev", in: "funico-nv/app")
            let session = try await harness.session("dev")
            let repo = try await harness.send(.POST, "v1/runners/jitconfig", session: session,
                                              json: Mint(target: RunnerTarget(owner: "funico-nv", repository: "app"), runner_group_id: nil))
            #expect(repo.status == .created)
            let org = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: RunnerTarget(owner: "funico-nv")))
            #expect(org.status == .forbidden)
        }
    }

    @Test("a personal account serves its own repositories, and nobody else does")
    func personalAccount() async throws {
        try await ServiceHarness.run { harness in
            let target = RunnerTarget(owner: "solo", repository: "tool")
            let own = try await harness.send(.POST, "v1/runners/jitconfig", session: try await harness.session("solo"),
                                             json: Mint(target: target, runner_group_id: nil))
            #expect(own.status == .created)
            let other = try await harness.send(.POST, "v1/runners/jitconfig", session: try await harness.session("damian"),
                                               json: Mint(target: target, runner_group_id: nil))
            #expect(other.status == .forbidden)
        }
    }

    @Test("public repositories are refused unless the Mac's owner confirmed them")
    func refusesPublicRepository() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            let target = RunnerTarget(owner: "funico-nv", repository: "site")
            let refused = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: target, runner_group_id: nil))
            #expect(refused.status == .forbidden)
            #expect(harness.github.runners(in: .repository("funico-nv/site")).isEmpty)
            let confirmed = try await harness.send(.POST, "v1/runners/jitconfig", session: session,
                                                   json: Mint(target: target, runner_group_id: nil, allow_public_repository: true))
            #expect(confirmed.status == .created)
        }
    }

    @Test("runner groups that allow public repositories are refused")
    func refusesOpenGroup() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            for group: Int64? in [4, nil] {
                let response = try await harness.send(.POST, "v1/runners/jitconfig", session: session,
                                                      json: Mint(target: RunnerTarget(owner: "funico-nv"), runner_group_id: group))
                #expect(response.status == .forbidden)
            }
            #expect(harness.github.runners(in: .organization("funico-nv")).isEmpty)
        }
    }

    @Test("a macOS or X64 runner carries its own label instead of homerun", arguments: [
        ["self-hosted", "macOS", "ARM64", "homerun-macos"], ["self-hosted", "Linux", "X64", "homerun-x64", "homerun-intel"],
    ])
    func mintsWithOtherProductLabels(labels: [String]) async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            let response = try await harness.send(.POST, "v1/runners/jitconfig", session: session,
                                                  json: Mint(target: RunnerTarget(owner: "funico-nv"), labels: labels))
            #expect(response.status == .created)
        }
    }

    @Test("runners without the Homerun labels, or with odd names, are refused")
    func refusesLabelsAndNames() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            let target = RunnerTarget(owner: "funico-nv")
            let unlabeled = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: target, labels: ["self-hosted", "linux"]))
            #expect(unlabeled.status == .forbidden)
            let badName = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: target, name: "../x"))
            #expect(badName.status == .badRequest)
            let badTarget = try await harness.send(.POST, "v1/runners/jitconfig", session: session, json: Mint(target: RunnerTarget(owner: "a/b")))
            #expect(badTarget.status == .badRequest)
        }
    }

    @Test("no session, an unknown session, or a revoked one is 401")
    func requiresSession() async throws {
        try await ServiceHarness.run { harness in
            do { let value = try await harness.send(.GET, "v1/runners?owner=funico-nv").status; #expect(value == .unauthorized) }
            do { let value = try await harness.send(.GET, "v1/runners?owner=funico-nv", session: "hrs_forged").status; #expect(value == .unauthorized) }
            let session = try await harness.session("damian")
            do { let value = try await harness.send(.DELETE, "v1/session", session: session).status; #expect(value == .noContent) }
            do { let value = try await harness.send(.GET, "v1/runners?owner=funico-nv", session: session).status; #expect(value == .unauthorized) }
        }
    }

    @Test("runners are listed, read, and removed; a gone runner is 404")
    func runnerLifecycle() async throws {
        try await ServiceHarness.run { harness in
            harness.github.addRunner(GitHubSelfHostedRunner(id: 5, name: "homerun-a", status: "online", busy: false), in: .organization("funico-nv"))
            let session = try await harness.session("damian")
            let list = try await harness.send(.GET, "v1/runners?owner=funico-nv", session: session)
            do { let value = try list.content.decode(ServiceAPI.Runners.self).runners.map(\.id); #expect(value == [5]) }
            do { let value = try await harness.send(.GET, "v1/runners/5?owner=funico-nv", session: session).status; #expect(value == .ok) }
            do { let value = try await harness.send(.DELETE, "v1/runners/5?owner=funico-nv", session: session).status; #expect(value == .noContent) }
            do { let value = try await harness.send(.GET, "v1/runners/5?owner=funico-nv", session: session).status; #expect(value == .notFound) }
            do { let value = try await harness.send(.DELETE, "v1/runners/5?owner=funico-nv", session: session).status; #expect(value == .notFound) }
            do { let value = try await harness.audit().map(\.action); #expect(value == [.runnerRemoved]) }
        }
    }

    @Test("a busy runner cannot be removed")
    func busyRunner() async throws {
        try await ServiceHarness.run { harness in
            harness.github.addRunner(GitHubSelfHostedRunner(id: 6, name: "homerun-b", busy: true), in: .organization("funico-nv"))
            let response = try await harness.send(.DELETE, "v1/runners/6?owner=funico-nv", session: try await harness.session("damian"))
            #expect(response.status == .conflict)
            #expect(harness.github.runners(in: .organization("funico-nv")).count == 1)
        }
    }

    @Test("only HOMERUN_ variables can be set")
    func variables() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            let body: [String: AnyCodableValue] = ["target": ["owner": "funico-nv"], "value": "1765400000"]
            do { let value = try await harness.send(.PUT, "v1/variables/HOMERUN_HEARTBEAT", session: session, json: body).status; #expect(value == .noContent) }
            do { let value = try await harness.send(.PUT, "v1/variables/DEPLOY_KEY", session: session, json: body).status; #expect(value == .forbidden) }
            #expect(harness.github.variables(in: .organization("funico-nv")) == ["HOMERUN_HEARTBEAT": "1765400000"])
        }
    }

    @Test("repository facts and runner groups come from GitHub")
    func facts() async throws {
        try await ServiceHarness.run { harness in
            let session = try await harness.session("damian")
            let repo = try await harness.send(.GET, "v1/repositories/funico-nv/app", session: session).content.decode(ServiceAPI.Repository.self)
            #expect(repo.visibility == "private")
            #expect(repo.fork_pull_request_workflows == false)
            let group = try await harness.send(.GET, "v1/orgs/funico-nv/runner-groups/3", session: session).content.decode(ServiceAPI.RunnerGroup.self)
            #expect(group.allows_public_repositories == false)
        }
    }

    @Test("queued jobs come from workflow_job webhooks once one arrived, and from GitHub before")
    func queuedJobs() async throws {
        try await ServiceHarness.run { harness in
            harness.github.addJob(GitHubWorkflowJob(id: 90, runID: 9, status: "queued", labels: ["self-hosted", "homerun"]), in: "funico-nv/app")
            let session = try await harness.session("damian")
            let before = try await harness.send(.GET, "v1/queued-jobs?owner=funico-nv&repository=app", session: session)
            do { let value = try before.content.decode(ServiceAPI.QueuedJobs.self).jobs.map(\.id); #expect(value == [90]) }

            try await deliver(harness, action: "queued", jobID: 91)
            try await deliver(harness, action: "queued", jobID: 92)
            try await deliver(harness, action: "in_progress", jobID: 91)
            let after = try await harness.send(.GET, "v1/queued-jobs?owner=funico-nv&repository=app", session: session)
            do { let value = try after.content.decode(ServiceAPI.QueuedJobs.self).jobs; #expect(value == [ServiceAPI.QueuedJob(id: 92, run_id: 9, labels: ["self-hosted", "homerun"])]) }
            let org = try await harness.send(.GET, "v1/queued-jobs?owner=funico-nv", session: session)
            do { let value = try org.content.decode(ServiceAPI.QueuedJobs.self).jobs.map(\.id); #expect(value == [92]) }
        }
    }

    @Test("a webhook with a wrong signature changes nothing")
    func forgedWebhook() async throws {
        try await ServiceHarness.run { harness in
            try await deliver(harness, action: "queued", jobID: 93, secret: "wrong", expect: .unauthorized)
            #expect(await harness.app.homerun.jobs.jobs(in: "funico-nv/app") == nil)
        }
    }

    @Test("minting is rate limited per session")
    func rateLimited() async throws {
        var limits = ServiceConfiguration.RateLimits()
        limits.mintsPerMinute = 2
        try await ServiceHarness.run(limits: limits) { harness in
            let session = try await harness.session("damian")
            var statuses: [HTTPStatus] = []
            for index in 0..<3 {
                statuses.append(try await harness.send(.POST, "v1/runners/jitconfig", session: session,
                                                       json: Mint(target: RunnerTarget(owner: "funico-nv"), name: "homerun-\(index)")).status)
            }
            #expect(statuses == [.created, .created, .tooManyRequests])
            let other = try await harness.send(.POST, "v1/runners/jitconfig", session: try await harness.session("damian"),
                                               json: Mint(target: RunnerTarget(owner: "funico-nv"), name: "homerun-9"))
            #expect(other.status == .created)
        }
    }

    private func deliver(_ harness: ServiceHarness, action: String, jobID: Int64, secret: String = ServiceHarness.webhookSecret,
                         expect status: HTTPStatus = .accepted) async throws {
        let payload = """
        {"action":"\(action)","workflow_job":{"id":\(jobID),"run_id":9,"status":"\(action)","labels":["self-hosted","homerun"]},
         "repository":{"full_name":"funico-nv/app","private":true},"installation":{"id":7}}
        """
        var headers = HTTPHeaders()
        headers.add(name: GitHubWebhookSigner.headerName, value: GitHubWebhookSigner.sign(body: payload, secret: secret))
        headers.add(name: "X-GitHub-Event", value: "workflow_job")
        headers.add(name: "X-GitHub-Delivery", value: UUID().uuidString)
        headers.contentType = .json
        let response = try await harness.send(.POST, "github/webhook", headers: headers, body: ByteBuffer(string: payload))
        #expect(response.status == status)
        // Handlers run after the answer; give them a moment.
        try await Task.sleep(for: .milliseconds(50))
    }
}

/// Just enough JSON for ad-hoc bodies.
enum AnyCodableValue: Encodable, Sendable, ExpressibleByStringLiteral, ExpressibleByDictionaryLiteral {
    case string(String)
    case object([String: AnyCodableValue])
    init(stringLiteral value: String) { self = .string(value) }
    init(dictionaryLiteral elements: (String, AnyCodableValue)...) { self = .object(Dictionary(uniqueKeysWithValues: elements)) }
    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
