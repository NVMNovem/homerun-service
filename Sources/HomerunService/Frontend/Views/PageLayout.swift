import SwiftWebUIStatic

/// The frame every page of the service shares: the Homerun mark, one card, and a footer.
struct PageLayout<Content: View>: View {

    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: .px(20)) {
            HStack(spacing: .px(10)) {
                Text(verbatim: "◆").foregroundStyle(PageStyle.accent).font(.system(size: 18, weight: .bold))
                Link("Homerun", destination: "/").font(.system(size: 17, weight: .semibold)).foregroundStyle(PageStyle.text)
                    .textDecoration(.none)
            }
            VStack(alignment: .leading, spacing: .px(16)) {
                Text(verbatim: title, semanticRole: .h1).font(.system(size: 28, weight: .bold)).lineHeight(.multiple(1.2))
                content
            }
            .padding(.px(32))
            .background(PageStyle.card)
            .border(width: .px(1), color: PageStyle.line)
            .cornerRadius(.px(16))
            .shadow("0 1px 2px rgba(0,0,0,.04), 0 8px 24px rgba(0,0,0,.06)")
            HStack(spacing: .px(16)) {
                Link("Privacy", destination: "/privacy")
                Link("Source", destination: "https://github.com/NVMNovem/homerun-service")
                Text("Homerun is open source, by Novem.")
            }
            .font(.footnote)
            .foregroundStyle(PageStyle.muted)
            .flexWrap(.wrap)
            .padding(.horizontal, .px(4))
        }
        .maxWidth(.px(680))
        .margin(.vertical, .px(48))
        .margin(.horizontal, .auto)
        .padding(.horizontal, .px(16))
        .navigationTitle(title)
        .stylesheet(.inline(PageStyle.base))
    }
}

/// Colours and the element defaults SwiftWebUI's modifiers do not cover (form controls, code).
enum PageStyle {

    static let accent = Color("var(--accent)")
    static let text = Color("var(--text)")
    static let muted = Color("var(--muted)")
    static let card = Color("var(--card)")
    static let line = Color("var(--line)")
    static let tint = Color("var(--tint)")

    static let base = """
    :root{--bg:#f6f7f9;--card:#fff;--text:#16181d;--muted:#5d6470;--line:#e3e6eb;--accent:#0a8a84;--on-accent:#fff;--tint:#e9f7f6;--code:#f1f3f5}
    @media (prefers-color-scheme:dark){:root{--bg:#0f1115;--card:#171a20;--text:#e9ebef;--muted:#9aa2ae;--line:#2a2f38;--accent:#3fd4c8;--on-accent:#06201e;--tint:#10292a;--code:#20242c}}
    *{box-sizing:border-box}
    body{margin:0;background:var(--bg);color:var(--text);font:16px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",system-ui,sans-serif}
    h1,h2,h3,p{margin:0}
    a{color:var(--accent)}
    code,pre{font:14px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace;background:var(--code);border-radius:6px}
    code{padding:.1rem .35rem;overflow-wrap:anywhere}
    pre{margin:0;padding:.75rem 1rem;overflow-x:auto;white-space:pre-wrap;word-break:break-all}
    pre,table{align-self:stretch}
    ol,ul{margin:0;padding-left:1.25rem}
    li+li{margin-top:.5rem}
    label{display:flex;flex-direction:column;gap:.35rem;font-weight:600;align-self:stretch}
    input[type=text]{font:inherit;font-weight:400;padding:.6rem .75rem;border:1px solid var(--line);border-radius:10px;background:var(--bg);color:var(--text);width:100%}
    input[type=text]:focus{outline:2px solid var(--accent);outline-offset:1px;border-color:transparent}
    button,.button{font:inherit;font-weight:600;cursor:pointer;display:inline-block;padding:.7rem 1.2rem;border-radius:999px;border:0;background:var(--accent);color:var(--on-accent);text-decoration:none}
    button:hover,.button:hover{filter:brightness(1.08)}
    .button.secondary{background:transparent;color:var(--accent);box-shadow:inset 0 0 0 1.5px var(--accent)}
    table{border-collapse:collapse;width:100%;font-size:15px}
    th,td{text-align:left;vertical-align:top;padding:.5rem .5rem .5rem 0;border-bottom:1px solid var(--line)}
    th{font-weight:600}
    """
}
