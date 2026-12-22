import SwiftUI

/// 从外面操作输入框：插入公式、跳格、收键盘
@MainActor
final class TextDriver {
    weak var view: UITextView?
    private var wantsFocus = false
    func attach(_ v: UITextView) { view = v; if wantsFocus { focus() } }
    func focus() { wantsFocus = true; Task { @MainActor in try? await Task.sleep(for: .milliseconds(60)); view?.becomeFirstResponder() } }
    func blur() { wantsFocus = false; view?.resignFirstResponder() }

    private var ns: NSString { (view?.text ?? "") as NSString }

    /// 光标是不是已经在 $…$ 里
    private func inFormula(_ at: Int) -> Bool {
        let start = ns.lineRange(for: NSRange(location: at, length: 0)).location
        return ns.substring(with: NSRange(location: start, length: at - start)).replacingOccurrences(of: "$$", with: "$").filter { $0 == "$" }.count % 2 == 1
    }
    func insert(_ k: FormulaKey) {
        guard let v = view else { return }
        let r = v.selectedRange, picked = ns.substring(with: r), wrap = !k.plain && !inFormula(r.location)
        let head = (wrap ? "$" : "") + k.before, all = head + picked + k.after + (wrap ? "$" : "")
        replace(r, all, caret: r.location + (head as NSString).length + r.length)
    }
    /// 在光标所在行的后面放一整块
    func put(_ block: String) {
        guard let v = view else { return }
        let at = min(NSMaxRange(v.selectedRange), ns.length), line = ns.lineRange(for: NSRange(location: at, length: 0))
        var end = NSMaxRange(line)
        if end > line.location, end <= ns.length, ns.character(at: end - 1) == 10 { end -= 1 }
        let empty = end == line.location, s = (empty ? "" : "\n") + block + (end == ns.length ? "\n" : "")
        replace(NSRange(location: end, length: 0), s, caret: end + (s as NSString).length)
    }
    /// 跳到下一个空格子，或者跳出当前括号、公式
    func advance() {
        guard let v = view else { return }
        var i = NSMaxRange(v.selectedRange)
        while i < ns.length {
            let c = ns.character(at: i); i += 1
            if c == 10 { i -= 1; break }
            if c == 125 || c == 36 {
                if c == 125 { // } 后面紧跟 { 或 ^{ 、_{ 时，直接进到下一格
                    let j = i < ns.length && (ns.character(at: i) == 94 || ns.character(at: i) == 95) ? i + 1 : i
                    if j < ns.length, ns.character(at: j) == 123 { i = j + 1 }
                }
                break
            }
        }
        v.selectedRange = NSRange(location: i, length: 0)
        v.delegate?.textViewDidChangeSelection?(v)
    }
    private func replace(_ r: NSRange, _ s: String, caret: Int) {
        guard let v = view, let a = v.position(from: v.beginningOfDocument, offset: r.location), let b = v.position(from: a, offset: r.length), let t = v.textRange(from: a, to: b) else { return }
        v.replace(t, withText: s) // 走系统通道，可以摇一摇撤销
        v.selectedRange = NSRange(location: caret, length: 0)
        v.delegate?.textViewDidChange?(v)
    }
}

