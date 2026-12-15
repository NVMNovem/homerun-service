import SwiftWebUIStatic

/// The form that creates the service's GitHub App from a manifest.
struct SetupPage: View {

    /// The setup code the form sends back, so the POST is as protected as this page.
    let code: String
    let organization: String
    /// Whether this is a shared instance, whose App any account can install.
    let publicApp: Bool

    var body: some View {
        PageLayout("Create your GitHub App") {
            Text(verbatim: publicApp
                ? "This service runs as one public GitHub App that every account installs. Create it once; GitHub shows each permission before you confirm."
                : "Homerun talks to GitHub through a GitHub App that you create and own. It takes a minute: fill in the owner, check the name, and confirm on GitHub.",
                 semanticRole: .p)
            if publicApp { PublicAppNote() } else { WhyOwnApp() }
            Form {
                Element("input").attribute("type", "hidden").attribute("name", "code").attribute("value", code)
                VStack(alignment: .leading, spacing: .px(20)) {
                VStack(alignment: .leading, spacing: .px(6)) {
                    Label {
                        Text("Organisation that owns the App")
                        Element("input").attribute("type", "text").attribute("name", "organization").attribute("id", "organization")
                            .attribute("value", organization).attribute("maxlength", "39").attribute("placeholder", "your-organisation")
                            .attribute("autocomplete", "off").attribute("spellcheck", "false")
                    }
                    Hint("The login as it appears in github.com/<login>. Leave it empty to create the App on your personal account.")
                }
                .alignSelf(.stretch)
                VStack(alignment: .leading, spacing: .px(6)) {
                    Label {
                        Text("App name")
                        Element("input").attribute("type", "text").attribute("name", "name").attribute("id", "name")
                            .attribute("value", AppName.suggested(organization: organization) ?? "")
                            .attribute("maxlength", String(AppName.maximumLength)).attribute("placeholder", "Homerun for your-organisation")
                            .attribute("autocomplete", "off")
                    }
                    Hint("App names are unique across all of GitHub and may not match an existing account, so plain \u{201C}Homerun\u{201D} is taken. \u{201C}Homerun for <owner>\u{201D} is almost always free and says whose runners these are. You can change it here or later in the App's settings.")
                }
                .alignSelf(.stretch)
                HStack(spacing: .px(12)) {
                    Button("Continue on GitHub").attribute("type", "submit")
                }
                .padding(.top, .px(4))
                }
            }
            .attribute("method", "post")
            .attribute("action", "/setup/manifest")
            .alignSelf(.stretch)
        }
    }

    /// Keeps the name in step with the organisation until someone edits the name themselves.
    static let script = """
    (function(){var o=document.getElementById('organization'),n=document.getElementById('name');if(!o||!n)return;
    var p='\(AppName.prefix)',max=\(AppName.maximumLength),touched=n.value!==''&&n.value!==p+o.value.trim();
    n.addEventListener('input',function(){touched=true});
    o.addEventListener('input',function(){if(touched)return;var v=o.value.trim();n.value=v?(p+v).slice(0,max):''});})();
    """
}

/// Why a self-hosted service makes its own App instead of using someone else's.
struct WhyOwnApp: View {

    var body: some View {
        Callout {
            Text("Why your own GitHub App?", semanticRole: .h2).font(.headline)
            Element("ul") {
                Element("li") {
                    Text("Access stays inside your organisation. ").bold()
                    Text("The App is private: only its owner can install it, and nobody outside your organisation, Novem included, can use it or see your jobs.")
                }
                Element("li") {
                    Text("You hold the key. ").bold()
                    Text("GitHub hands the App's private key once, to this service, on your own infrastructure. Your Macs only ever receive a one-job runner configuration.")
                }
                Element("li") {
                    Text("You choose where it reaches. ").bold()
                    Text("Install it on the whole organisation or on a few repositories. It can do nothing anywhere else, and uninstalling it removes all access at once.")
                }
                Element("li") {
                    Text("It asks for little. ").bold()
                    Text("Self-hosted runners and Actions variables (write), Actions jobs, members and metadata (read). It cannot read your code.")
                }
            }
        }
    }
}

/// What the operator of a shared instance should know before creating its public App.
struct PublicAppNote: View {

    var body: some View {
        Callout {
            Text("A shared instance", semanticRole: .h2).font(.headline)
            Text("This service is set up as a shared instance (HOMERUN_PUBLIC_APP), so the App will be public: any account can install it, and the service serves everyone who does. To keep access inside one organisation, run your own service without that setting.", semanticRole: .p)
        }
    }
}
