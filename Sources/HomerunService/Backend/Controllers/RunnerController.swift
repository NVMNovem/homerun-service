import GitHubAccessVapor
import Vapor

/// The `/v1` API the Mac's `HomerunServiceClient` calls (`Docs/ServiceAPI.md`). Every route checks
/// that the signed-in user administers the target; minting also checks labels, visibility and the
/// runner group, and returns the one-job configuration, never a token.
struct RunnerController: RouteCollection {

    let context: ServiceContext

    /// Variables a Mac may set: its own, nothing else of the owner's.
    static let variablePrefix = "HOMERUN_"

    func boot(routes: any RoutesBuilder) throws {
        let v1 = routes.grouped("v1")
            .grouped(SessionAuthenticator(sessions: context.sessions, limiter: context.apiLimiter))
            .grouped(GitHubErrorMiddleware())
        v1.post("runners", "jitconfig", use: mint)
        v1.get("runners", use: runners)
        v1.get("runners", ":id", use: runner)
        v1.delete("runners", ":id", use: remove)
        v1.put("variables", ":name", use: setVariable)
        v1.get("repositories", ":owner", ":repo", use: repository)
        v1.get("orgs", ":org", "runner-groups", ":id", use: runnerGroup)
        v1.get("queued-jobs", use: queuedJobs)
    }

    // MARK: Runners

    func mint(request: Request) async throws -> Response {
        let session = try request.serviceSession
        if let wait = await context.mintLimiter.take(session.hash) { throw RateLimitMiddleware.tooMany(wait) }
        let body = try request.content.decode(ServiceAPI.MintRequest.self)
        let target = try body.target.validated()
        let github = try await context.requireAdmin(of: target, on: request)

        let refuse = { (reason: String) async throws -> Never in
            await context.record(AuditEntry(actor: session.login, machine: session.machine, action: .refused, target: target.description,
                                            runnerName: body.name, labels: body.labels, reason: reason), logger: request.logger)
            throw Abort(.forbidden, reason: reason)
        }

        guard Self.isRunnerName(body.name) else { throw Abort(.badRequest, reason: "A runner name is 1–64 letters, digits, '-', '_' or '.'.") }
        let labels = Set(body.labels.map { $0.lowercased() })
        // Every Homerun runner carries these; a request without them is not from Homerun.
        guard body.labels.count <= 20, body.labels.allSatisfy(Self.isLabel), labels.contains("self-hosted"),
              !labels.isDisjoint(with: WatchdogPolicy.productLabels) else {
            try await refuse("Runners need the labels self-hosted and homerun (or homerun-macos or homerun-x64), at most 20 labels in all.")
        }

        let groupID = body.runner_group_id ?? 1
        if let fullName = target.fullName {
            let details = try await github.repository(fullName)
            if details.visibility == "public", body.allow_public_repository != true {
                try await refuse("\(fullName) is public; anyone could run code on this Mac through a pull request.")
            }
        } else {
            let group = try await github.runnerGroup(id: groupID, organization: target.owner)
            if group.allowsPublicRepositories {
                try await refuse("Runner group \(group.name) allows public repositories. Restrict it to private repositories first.")
            }
        }

        let config = try await github.generateJITConfig(in: target.scope, name: body.name, labels: body.labels, runnerGroupID: groupID)
        await context.record(AuditEntry(actor: session.login, machine: session.machine, action: .runnerMinted, target: target.description,
                                        runnerID: config.runner.id, runnerName: body.name, labels: body.labels), logger: request.logger)
        let response = try await ServiceAPI.MintResponse(runner_id: config.runner.id, encoded_jit_config: config.encodedJITConfig)
            .encodeResponse(status: .created, for: request)
        response.headers.cacheControl = .init(noStore: true)
        return response
    }

    func runners(request: Request) async throws -> ServiceAPI.Runners {
        let target = try RunnerTarget.fromQuery(request)
        let github = try await context.requireAdmin(of: target, on: request)
        return ServiceAPI.Runners(runners: try await github.runners(in: target.scope).map(Self.wire))
    }

    func runner(request: Request) async throws -> ServiceAPI.Runner {
        let target = try RunnerTarget.fromQuery(request)
        let id = try Self.runnerID(request)
        let github = try await context.requireAdmin(of: target, on: request)
        guard let runner = try await github.runner(id: id, in: target.scope) else { throw Abort(.notFound, reason: "Runner \(id) is gone.") }
        return Self.wire(runner)
    }

