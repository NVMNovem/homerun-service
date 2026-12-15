import Foundation
import GitHubAccessModels
import Testing
import VaporTesting

@testable import HomerunService

@Suite("Setup pages", .serialized)
struct SetupControllerTests {

    @Test("setup needs the setup code before an App exists")
    func needsCode() async throws {
        try await ServiceHarness.run(registered: false) { harness in
            do { let value = try await harness.send(.GET, "setup").status; #expect(value == .forbidden) }
            do { let value = try await harness.send(.GET, "setup?code=WRONG").status; #expect(value == .forbidden) }
            let page = try await harness.send(.GET, "setup?code=SETUPCODE")
            #expect(page.status == .ok)
            #expect(page.body.string.contains("action=\"/setup/manifest\""))
        }
    }

    @Test("the manifest goes to GitHub with the runner permissions, and the redirect stores the App once")
    func createsApp() async throws {
        try await ServiceHarness.run(registered: false) { harness in
            let form = try await harness.send(.POST, "setup/manifest", headers: ["Content-Type": "application/x-www-form-urlencoded"],
                                              body: ByteBuffer(string: "code=SETUPCODE&name=Homerun%20Funico&organization=funico-nv"))
            #expect(form.status == .ok)
            let html = form.body.string
            #expect(html.contains("/organizations/funico-nv/settings/apps/new?state="))
            #expect(html.contains("organization_self_hosted_runners"))
            #expect(html.contains("https://homerun.example.com/github/webhook"))
            let state = try #require(html.components(separatedBy: "state=").dropFirst().first?.prefix { $0 != "\"" && $0 != "&" })

            harness.github.addManifestConversion(code: "abc123", GitHubAppManifestConversion(
                id: 424242, slug: "homerun-funico", owner: GitHubAccount(login: "funico-nv"), clientID: "Iv1.new",
                clientSecret: "secret-client", webhookSecret: "secret-hook", pem: TestAppKey.pem
            ))
            let created = try await harness.send(.GET, "setup/created?code=abc123&state=\(state)")
            #expect(created.status == .ok)
            #expect(created.body.string.contains("Enable Device Flow"))
            #expect(!created.body.string.contains("secret-"))

            let registration = try #require(try await harness.app.homerun.registrations.current())
            #expect(registration.slug == "homerun-funico")
            let path = harness.directory.appendingPathComponent("app.json").path
            let permissions = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
            #expect(permissions == 0o600)
            do { let value = try await harness.audit().map(\.action); #expect(value == [.setupAppCreated]) }
            do { let audit = try await harness.audit(); #expect(!"\(audit)".contains("secret-")) }

            // The state was single use, and an App exists now.
            do { let value = try await harness.send(.GET, "setup/created?code=abc123&state=\(state)").status; #expect(value == .badRequest) }
            #expect(try await harness.send(.POST, "setup/manifest", headers: ["Content-Type": "application/x-www-form-urlencoded"],
                                           body: ByteBuffer(string: "code=SETUPCODE")).status == .conflict)
        }
    }

    @Test("a self-hosted App is private; a shared instance's App is public", arguments: [false, true])
    func appVisibility(publicApp: Bool) async throws {
        try await ServiceHarness.run(registered: false, publicApp: publicApp) { harness in
            let form = try await harness.send(.POST, "setup/manifest", headers: ["Content-Type": "application/x-www-form-urlencoded"],
                                              body: ByteBuffer(string: "code=SETUPCODE&name=Homerun"))
            let html = form.body.string.replacingOccurrences(of: "&quot;", with: "\"")
            #expect(html.contains("\"public\":\(publicApp)"))
        }
    }

    @Test("the setup page explains the private App and names it after the organisation")
    func setupPage() async throws {
        try await ServiceHarness.run(registered: false) { harness in
            let html = try await harness.send(.GET, "setup?code=SETUPCODE&organization=funico-nv").body.string
            #expect(html.contains("Why your own GitHub App?"))
            #expect(html.contains("value=\"Homerun for funico-nv\""))
            #expect(html.contains("value=\"SETUPCODE\""))
            // A login that is not one is ignored rather than echoed.
            let odd = try await harness.send(.GET, "setup?code=SETUPCODE&organization=%3Cscript%3E").body.string
            #expect(!odd.contains("<script>alert") && !odd.contains("Homerun for <"))
        }
    }

    @Test("an empty name becomes one GitHub has not given away")
    func emptyName() async throws {
        try await ServiceHarness.run(registered: false) { harness in
            let form = try await harness.send(.POST, "setup/manifest", headers: ["Content-Type": "application/x-www-form-urlencoded"],
                                              body: ByteBuffer(string: "code=SETUPCODE&name=&organization=funico-nv"))
            let html = form.body.string.replacingOccurrences(of: "&quot;", with: "\"")
            #expect(html.contains("\"name\":\"Homerun for funico-nv\""))
        }
    }

    @Test("the suggested App name fits GitHub's limit")
    func suggestedName() {
        #expect(AppName.suggested(organization: "NVMNovem") == "Homerun for NVMNovem")
        #expect(AppName.suggested(organization: " ") == nil)
        let long = String(repeating: "a", count: 39)
        #expect(AppName.suggested(organization: long)?.count == AppName.maximumLength)
        #expect(AppName.fallback(organization: nil).hasPrefix("Homerun runners "))
    }

    @Test("the front page and the privacy page render")
    func pages() async throws {
        try await ServiceHarness.run { harness in
            let home = try await harness.send(.GET, "")
            #expect(home.status == .ok && home.headers.contentType == .html)
            #expect(home.body.string.contains("homerun sign-in --service https://homerun.example.com"))
            #expect(home.body.string.contains("/apps/homerun-funico/installations/new"))
            let privacy = try await harness.send(.GET, "privacy")
            #expect(privacy.status == .ok && privacy.body.string.contains("does not store GitHub tokens"))
        }
    }

    @Test("a shared instance's front page offers its App, never an App of your own")
    func sharedHome() async throws {
        try await ServiceHarness.run(publicApp: true) { harness in
            let html = try await harness.send(.GET, "").body.string
            #expect(html.contains("/apps/homerun-funico/installations/new"))
            #expect(html.contains("What the App can do"))
            #expect(html.contains("Run your own") && html.contains("homerun-service#run-it"))
            #expect(!html.contains("Why your own GitHub App"))
            #expect(!html.contains("Create your GitHub App"))
        }
    }

    @Test("once the App exists, setup is closed to anyone without the code")
    func setupLocked() async throws {
        try await ServiceHarness.run { harness in
            let visitor = try await harness.send(.GET, "setup")
            #expect(visitor.status == .seeOther && visitor.headers.first(name: .location) == "/")
            do { let value = try await harness.send(.GET, "setup?code=WRONG").status; #expect(value == .seeOther) }
            let operator_ = try await harness.send(.GET, "setup?code=SETUPCODE")
            #expect(operator_.status == .ok && operator_.body.string.contains("Enable Device Flow"))
        }
    }

    @Test("status says whether the service is set up")
    func status() async throws {
        try await ServiceHarness.run { harness in
            let status = try await harness.send(.GET, "v1/status").content.decode(ServiceAPI.Status.self)
            #expect(status.configured && status.app_slug == "homerun-funico")
        }
    }

    @Test("an App renamed on GitHub is followed at start-up, so install links stay right")
    func renamedApp() async throws {
        try await ServiceHarness.run(slugOnGitHub: "homerun-runners") { harness in
            let status = try await harness.send(.GET, "v1/status").content.decode(ServiceAPI.Status.self)
            #expect(status.app_slug == "homerun-runners")
            let saved = try await AppRegistrationStore(directory: harness.directory).current()
            #expect(saved?.slug == "homerun-runners")
            let home = try await harness.send(.GET, "/")
            #expect(home.body.string.contains("apps/homerun-runners/installations/new"))
            #expect(home.body.string.contains("homerun sign-in --service https://homerun.example.com"))
        }
    }

    @Test("/install redirects to the Mac installer in the Homerun repository")
    func install() async throws {
        try await ServiceHarness.run { harness in
            let response = try await harness.send(.GET, "install")
            #expect(response.status == .seeOther)
            #expect(response.headers.first(name: .location) == "https://raw.githubusercontent.com/NVMNovem/homerun/main/Scripts/install.sh")
            let home = try await harness.send(.GET, "/")
            #expect(home.body.string.contains("curl -fsSL https://homerun.example.com/install | bash"))
        }
    }
}
