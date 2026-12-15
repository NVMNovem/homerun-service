import Crypto
import Foundation
import GitHubAccessModels
import GitHubAccessVapor
import SwiftWebUIStatic
import Vapor

/// The owner's setup pages: create the GitHub App from the manifest, then install it.
///
/// Before an App exists, `/setup` needs the setup code from the service's log (or
/// `HOMERUN_SETUP_CODE`), so whoever finds the address first cannot make the service theirs.
struct SetupController: RouteCollection {

    let context: ServiceContext

    func boot(routes: any RoutesBuilder) throws {
        let limited = routes.grouped(RateLimitMiddleware(limiter: context.deviceLimiter))
        routes.get(use: home)
        routes.get("privacy", use: privacy)
        routes.get("install", use: install)
        routes.get("v1", "status", use: status)
        limited.get("setup", use: setup)
        limited.post("setup", "manifest", use: manifest)
        routes.get("setup", "installed", use: installed)
    }

    // MARK: Pages

    func home(request: Request) async throws -> Response {
        let registration = try await context.registrations.current()
        let gitHub = context.configuration.gitHubURL
        return .page(HomePage(
            serviceURL: serviceURL, signInCommand: signInCommand,
            app: registration.map { ($0.slug, $0.installURL(gitHubURL: gitHub).absoluteString) },
            publicApp: context.configuration.publicApp
        ), title: registration == nil ? "Set up this service" : "Homerun")
    }

    func privacy(request: Request) async throws -> Response {
        .page(PrivacyPage(), title: "Privacy")
    }

    /// Novem's shared instance is the Mac's default; any other needs its address.
    var signInCommand: String {
        serviceURL == "https://homerun.novem.international" ? "homerun sign-in" : "homerun sign-in --service \(serviceURL)"
    }

    /// `curl -fsSL <service>/install | bash`: the Mac installer from the Homerun repository, which
    /// downloads the latest preview. A redirect, so the script is never stale here.
    static let installerURL = "https://raw.githubusercontent.com/NVMNovem/homerun/main/Scripts/install.sh"

    func install(request: Request) async throws -> Response {
        request.redirect(to: Self.installerURL, redirectType: .normal)
    }

    func status(request: Request) async throws -> ServiceAPI.Status {
        let registration = try await context.registrations.current()
        return ServiceAPI.Status(version: HomerunService.version, configured: registration != nil, app_slug: registration?.slug)
    }

    func setup(request: Request) async throws -> Response {
        let code = request.query[String.self, at: "code"]
        if let registration = try await context.registrations.current() {
            // Once the App exists, setup is over: only the operator, with the code, sees what is
            // left to do; everyone else goes to the front page.
            guard (try? checkCode(code)) != nil else { return request.redirect(to: "/") }
            return nextSteps(registration)
        }
        try checkCode(code)
        // `?organization=` fills the owner in, so a link can carry it.
        let organization = request.query[String.self, at: "organization"].flatMap { RunnerTarget.isLogin($0) ? $0 : nil } ?? ""
        return .page(SetupPage(code: code ?? "", organization: organization, publicApp: context.configuration.publicApp),
                     title: "Create your GitHub App", scripts: [.inline(SetupPage.script)])
    }

    func manifest(request: Request) async throws -> Response {
        struct Form: Content { var code: String?; var name: String?; var organization: String? }
        guard try await context.registrations.current() == nil else { throw Abort(.conflict, reason: "This service already has a GitHub App.") }
        let form = try request.content.decode(Form.self)
        try checkCode(form.code)

        let organization = form.organization?.trimmingCharacters(in: .whitespaces).nilIfEmpty
        if let organization, !RunnerTarget.isLogin(organization) { throw Abort(.badRequest, reason: "That is not an organisation login.") }
        // Plain "Homerun" belongs to the `homerun` account, so an empty name gets one that is free.
        let name = form.name?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? AppName.fallback(organization: organization)
        guard (1...AppName.maximumLength).contains(name.count) else {
            throw Abort(.badRequest, reason: "A GitHub App name is 1 to \(AppName.maximumLength) characters.")
        }

        let configuration = context.configuration
        var manifest = GitHubAppManifest.homerunRunner(
            name: name, url: URL(string: "https://github.com/NVMNovem/homerun")!,
            webhookURL: configuration.url("/github/webhook"), redirectURL: configuration.url("/setup/created"),
            setupURL: configuration.url("/setup/installed")
        )
        // A shared instance serves every account that installs its App.
        manifest.isPublic = configuration.publicApp
        let flow = request.application.gitHubAccess.manifest(states: context.setupStates)
        let registration = try await flow.begin(manifest, owner: organization.map { .organization($0) } ?? .user, for: "setup")
        let action = Self.retarget(registration.url, gitHubURL: configuration.gitHubURL)
        return .page(ManifestRedirectPage(action: action.absoluteString, fieldName: registration.formFieldName,
                                          manifestJSON: registration.manifestJSON),
                     title: "Continue on GitHub", scripts: [.inline(ManifestRedirectPage.script)])
    }

    func created(_ conversion: GitHubAppManifestConversion, request: Request) async throws -> Response {
        let registration = AppRegistration(conversion)
        guard try await context.registrations.saveIfAbsent(registration) else {
            throw Abort(.conflict, reason: "This service already has a GitHub App.")
        }
        await request.application.gitHubAccess.useCredentials(
            GitHubAppCredentials(appID: String(registration.appID), privateKeyPEM: registration.privateKeyPEM)
        )
        await context.record(AuditEntry(actor: "setup", action: .setupAppCreated, target: registration.ownerLogin, reason: "app \(registration.slug)"),
                             logger: request.logger)
        request.logger.notice("GitHub App \(registration.slug) (\(registration.appID)) created and saved.")
        return nextSteps(registration)
    }

    func installed(request: Request) async throws -> Response {
        .page(InstalledPage(signInCommand: signInCommand), title: "Installed")
    }

    private var serviceURL: String {
        var url = context.configuration.publicURL.absoluteString
        while url.hasSuffix("/") { url.removeLast() }
        return url
    }

    private func nextSteps(_ registration: AppRegistration) -> Response {
        let gitHub = context.configuration.gitHubURL
        // An organisation's Apps live under its settings, a personal account's under the user's.
        let settings = registration.ownerLogin.map { gitHub.appendingPathComponent("organizations/\($0)/settings/apps/\(registration.slug)") }
            ?? gitHub.appendingPathComponent("settings/apps/\(registration.slug)")
        return .page(NextStepsPage(slug: registration.slug, settingsURL: settings.absoluteString,
                                   installURL: registration.installURL(gitHubURL: gitHub).absoluteString,
                                   publicApp: context.configuration.publicApp),
                     title: "Two more steps")
    }

    // MARK: Helpers

    private func checkCode(_ code: String?) throws {
        let expected = Data(context.setupCode.utf8)
        let given = Data((code ?? "").utf8)
        // Compare digests so the time taken says nothing about how much of the code was right.
        guard SHA256.hash(data: expected) == SHA256.hash(data: given) else {
            throw Abort(.forbidden, reason: "Open /setup with the setup code from the service's log.")
        }
    }

    /// The registration URL on a GitHub Enterprise Server instead of github.com.
    static func retarget(_ url: URL, gitHubURL: URL) -> URL {
        guard gitHubURL.host != "github.com", var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        components.scheme = gitHubURL.scheme
        components.host = gitHubURL.host
        components.port = gitHubURL.port
        return components.url ?? url
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
