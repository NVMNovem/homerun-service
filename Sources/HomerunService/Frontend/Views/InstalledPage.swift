import SwiftWebUIStatic

/// Where GitHub sends someone after they install the App.
struct InstalledPage: View {

    let serviceURL: String

    var body: some View {
        PageLayout("Homerun is installed") {
            Text("The App is installed. On each Mac that should run jobs, run:", semanticRole: .p)
            Element("pre") { Text(verbatim: "homerun setup --service \(serviceURL)") }
            Hint("The Mac shows a code; enter it on GitHub to sign in. You can change which repositories the App reaches at any time in your GitHub settings under Applications.")
        }
    }
}
