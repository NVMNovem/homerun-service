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
                Text("Self-hosted GitHub Actions runners on your Apple silicon Macs, one fresh virtual machine per job.", semanticRole: .p)
                Element("ol") {
                    Element("li") {
                        Link("Install the Homerun App", destination: app.installURL)
                        Text(verbatim: publicApp
                            ? " on your organisation or personal account. GitHub lets you choose all repositories or only the ones your Macs should serve."
                            : " on the repositories your Macs should serve.")
                    }
                    Element("li") {
                        Text("On each Mac, run ")
                        Element("code") { Text(verbatim: signInCommand) }
                        Text(" and enter the code it shows on GitHub.")
                    }
                    Element("li") {
                        Text("Give a job ")
                        Element("code") { Text(verbatim: "runs-on: [self-hosted, homerun]") }
                        Text(" and it runs on one of your Macs.")
                    }
                }
                if publicApp { SharedAppNote() }
            } else {
                Text("This service has no GitHub App yet. Open /setup with the setup code from the service's log, for example:", semanticRole: .p)
                Element("pre") { Text(verbatim: "\(serviceURL)/setup?code=…") }
                Hint("The code keeps whoever finds this address first from making the service theirs. Set HOMERUN_SETUP_CODE to choose it yourself.")
            }
        }
    }
}

/// What installing the shared App means, for the public instance's visitors.
struct SharedAppNote: View {

    var body: some View {
        Callout {
            Text("What the App can do", semanticRole: .h2).font(.headline)
            Element("ul") {
                Element("li") {
                    Text("Only where you install it. ").bold()
                    Text("It sees the repositories you pick and nothing else. Uninstalling it removes all access at once.")
                }
                Element("li") {
                    Text("Only what runners need. ").bold()
                    Text("Self-hosted runners and Actions variables (write), Actions jobs, members and metadata (read). It cannot read your code.")
                }
                Element("li") {
                    Text("Jobs run on your Macs. ").bold()
                    Text("The service only hands your Mac a one-job runner configuration; your code and build output never pass through it. ")
                    Link("What the service keeps", destination: "/privacy")
                }
                Element("li") {
                    Text("Rather keep it all in-house? ").bold()
                    Text("Homerun is open source: ")
                    Link("run your own service", destination: "https://github.com/NVMNovem/homerun-service#readme")
                    Text(" with a private App for your organisation.")
                }
            }
        }
    }
}
