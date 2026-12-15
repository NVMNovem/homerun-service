import SwiftWebUIStatic
import Vapor

extension Response {

    /// An HTML page rendered from a SwiftWebUI view, with its CSS inline so a page is one request.
    ///
    /// The pages hold setup codes and manifests, so they are never cached or framed.
    static func page<Page: SwiftWebUI.View>(_ view: Page, title: String, scripts: [WebScript] = []) -> Response {
        let document = WebDocument(
            title: title + " · Homerun",
            meta: [.charset("utf-8"), .viewport, .init(name: "color-scheme", content: "light dark")],
            renderedView: HTMLRenderer().renderView(view),
            stylesheetPath: nil,
            language: "en",
            renderedStyleDelivery: .inline,
            bodyScripts: scripts
        )
        var headers = HTTPHeaders()
        headers.contentType = .html
        headers.cacheControl = .init(noStore: true)
        headers.add(name: "X-Frame-Options", value: "DENY")
        headers.add(name: "Referrer-Policy", value: "no-referrer")
        return Response(status: .ok, headers: headers, body: .init(string: document.htmlString(prettyPrinted: false)))
    }
}
