import SwiftWebUIStatic

/// What is left once the App exists: device flow, which a manifest cannot switch on, and the
/// installation.
struct NextStepsPage: View {

    let slug: String
    let settingsURL: String
    let installURL: String
    let publicApp: Bool

    var body: some View {
        PageLayout("Two more steps") {
            Element("p") {
                Text("GitHub App ")
                Element("code") { Text(verbatim: slug) }
                Text(" exists. Finish it on GitHub:")
            }
            Element("ol") {
                Element("li") {
                    Text("Open the ")
                    Link("App's settings", destination: settingsURL)
                    Text(", tick ")
                    Text("Enable Device Flow").bold()
                    Text(" and save. Macs sign in with it, and GitHub does not let a manifest switch it on.")
                }
                Element("li") {
                    Link("Install the App", destination: installURL)
                    Text(verbatim: publicApp
                        ? " on your own account to try it. Everyone else installs it from the same link."
                        : " on the organisation, or only on the repositories your Macs should serve.")
                }
            }
        }
    }
}