    func remove(request: Request) async throws -> HTTPStatus {
        let session = try request.serviceSession
        let target = try RunnerTarget.fromQuery(request)
        let id = try Self.runnerID(request)
        let github = try await context.requireAdmin(of: target, on: request)
        guard try await github.deleteRunner(id: id, in: target.scope) else { return .notFound }
        await context.record(AuditEntry(actor: session.login, machine: session.machine, action: .runnerRemoved, target: target.description,
                                        runnerID: id), logger: request.logger)
        return .noContent
    }

    // MARK: Variables

    func setVariable(request: Request) async throws -> HTTPStatus {
        let session = try request.serviceSession
        let name = request.parameters.get("name") ?? ""
        guard name.hasPrefix(Self.variablePrefix), name.count <= 100,
              name.unicodeScalars.allSatisfy({ ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || $0 == "_" }) else {
            throw Abort(.forbidden, reason: "A Mac may only set variables that start with \(Self.variablePrefix).")
        }
        let body = try request.content.decode(ServiceAPI.VariableRequest.self)
        guard body.value.utf8.count <= 1_024 else { throw Abort(.badRequest, reason: "The value is too long.") }
        let target = try body.target.validated()
        let github = try await context.requireAdmin(of: target, on: request)
        try await github.setVariable(name, value: body.value, in: target.scope)
        await context.record(AuditEntry(actor: session.login, machine: session.machine, action: .variableSet, target: target.description,
                                        variable: name), logger: request.logger)
        return .noContent
    }

    // MARK: Facts

    func repository(request: Request) async throws -> ServiceAPI.Repository {
        let target = try RunnerTarget(owner: request.parameters.get("owner") ?? "", repository: request.parameters.get("repo")).validated()
        let github = try await context.requireAdmin(of: target, on: request)
        let fullName = target.fullName!
        let details = try await github.repository(fullName)
        let fork = details.visibility == "public" ? nil : try await github.runsForkPullRequestWorkflows(in: fullName)
        return ServiceAPI.Repository(full_name: details.fullName, visibility: details.visibility, fork_pull_request_workflows: fork)
    }

    func runnerGroup(request: Request) async throws -> ServiceAPI.RunnerGroup {
        let target = try RunnerTarget(owner: request.parameters.get("org") ?? "").validated()
        guard let id = request.parameters.get("id", as: Int64.self) else { throw Abort(.badRequest, reason: "A runner group id is a number.") }
        let github = try await context.requireAdmin(of: target, on: request)
        let group = try await github.runnerGroup(id: id, organization: target.owner)
        return ServiceAPI.RunnerGroup(id: group.id, name: group.name, allows_public_repositories: group.allowsPublicRepositories)
    }

    // MARK: Jobs

    func queuedJobs(request: Request) async throws -> ServiceAPI.QueuedJobs {
        let target = try RunnerTarget.fromQuery(request)
        let github = try await context.requireAdmin(of: target, on: request)
        let jobs: [GitHubWorkflowJob]
        if let fullName = target.fullName {
            // Webhooks keep the board current; until one arrives for this repository, GitHub is asked.
            if let known = await context.jobs.jobs(in: fullName) { jobs = known } else { jobs = try await github.queuedJobs(in: fullName) }
        } else {
            jobs = await context.jobs.jobs(ofOwner: target.owner)
        }
        return ServiceAPI.QueuedJobs(jobs: jobs.map { ServiceAPI.QueuedJob(id: $0.id, run_id: $0.runID, labels: $0.labels) })
    }

    // MARK: Helpers

    static func wire(_ runner: GitHubSelfHostedRunner) -> ServiceAPI.Runner {
        ServiceAPI.Runner(id: runner.id, name: runner.name, status: runner.status, busy: runner.busy, labels: runner.labels.map(\.name))
    }

    static func runnerID(_ request: Request) throws -> Int64 {
        guard let id = request.parameters.get("id", as: Int64.self), id > 0 else { throw Abort(.badRequest, reason: "A runner id is a number.") }
        return id
    }

    static func isRunnerName(_ value: String) -> Bool {
        (1...64).contains(value.count) && value.unicodeScalars.allSatisfy { ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || "-_.".unicodeScalars.contains($0) }
    }

    static func isLabel(_ value: String) -> Bool {
        (1...100).contains(value.count) && value.unicodeScalars.allSatisfy { ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || "-_.".unicodeScalars.contains($0) }
    }
}
