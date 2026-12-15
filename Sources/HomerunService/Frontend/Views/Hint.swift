import SwiftWebUIStatic

/// Small grey text under a field or a step.
struct Hint: View {

    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(verbatim: text, semanticRole: .p).font(.footnote).foregroundStyle(PageStyle.muted).lineHeight(.multiple(1.5))
    }
}
