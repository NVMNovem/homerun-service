import Foundation
import GitHubAccessVapor
import Vapor

/// The Homerun service: a self-hosted Vapor app that holds an owner's GitHub App and hands their
/// Macs one-job runner configurations.
public enum HomerunService {

    public static let version = "0.1.0"

    /// Configures `app` as the service. Call once, before the server starts.
    ///
    /// - Parameters:
    ///   - deviceAuthorizer: Replaces GitHub's device flow, for tests.
    ///   - rerouter: Replaces how the watchdog moves waiting jobs, for tests.
    ///   - runsWatchdog: False in tests, which call ``Watchdog/tick(now:)`` themselves.
    public static func configure(
        _ app: Application, configuration: ServiceConfiguration, deviceAuthorizer: (any DeviceAuthorizer)? = nil,
        rerouter: (any JobRerouter)? = nil, runsWatchdog: Bool = true
    ) async throws {
        try FileManager.default.createDirectory(at: configuration.dataDirectory, withIntermediateDirectories: true)

        app.gitHubAccess.configuration.apiBaseURL = configuration.gitHubAPIURL
        app.gitHubAccess.configuration.userAgent = "homerun-service/\(version)"

        let context = ServiceContext(application: app, configuration: configuration, deviceAuthorizer: deviceAuthorizer,
                                     rerouter: rerouter ?? GitHubJobRerouter(application: app))
        app.setHomerun(context)
        // Nobody knows how long a Mac was silent while the service was down: limits start again.
        try await context.watches.restart()
        if runsWatchdog { app.lifecycle.use(Watchdog.Lifecycle(watchdog: context.watchdog)) }

        // An App from the environment wins over one the manifest flow saved.
        if let registration = try registrationFromEnvironment() {
            await context.registrations.useWithoutSaving(registration)
        }
        if let registration = try await context.registrations.current() {
            await app.gitHubAccess.useCredentials(
                GitHubAppCredentials(appID: String(registration.appID), privateKeyPEM: registration.privateKeyPEM)
            )
            // The owner may have renamed the App on GitHub since it was created.
            do {
                let slug = try await app.gitHubAccess.appSlug()
                if try await context.registrations.updateSlug(slug) {
                    app.logger.notice("The GitHub App was renamed on GitHub: now \(slug).")
                }
            } catch {
                app.logger.warning("Could not read the App's current name from GitHub: \(error)")
            }
            let slug = try await context.registrations.current()?.slug ?? registration.slug
            app.logger.notice("Serving as GitHub App \(slug) (\(registration.appID)).")
        } else {
            app.logger.notice("No GitHub App yet. Open \(configuration.url("/setup"))?code=\(context.setupCode) to create one.")
        }

        let registrations = context.registrations
        try app.configureWebhooks(secret: .provider {
            try await registrations.current()?.webhookSecret
        }, path: ["github", "webhook"])
        let jobs = context.jobs
        let events = context.events
        let logger = app.logger
        app.gitHubEvents.on(.workflowJob) { event, _ in
            await jobs.apply(event)
            do { try await events.route(event) } catch { logger.error("Could not forward a job event: \(error)") }
        }

        app.middleware.use(SecurityHeadersMiddleware())
        let setup = SetupController(context: context)
        try app.register(collection: setup)
        // The manifest's redirect URL: the single-use state is what authenticates it.
        app.gitHubAccess.mountManifestCallback(at: ["setup", "created"], states: context.setupStates) { conversion, _, request in
            try await setup.created(conversion, request: request)
        }
        try app.register(collection: DeviceController(context: context))
        try app.register(collection: RunnerController(context: context))
        try app.register(collection: ScopeController(context: context))
        try app.register(collection: EventController(context: context))
    }

    /// `GITHUB_APP_ID` with `GITHUB_PRIVATE_KEY_PATH` or `GITHUB_PRIVATE_KEY`, `GITHUB_CLIENT_ID`,
    /// and optionally `GITHUB_CLIENT_SECRET`, `GITHUB_WEBHOOK_SECRET` and `GITHUB_APP_SLUG`.
    static func registrationFromEnvironment() throws -> AppRegistration? {
        guard let rawID = Environment.get("GITHUB_APP_ID") else { return nil }
        guard let appID = Int64(rawID) else { throw Abort(.internalServerError, reason: "GITHUB_APP_ID is not a number.") }
        let pem: String
        if let path = Environment.get("GITHUB_PRIVATE_KEY_PATH") {
            pem = try String(contentsOfFile: path, encoding: .utf8)
        } else if let inline = Environment.get("GITHUB_PRIVATE_KEY") {
            pem = inline
        } else {
            throw Abort(.internalServerError, reason: "Set GITHUB_PRIVATE_KEY_PATH or GITHUB_PRIVATE_KEY with GITHUB_APP_ID.")
        }
        guard let clientID = Environment.get("GITHUB_CLIENT_ID") else {
            throw Abort(.internalServerError, reason: "Set GITHUB_CLIENT_ID: Macs sign in with the App's device flow.")
        }
        return AppRegistration(
            appID: appID, slug: Environment.get("GITHUB_APP_SLUG") ?? "homerun", clientID: clientID,
            clientSecret: Environment.get("GITHUB_CLIENT_SECRET"), webhookSecret: Environment.get("GITHUB_WEBHOOK_SECRET"),
            privateKeyPEM: pem
        )
    }
}

/// Headers every answer carries: nothing is framed, cached by a proxy, or leaks a referrer.
struct SecurityHeadersMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let response = try await next.respond(to: request)
        response.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        response.headers.replaceOrAdd(name: "Referrer-Policy", value: "no-referrer")
        if response.headers.cacheControl == nil { response.headers.cacheControl = .init(noStore: true) }
        return response
    }
}
