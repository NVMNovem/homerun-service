import Crypto
import Foundation
import GitHubAccessModels
import GitHubAccessVapor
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
        routes.get("v1", "status", use: status)
        limited.get("setup", use: setup)
        limited.post("setup", "manifest", use: manifest)
        routes.get("setup", "installed", use: installed)
    }

    // MARK: Pages

    func home(request: Request) async throws -> Response {
        let registration = try await context.registrations.current()
        let body = registration == nil
            ? "<p>This service has no GitHub App yet. Open <code>/setup?code=…</code> with the setup code from the service's log.</p>"
            : """
              <p>Serving as GitHub App <b>\(Self.escape(registration!.slug))</b>.</p>
              <p><a href="\(Self.escape(registration!.installURL(gitHubURL: context.configuration.gitHubURL).absoluteString))">Install the App</a> \
              on the organisation or repositories your Macs serve, then on each Mac: <code>\(Self.escape(signInCommand))</code></p>
              """
        return Self.page("Homerun service", body)
    }

    /// Novem's shared instance is the Mac's default; any other needs its address.
    var signInCommand: String {
        let url = context.configuration.publicURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return url == "https://homerun.novem.international" ? "homerun sign-in" : "homerun sign-in --service \(url)"
    }

    func status(request: Request) async throws -> ServiceAPI.Status {
        let registration = try await context.registrations.current()
        return ServiceAPI.Status(version: HomerunService.version, configured: registration != nil, app_slug: registration?.slug)
    }

    func setup(request: Request) async throws -> Response {
        if let registration = try await context.registrations.current() { return nextSteps(registration) }
        try checkCode(request.query[String.self, at: "code"])
        let code = Self.escape(request.query[String.self, at: "code"] ?? "")
        return Self.page("Create the GitHub App", """
        <p>Homerun creates a private GitHub App for you. GitHub shows its permissions before you confirm.</p>
        <form method="post" action="/setup/manifest">
          <input type="hidden" name="code" value="\(code)">
          <p><label>App name<br><input name="name" value="Homerun" maxlength="34" required></label></p>
          <p><label>Organisation that owns the App (leave empty for your personal account)<br><input name="organization" maxlength="39"></label></p>
          <p><button type="submit">Continue on GitHub</button></p>
        </form>
        """)
    }

    func manifest(request: Request) async throws -> Response {
        struct Form: Content { var code: String?; var name: String?; var organization: String? }
        guard try await context.registrations.current() == nil else { throw Abort(.conflict, reason: "This service already has a GitHub App.") }
        let form = try request.content.decode(Form.self)
        try checkCode(form.code)

        let name = (form.name ?? "Homerun").trimmingCharacters(in: .whitespaces)
        guard (1...34).contains(name.count) else { throw Abort(.badRequest, reason: "A GitHub App name is 1 to 34 characters.") }
        let organization = form.organization?.trimmingCharacters(in: .whitespaces).nilIfEmpty
        if let organization, !RunnerTarget.isLogin(organization) { throw Abort(.badRequest, reason: "That is not an organisation login.") }

        let configuration = context.configuration
        let manifest = GitHubAppManifest.homerunRunner(
            name: name, url: URL(string: "https://github.com/NVMNovem/homerun")!,
            webhookURL: configuration.url("/github/webhook"), redirectURL: configuration.url("/setup/created"),
            setupURL: configuration.url("/setup/installed")
        )
        let flow = request.application.gitHubAccess.manifest(states: context.setupStates)
        let registration = try await flow.begin(manifest, owner: organization.map { .organization($0) } ?? .user, for: "setup")
        let action = Self.retarget(registration.url, gitHubURL: configuration.gitHubURL)
        return Self.page("Continue on GitHub", """
        <form id="manifest" method="post" action="\(Self.escape(action.absoluteString))">
          <input type="hidden" name="\(registration.formFieldName)" value="\(Self.escape(registration.manifestJSON))">
          <p><button type="submit">Create the App on GitHub</button></p>
        </form>
        <script>document.getElementById('manifest').submit()</script>
        """)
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
        Self.page("Installed", """
        <p>The App is installed. On each Mac, run:</p>
        <pre>\(Self.escape(signInCommand))</pre>
        """)
    }

    private func nextSteps(_ registration: AppRegistration) -> Response {
        let gitHub = context.configuration.gitHubURL
        let settings = registration.ownerLogin.map { gitHub.appendingPathComponent("organizations/\($0)/settings/apps/\(registration.slug)") }
        let userSettings = gitHub.appendingPathComponent("settings/apps/\(registration.slug)")
        return Self.page("Two more steps", """
        <p>GitHub App <b>\(Self.escape(registration.slug))</b> exists.</p>
        <ol>
          <li>Open the App's settings (<a href="\(Self.escape(userSettings.absoluteString))">personal</a>\(settings.map { " or <a href=\"\(Self.escape($0.absoluteString))\">organisation</a>" } ?? "")), tick <b>Enable Device Flow</b> and save. GitHub does not let a manifest set it.</li>
          <li><a href="\(Self.escape(registration.installURL(gitHubURL: gitHub).absoluteString))">Install the App</a> on the organisation or the repositories your Macs serve.</li>
        </ol>
        """)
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

    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&#39;")
    }

    static func page(_ title: String, _ body: String) -> Response {
        let html = """
        <!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(escape(title))</title>
        <style>body{font:16px/1.5 -apple-system,system-ui,sans-serif;max-width:40rem;margin:3rem auto;padding:0 1rem}code,pre{background:#f2f2f2;padding:.1rem .3rem;border-radius:4px}input{font:inherit;padding:.3rem;width:100%}</style>
        </head><body><h1>\(escape(title))</h1>\(body)</body></html>
        """
        var headers = HTTPHeaders()
        headers.contentType = .html
        headers.cacheControl = .init(noStore: true)
        headers.add(name: "X-Frame-Options", value: "DENY")
        headers.add(name: "Referrer-Policy", value: "no-referrer")
        return Response(status: .ok, headers: headers, body: .init(string: html))
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
