import SwiftWebUIStatic

/// What a Homerun service learns and keeps. Mirrors Docs/Privacy.md.
struct PrivacyPage: View {

    var body: some View {
        PageLayout("Privacy") {
            Text("What a Homerun service learns about the people and Macs that use it. This applies to Novem's shared instance and to every self-hosted one.", semanticRole: .p)
            Element("table") {
                Element("thead") {
                    Element("tr") {
                        Element("th") { Text("What") }
                        Element("th") { Text("Why") }
                        Element("th") { Text("Kept") }
                    }
                }
                Element("tbody") {
                    Row(what: "Your GitHub login", why: "To check that you administer the organisation or repository you serve",
                        kept: "With your session, until it is unused for 30 days or you sign out; and in the audit log")
                    Row(what: "The name your Mac gives itself", why: "So the audit log says which Mac minted a runner", kept: "As above")
                    Row(what: "Which runners were minted or removed, and which HOMERUN_ variables were set, for which target and when",
                        why: "The audit log, for security", kept: "Until the operator removes it")
                    Row(what: "Queued jobs of repositories the App is installed on (id, run id, labels)", why: "To tell Macs about work",
                        kept: "In memory only")
                }
            }
            Text("The service does not store GitHub tokens, does not read your code, sends no telemetry, and shares nothing with third parties. The GitHub App can only do what its permissions allow, and only on the repositories you install it on. To remove everything, uninstall the App and sign your Macs out.", semanticRole: .p)
            Element("p") {
                Text("Questions or a deletion request for Novem's instance: ")
                Link("open an issue", destination: "https://github.com/NVMNovem/homerun-service/issues")
                Text(" or contact Novem directly.")
            }
        }
    }

    struct Row: View {
        let what: String
        let why: String
        let kept: String

        var body: some View {
            Element("tr") {
                Element("td") { Text(verbatim: what) }
                Element("td") { Text(verbatim: why) }
                Element("td") { Text(verbatim: kept) }
            }
        }
    }
}
