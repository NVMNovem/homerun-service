import Foundation
import GitHubAccessVapor
import Vapor

/// The service's parts, shared by its routes.
public final class ServiceContext: Sendable {

    public let configuration: ServiceConfiguration
    public let registrations: AppRegistrationStore
    public let sessions: SessionStore
    public let audit: AuditLog
    public let jobs: JobBoard
    public let watches: MacWatchStore
    public let events: EventHub
    public let watchdog: Watchdog
    public let adminCheck: AdminCheck
    public let deviceAuthorizer: any DeviceAuthorizer
    public let setupStates: InMemoryGitHubSetupStateStore
    /// Unlocks `/setup` while no App exists.
    public let setupCode: String

    let deviceLimiter: RateLimiter
    let apiLimiter: RateLimiter
    let mintLimiter: RateLimiter

    public init(application: Application, configuration: ServiceConfiguration, deviceAuthorizer: (any DeviceAuthorizer)? = nil,
                rerouter: any JobRerouter = NoJobRerouter()) {
        self.configuration = configuration
        self.registrations = AppRegistrationStore(directory: configuration.dataDirectory)
        self.sessions = SessionStore(directory: configuration.dataDirectory, lifetime: configuration.sessionLifetime)
        let jobs = JobBoard(), watches = MacWatchStore(directory: configuration.dataDirectory)
        let audit = AuditLog(directory: configuration.dataDirectory)
        let events = EventHub(watches: watches)
        self.jobs = jobs
        self.watches = watches
        self.events = events
        self.audit = audit
        self.watchdog = Watchdog(hub: events, store: watches, board: jobs, application: application, audit: audit, rerouter: rerouter)
        self.adminCheck = AdminCheck(application: application, lifetime: configuration.adminCacheLifetime)
        self.deviceAuthorizer = deviceAuthorizer ?? GitHubDeviceAuthorizer(
            client: application.client, gitHubURL: configuration.gitHubURL, apiURL: configuration.gitHubAPIURL
        )
        self.setupStates = InMemoryGitHubSetupStateStore()
        self.setupCode = configuration.setupCode ?? ServiceSession.newBearer().dropFirst(4).prefix(12).uppercased()
        self.deviceLimiter = RateLimiter(perMinute: configuration.limits.deviceFlowPerMinute)
        self.apiLimiter = RateLimiter(perMinute: configuration.limits.apiPerMinute)
        self.mintLimiter = RateLimiter(perMinute: configuration.limits.mintsPerMinute)
    }

    /// The App, or `503` while the owner has not finished setup.
    func requireRegistration() async throws -> AppRegistration {
        guard let registration = try await registrations.current() else {
            throw Abort(.serviceUnavailable, reason: "This Homerun service has no GitHub App yet. Finish setup at /setup.")
        }
        return registration
    }

    /// Audits without failing the request: a full disk must not stop a Mac from deregistering a runner.
    func record(_ entry: AuditEntry, logger: Logger) async {
        do { try await audit.record(entry) } catch { logger.error("Could not write the audit log: \(error)") }
    }

    /// The installation for `target` if the signed-in user administers it; otherwise `403`, audited.
    func requireAdmin(of target: RunnerTarget, on request: Request) async throws -> GitHubInstallationClient {
        _ = try await requireRegistration()
        let session = try request.serviceSession
        switch try await adminCheck.decide(login: session.login, target: target) {
        case .admin(let installationID):
            return request.application.gitHubAccess.client(for: installationID)
        case .notAdmin:
            await record(AuditEntry(actor: session.login, machine: session.machine, action: .refused, target: target.description,
                                    reason: "not an admin"), logger: request.logger)
            throw Abort(.forbidden, reason: "\(session.login) is not an admin of \(target).")
        case .notInstalled:
            throw Abort(.notFound, reason: "The App is not installed on \(target.owner), or cannot see \(target).")
        }
    }
}

extension Application {

    private struct ContextKey: StorageKey { typealias Value = ServiceContext }

    /// The running service.
    public var homerun: ServiceContext {
        guard let context = storage[ContextKey.self] else { fatalError("configureHomerunService(_:) was not called.") }
        return context
    }

    func setHomerun(_ context: ServiceContext) { storage[ContextKey.self] = context }
}
