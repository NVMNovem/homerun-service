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
                if publicApp {
                    HStack(alignment: .top, spacing: .px(16)) {
                        OptionCard(
                            title: "Use the shared App",
                            text: "Install Novem's Homerun App and start in a minute. Nothing to host; you choose which repositories it reaches.",
                            action: "Install the Homerun App", destination: app.installURL, primary: true
                        )
                        OptionCard(
                            title: "Run your own",
                            text: "Host the open-source Homerun service yourself. It creates a private GitHub App for your organisation, so access and keys stay in-house.",
                            action: "How to run your own", destination: "https://github.com/NVMNovem/homerun-service#run-it", primary: false
                        )
                    }
                    .flexWrap(.wrap)
                    .alignSelf(.stretch)
                    Text("Get started with the shared App", semanticRole: .h2).font(.headline).padding(.top, .px(8))
                }
                Element("ol") {
                    Element("li") {
                        Link("Install the Homerun App", destination: app.installURL)
                        Text(verbatim: publicApp
                            ? " on your organisation or personal account. GitHub lets you choose all repositories or only the ones your Macs should serve."
                            : " on the repositories your Macs should serve.")
                    }
                    Element("li") {
                        Text("On each Mac, install Homerun: ")
                        Element("code") { Text(verbatim: "curl -fsSL \(serviceURL)/install | bash") }
                    }
                    Element("li") {
                        Text("Then run ")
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
            }
        }
    }
}

/// One of the two ways to use Homerun, side by side on the shared instance's front page.
struct OptionCard: View {

    let title: String
    let text: String
    let action: String
    let destination: String
    let primary: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: .px(10)) {
            Text(verbatim: title, semanticRole: .h3).font(.headline)
            Text(verbatim: text, semanticRole: .p).font(.callout).foregroundStyle(PageStyle.muted).flexGrow(1)
            Link(action, destination: destination).attribute("class", primary ? "button" : "button secondary")
        }
        .padding(.px(20))
        .border(width: .px(1), color: primary ? PageStyle.accent : PageStyle.line)
        .cornerRadius(.px(12))
        .flexGrow(1)
        .flexBasis(.px(240))
        .minWidth(.zero)
        .alignSelf(.stretch)
    }
}
