import SwiftUI

/// 只有黑、白和它们之间的灰
enum Tone {
    static let ground = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : UIColor(white: 0.935, alpha: 1) })
    static let sheet = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.09, alpha: 1) : .white })
    static let ink = Color.primary
    /// 实心按钮用：压在玻璃上也不会被冲淡
    static let solid = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .white : .black })
    static let onSolid = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : .white })
    static let reverse = Color(uiColor: .systemBackground)
    static let quiet = Color.secondary
    /// 深色模式里玻璃常压在白纸上，垫一层黑，字才看得清
    static let smoke = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.04, alpha: 0.72) : UIColor(white: 1, alpha: 0) })
    static let hairline = Color.primary.opacity(0.1)
    /// 开关打开时的底色。深色模式不能用白的，会跟白色的圆钮混在一起
    static let on = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.55, alpha: 1) : .black })
}

extension View {
    /// iOS 26 起用系统液态玻璃，旧系统退回毛玻璃
    @ViewBuilder func glass<S: Shape>(_ shape: S, solid: Bool = false, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            let g: Glass = solid ? .regular.tint(Tone.ink) : .regular.tint(Tone.smoke)
            glassEffect(interactive ? g.interactive() : g, in: shape)
        } else if solid {
            background(Tone.ink, in: shape)
        } else {
            background(.ultraThinMaterial, in: shape).overlay(shape.stroke(Color.white.opacity(0.25), lineWidth: 0.6)).shadow(color: .black.opacity(0.08), radius: 14, y: 6)
        }
    }
    @ViewBuilder func glassID(_ id: String, in ns: Namespace.ID) -> some View {
        if #available(iOS 26.0, *) { glassEffectID(id, in: ns) } else { self }
    }
    /// 样式面板：浅色用系统玻璃，深色垫实
    func sheetGlass(_ dark: Bool) -> some View { modifier(SheetGlass(dark: dark)) }
    /// 纸的边缘
    func sheetEdge(_ r: CGFloat) -> some View {
        clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            .shadow(color: .black.opacity(0.07), radius: 12, y: 5)
            .shadow(color: .black.opacity(0.05), radius: 1, y: 0.5)
    }
}

private struct SheetGlass: ViewModifier {
    let dark: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if dark { content.presentationBackground { Rectangle().fill(.ultraThinMaterial).overlay(Color.black.opacity(0.62)) } } else { content }
    }
}

/// 一排玻璃一起画。间距给 0：挨得近也各是各的，不会在中间粘成一条
struct GlassGroup<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        if #available(iOS 26.0, *) { GlassEffectContainer(spacing: 0) { content } } else { content }
    }
}

struct RoundGlassButton: View {
    let icon: String, label: String
    var size: CGFloat = 54
    /// 旧系统没有的图标用这个代替
    var fallbackIcon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: UIImage(systemName: icon) == nil ? fallbackIcon ?? icon : icon).font(.system(size: 19, weight: .medium)).foregroundStyle(Tone.ink)
                .frame(width: size, height: size).contentShape(Circle())
        }
        .buttonStyle(.plain).glass(Circle()).accessibilityLabel(label)
    }
}

/// 这块界面上的小字用哪种字迹写，nil 是自己的
private struct InkHandKey: EnvironmentKey { static let defaultValue: Hand? = nil }
extension EnvironmentValues { var inkHand: Hand? { get { self[InkHandKey.self] } set { self[InkHandKey.self] = newValue } } }

/// 用字库里的笔迹写一小段字或公式
struct InkLabel: View {
    @Environment(Studio.self) private var studio
    @Environment(\.colorScheme) private var scheme
    let text: String
    var em: CGFloat = 22
    var seed = 5
    @Environment(\.inkHand) private var hand
    var body: some View {
        let _ = studio.library.version
        let b = studio.quill.snippet(text, seed: seed, hand: hand)
        let a = max(b.a, 0.62), d = max(b.d, 0.14)
        Canvas { g, _ in
            g.withCGContext { c in
                c.translateBy(x: 0.06 * em, y: (a + 0.06) * em); c.scaleBy(x: em, y: em)
                var s = CGSurface(c, ink: CGColor(gray: scheme == .dark ? 1 : 0, alpha: 1))
                Ink.draw(b, on: &s, bold: 0.35)
            }
        }
        .frame(width: (b.w + 0.12) * em, height: (a + d + 0.12) * em)
        .accessibilityHidden(true)
    }
}

/// 一笔一笔写出来的字标，用一种随机造出来的字迹。轻点换一种
struct WrittenMark: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var still
    let text: String
    var em: CGFloat = 62
    @State private var seed = Int.random(in: 1...99999)
    @Binding var hand: Hand?
    @State private var progress = 0.0

    var body: some View {
        let s = studio.quill.strokes(of: text, seed: seed, hand: hand)
        Strokes(strokes: s.strokes, em: em, progress: progress)
            .frame(width: s.width * em + 4, height: em * 1.12)
            .contentShape(Rectangle())
            .onTapGesture { seed = Int.random(in: 1...99999); hand = Hand.random(studio.bones)?.hand; write() }
            .onAppear { if progress == 0 { write() } }
            .accessibilityElement().accessibilityLabel(text).accessibilityAddTraits(.isHeader)
    }
    private func write() {
        if still { progress = 1; return }
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { progress = 0.001 }
        withAnimation(.easeInOut(duration: 1.1).delay(0.05)) { progress = 1 }
    }

    private struct Strokes: View, Animatable {
        let strokes: [[InkPoint]]
        let em: CGFloat
        var progress: Double
        var animatableData: Double { get { progress } set { progress = newValue } }
        var body: some View {
            Canvas { g, _ in
                var left = Int(Double(strokes.reduce(0) { $0 + $1.count }) * progress)
                for p in strokes where left > 1 {
                    let n = min(left, p.count); left -= p.count
                    for i in stride(from: 1, to: n, by: 1) {
                        var q = Path()
                        q.move(to: at(p[i - 1])); q.addLine(to: at(p[i]))
                        g.stroke(q, with: .color(Tone.ink), style: StrokeStyle(lineWidth: em * 0.06 * (p[i].w + p[i - 1].w) / 2, lineCap: .round))
                    }
                }
            }
        }
        private func at(_ p: InkPoint) -> CGPoint { CGPoint(x: p.x * em + 2, y: (p.y + 0.94) * em) }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
