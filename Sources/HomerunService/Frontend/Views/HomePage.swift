import SwiftWebUIStatic

/// The service's front page: how to set it up, or how to start using it.
struct HomePage: View {

    let serviceURL: String
    /// `homerun sign-in`, with `--service` unless this is Novem's shared instance.
    let signInCommand: String
    /// The App's slug and install link, once the service has an App.
    let app: (slug: String, installURL: String)?
    let publicApp: Bool

    var body: some View {
        PageLayout(app == nil ? "Set up this service" : "Homerun") {
            if let app {
                Text(verbatim: "Self-hosted GitHub Actions runners on your Apple silicon Macs, one fresh virtual machine per job. This service runs as the GitHub App \(app.slug).", semanticRole: .p)
                Element("ol") {
                    Element("li") {
                        Link("Install the App", destination: app.installURL)
                        Text(verbatim: publicApp
                            ? " on your organisation or on the repositories your Macs should serve."
                            : " on the repositories your Macs should serve.")
                    }
                    Element("li") {
                        Text("On each Mac, run ")
                        Element("code") { Text(verbatim: signInCommand) }
                        Text(".")
                    }
                }
            } else {
                Text("This service has no GitHub App yet. Open /setup with the setup code from the service's log, for example:", semanticRole: .p)
                Element("pre") { Text(verbatim: "\(serviceURL)/setup?code=…") }
                Hint("The code keeps whoever finds this address first from making the service theirs. Set HOMERUN_SETUP_CODE to choose it yourself.")
            }
        }
    }
}
