import SwiftWebUIStatic

/// Posts the App manifest to GitHub. A script submits it at once; the button is for browsers
/// without scripts.
struct ManifestRedirectPage: View {

    let action: String
    let fieldName: String
    let manifestJSON: String

    var body: some View {
        PageLayout("Continue on GitHub") {
            Text("GitHub opens next and shows the App's name and permissions. Confirm there to create it.", semanticRole: .p)
            Form {
                Element("input").attribute("type", "hidden").attribute("name", fieldName).attribute("value", manifestJSON)
                Button("Create the App on GitHub").attribute("type", "submit")
            }
            .attribute("id", "manifest")
            .attribute("method", "post")
            .attribute("action", action)
        }
    }

    static let script = "document.getElementById('manifest').submit()"
}