struct TextPane: UIViewRepresentable {
    @Binding var text: String
    @Binding var caret: Double
    let driver: TextDriver

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.backgroundColor = .clear
        v.textContainerInset = UIEdgeInsets(top: 20, left: 18, bottom: 24, right: 18)
        v.autocorrectionType = .no; v.autocapitalizationType = .none
        v.smartQuotesType = .no; v.smartDashesType = .no; v.smartInsertDeleteType = .no
        v.keyboardDismissMode = .interactive
        v.alwaysBounceVertical = true
        v.tintColor = .label
        v.delegate = context.coordinator
        v.text = text
        v.accessibilityLabel = "原文"
        context.coordinator.paint(v)
        driver.attach(v)
        v.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {
        context.coordinator.parent = self
        if v.markedTextRange == nil, v.text != text { v.text = text; context.coordinator.paint(v) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: TextPane
        init(_ p: TextPane) { parent = p }

        static let body = UIFont.systemFont(ofSize: 17), code = UIFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        static let para: NSParagraphStyle = { let p = NSMutableParagraphStyle(); p.lineSpacing = 6; p.paragraphSpacing = 4; return p }()
        static let formula = try! NSRegularExpression(pattern: #"\$\$[^$]*\$\$|\$[^$\n]*\$|(?m)^(@|```).*$"#)

        /// 公式用等宽灰字，正文用黑字
        func paint(_ v: UITextView) {
            let s = v.textStorage, all = NSRange(location: 0, length: s.length)
            s.beginEditing()
            s.setAttributes([.font: Self.body, .foregroundColor: UIColor.label, .paragraphStyle: Self.para], range: all)
            for m in Self.formula.matches(in: s.string, range: all) { s.addAttributes([.font: Self.code, .foregroundColor: UIColor.secondaryLabel], range: m.range) }
            s.endEditing()
            v.typingAttributes = [.font: Self.body, .foregroundColor: UIColor.label, .paragraphStyle: Self.para]
        }
        func textViewDidChange(_ v: UITextView) {
            guard v.markedTextRange == nil else { return } // 拼音还没选字
            paint(v)
            if parent.text != v.text { parent.text = v.text }
            textViewDidChangeSelection(v)
        }
        func textViewDidChangeSelection(_ v: UITextView) {
            guard v.markedTextRange == nil else { return }
            let s = v.text as NSString, at = min(v.selectedRange.location, s.length)
            var row = 0
            for i in 0..<at where s.character(at: i) == 10 { row += 1 }
            let line = s.lineRange(for: NSRange(location: at, length: 0))
            let part = line.length > 0 ? Double(at - line.location) / Double(line.length + 1) : 0
            let c = Double(row) + min(0.999, part)
            if parent.caret != c { DispatchQueue.main.async { self.parent.caret = c } }
        }
    }
}

struct FormulaKey: Identifiable {
    let name: String
    /// 按钮上用自己的笔迹写出来的样子
    let face: String
    let before: String
    var after = ""
    /// 不需要放进 $ 里
    var plain = false
    var id: String { name }

    static let all: [FormulaKey] = [
        .init(name: "公式", face: "$f(x)$", before: "", after: ""),
        .init(name: "单独一行的公式", face: "$f(x)=$", before: "\n$$", after: "$$\n", plain: true),
        .init(name: "分式", face: #"$\frac{a}{b}$"#, before: #"\frac{"#, after: "}{}"),
        .init(name: "根号", face: #"$\sqrt{x}$"#, before: #"\sqrt{"#, after: "}"),
        .init(name: "上标", face: "$x^2$", before: "^{", after: "}"),
        .init(name: "下标", face: "$x_0$", before: "_{", after: "}"),
        .init(name: "积分", face: #"$\int$"#, before: #"\int_{"#, after: "}^{}"),
        .init(name: "求和", face: #"$\sum$"#, before: #"\sum_{"#, after: "}^{}"),
        .init(name: "极限", face: #"$\lim$"#, before: #"\lim_{x\to "#, after: "}"),
        .init(name: "矢量", face: #"$\vec{E}$"#, before: #"\vec{"#, after: "}"),
        .init(name: "方框", face: #"$\boxed{x}$"#, before: #"\boxed{"#, after: "}"),
        .init(name: "分段", face: #"$\begin{cases}a\\b\end{cases}$"#, before: #"\begin{cases}"#, after: #", & x<0\\ , & x\ge 0\end{cases}"#),
        .init(name: "推出", face: #"$\Rightarrow$"#, before: #"\Rightarrow "#),
        .init(name: "趋于", face: #"$\to$"#, before: #"\to "#),
        .init(name: "偏导", face: #"$\partial$"#, before: #"\partial "#),
        .init(name: "梯度", face: #"$\nabla$"#, before: #"\nabla "#),
        .init(name: "无穷", face: #"$\infty$"#, before: #"\infty "#),
        .init(name: "叉乘", face: #"$\times$"#, before: #"\times "#),
        .init(name: "小于等于", face: #"$\le$"#, before: #"\le "#),
        .init(name: "大于等于", face: #"$\ge$"#, before: #"\ge "#),
        .init(name: "不等于", face: #"$\ne$"#, before: #"\ne "#),
        .init(name: "pi", face: #"$\pi$"#, before: #"\pi "#),
        .init(name: "theta", face: #"$\theta$"#, before: #"\theta "#),
        .init(name: "omega", face: #"$\omega$"#, before: #"\omega "#),
        .init(name: "epsilon", face: #"$\varepsilon$"#, before: #"\varepsilon "#),
        .init(name: "mu", face: #"$\mu$"#, before: #"\mu "#),
        .init(name: "lambda", face: #"$\lambda$"#, before: #"\lambda "#),
        .init(name: "alpha", face: #"$\alpha$"#, before: #"\alpha "#),
        .init(name: "beta", face: #"$\beta$"#, before: #"\beta "#),
        .init(name: "sigma", face: #"$\sigma$"#, before: #"\sigma "#),
    ]
}

/// 悬在纸上的公式条
struct FormulaBar: View {
    let driver: TextDriver
    let figure: () -> Void
    @State private var taps = 0
    var body: some View {
        GlassGroup {
            HStack(spacing: 10) {
                ScrollView(.horizontal) {
                    HStack(spacing: 2) {
                        ForEach(FormulaKey.all) { k in
                            Button { driver.insert(k); taps += 1 } label: {
                                InkLabel(text: k.face, em: k.name == "分段" || k.name == "分式" ? 14 : 18)
                                    .frame(minWidth: 44, minHeight: 50).padding(.horizontal, 3).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel(k.name)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .scrollIndicators(.hidden).frame(height: 50).clipShape(Capsule()).glass(Capsule(), interactive: false)
                RoundGlassButton(icon: "chart.xyaxis.line", label: "画图", size: 50, action: figure)
                RoundGlassButton(icon: "arrow.right.to.line", label: "跳到下一格", size: 50) { driver.advance(); taps += 1 }
            }
        }
        .padding(.horizontal, 12)
        .sensoryFeedback(.selection, trigger: taps)
    }
}
