import SwiftWebUIStatic

/// A tinted box that sets an explanation apart from the steps around it.
struct Callout<Content: View>: View {

    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: .px(10)) {
            content
        }
        .padding(.px(20))
        .background(PageStyle.tint)
        .cornerRadius(.px(12))
        .alignSelf(.stretch)
    }
}
