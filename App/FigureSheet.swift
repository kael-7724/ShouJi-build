import SwiftUI

/// 原文里一张图的代码，和它占了哪几行
struct FigureSource: Identifiable {
    let id = UUID()
    var code = ""
    var head = ""
    /// 改已有的图时，是原文的第几行到第几行
    var lines: Range<Int>?

    static func at(_ row: Int, in text: String) -> FigureSource? {
        let R = Writer.rows(text)
        guard R.indices.contains(row), R[row].text.hasPrefix("@draw"), let m = R[row].text.firstIndex(of: Writer.mark) else { return nil }
        let t = R[row].text
        return FigureSource(code: String(t[t.index(after: m)...]), head: String(t[t.index(t.startIndex, offsetBy: 5)..<m]), lines: R[row].line..<(R[row].line + R[row].lines))
    }
    /// 图题和放哪，都写在 @draw 那一行后面
    var caption: String {
        get { guard let r = head.range(of: #"(图|题|caption)\s*=\s*("[^"]*"|\S+)"#, options: .regularExpression) else { return "" }; return head[r].split(separator: "=", maxSplits: 1).last.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"")) } ?? "" }
        set { head = head.replacingOccurrences(of: #"\s*(图|题|caption)\s*=\s*("[^"]*"|\S+)"#, with: "", options: .regularExpression); let v = newValue.replacingOccurrences(of: "\"", with: ""); if !v.isEmpty { head += " 图=\"\(v)\"" } }
    }
    var place: String {
        get { head.contains("单独") || head.contains("block") ? "单独" : head.contains("嵌") || head.contains("side") ? "嵌入" : "" }
        set { head = head.replacingOccurrences(of: #"\s*(单独|嵌入|嵌|block|side)(?=\s|$)"#, with: "", options: .regularExpression); if !newValue.isEmpty { head += " " + newValue } }
    }
    var block: String { "@draw\(head)\n\(code.trimmingCharacters(in: .whitespacesAndNewlines))\n@end" }
    func replaced(in text: String) -> String {
        var L = text.components(separatedBy: "\n")
        guard let r = lines, r.upperBound <= L.count else { return text }
        L.replaceSubrange(r, with: [block])
        return L.joined(separator: "\n")
    }
    /// 连同 @draw、``` 一起贴进来时，去掉外壳
    mutating func unwrap() {
        var L = code.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        guard L.count > 1 else { return }
        var hit = false
        if L[0].hasPrefix("```"), L.last?.trimmingCharacters(in: .whitespaces) == "```" { L.removeFirst(); L.removeLast(); hit = true }
        if let f = L.first, f.hasPrefix("@draw") || f.hasPrefix("@画图"), let e = L.last?.trimmingCharacters(in: .whitespaces), e == "@end" || e == "@完" {
            head = String(f.dropFirst(f.hasPrefix("@draw") ? 5 : 3)); L.removeFirst(); L.removeLast(); hit = true
        }
        if hit { code = L.joined(separator: "\n") }
    }
}

struct FigureSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let style: Style
    @State var source: FigureSource
    let done: (FigureSource) -> Void
    @State private var group = SketchPad.shared.groups.first?.name ?? ""
    @State private var picture: (box: Box, faults: [Sketch.Fault]) = (Box(), [])
    @State private var copied = false
    @State private var board: PartBoard?
    @State private var inner = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
              if inner, let board { PartsPane(board: board) } else {
                if !typing {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(SketchPad.shared.groups) { g in
                                Button(g.name) { group = g.name }.font(.system(size: 15, weight: .medium)).foregroundStyle(group == g.name ? Tone.onSolid : Tone.ink)
                                    .padding(.horizontal, 16).frame(height: 38).background(group == g.name ? Tone.solid : Tone.sheet, in: Capsule()).accessibilityAddTraits(group == g.name ? .isSelected : [])
                            }
                        }.padding(.horizontal, 18)
                    }.scrollIndicators(.hidden)
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 10) {
                            ForEach(SketchPad.shared.groups.first { $0.name == group }?.samples ?? []) { s in
                                Button { source.code = s.code } label: {
                                    VStack(spacing: 6) {
                                        FigureThumb(code: s.code, style: style).frame(width: 100, height: 70)
                                        Text(s.name).font(.system(size: 12)).foregroundStyle(Color(white: 0.43)).lineLimit(1)
                                    }
                                    .frame(width: 112, height: 106).background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                }.buttonStyle(.plain).accessibilityLabel(s.name)
                            }
                        }.padding(.horizontal, 18)
                    }.scrollIndicators(.hidden).frame(height: 106).id(group)
                }
                BoxView(box: picture.box, tone: style.ink).frame(maxWidth: .infinity, maxHeight: .infinity).padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).padding(.horizontal, 18).accessibilityLabel("画出来的样子")
                if let f = picture.faults.first {
                    Text((f.line.map { picture.faults.isEmpty || !source.code.contains("\n") ? "" : "第 \($0 + 1) 行：" } ?? "") + f.msg)
                        .font(.system(size: 14)).foregroundStyle(Tone.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
                }
                TextEditor(text: $source.code).font(.system(size: 14, design: .monospaced)).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .scrollContentBackground(.hidden).focused($typing).padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Tone.sheet, in: RoundedRectangle(cornerRadius: 20, style: .continuous)).padding(.horizontal, 18).frame(maxHeight: typing ? .infinity : 150).accessibilityLabel("画图的代码")
                if !typing {
                    HStack(spacing: 10) {
                        TextField("图的标题，可以不写", text: Binding(get: { source.caption }, set: { source.caption = $0 })).font(.system(size: 15)).padding(.horizontal, 16).frame(height: 44).background(Tone.sheet, in: Capsule()).accessibilityLabel("图的标题")
                        Picker("这张图放哪", selection: Binding(get: { source.place }, set: { source.place = $0 })) { Text("位置跟随样式").tag(""); Text("单独一块").tag("单独"); Text("嵌在右边").tag("嵌入") }.labelsHidden().tint(Tone.ink)
                    }.padding(.horizontal, 18)
                    Button { UIPasteboard.general.string = SketchPad.shared.guide; copied = true; Task { try? await Task.sleep(for: .seconds(3)); copied = false } } label: {
                        Text(copied ? "复制好了，发给 AI，后面写要画什么" : "复制说明给 AI，让它来写").font(.system(size: 15, weight: .medium)).frame(maxWidth: .infinity).frame(height: 48).contentShape(Capsule())
                    }.buttonStyle(.plain).glass(Capsule()).padding(.horizontal, 18)
                }
              }
            }
            .padding(.bottom, 10).background(Tone.ground.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") }
                ToolbarItem(placement: .principal) {
                    Picker("怎么改", selection: Binding(get: { inner }, set: { show($0) })) { Text("部件").tag(true); Text("代码").tag(false) }.pickerStyle(.segmented).frame(width: 160)
                }
                ToolbarItem(placement: .confirmationAction) { Button(source.lines == nil ? "放进去" : "改好了") { if inner, let board { source.code = board.code }; done(source); dismiss() }.fontWeight(.semibold).disabled(picture.box.items.isEmpty) }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("收起键盘") { typing = false } }
            }
        }
        .onAppear { if source.lines != nil, board == nil { show(true) } }
        .task(id: source.code + source.head) {
            if source.code.isEmpty { source.code = SketchPad.shared.groups.first?.samples.first?.code ?? ""; return }
            let old = source.code; source.unwrap()
            if source.code != old { return }
            if !picture.box.items.isEmpty { try? await Task.sleep(for: .milliseconds(160)) }
            if !Task.isCancelled { picture = await studio.press.figure(source.code, source.head, style) }
        }
    }
}

extension FigureSheet {
    /// 部件和代码两边来回换，内容带过去
    private func show(_ parts: Bool) {
        typing = false
        if parts {
            let b = PartBoard(writer: studio.bench, style: style)
            b.head = source.head; b.load(source.code); board = b; inner = true
            #if DEBUG
            if Stage.name == "parts" { b.pick([1]) }
            #endif
        } else { if let board { source.code = board.code }; inner = false }
    }
}

private struct FigureThumb: View {
    @Environment(Studio.self) private var studio
    let code: String, style: Style
    @State private var box = Box()
    var body: some View { BoxView(box: box, tone: style.ink).task { if box.items.isEmpty { box = await studio.press.figure(code, "", style).box } } }
}

/// 把一块内容缩放到正好放下
struct BoxView: View {
    let box: Box
    let tone: String
    var body: some View {
        Canvas { g, size in
            guard !box.items.isEmpty else { return }
            let h = box.a + box.d + 0.2, k = min(30, size.width / (box.w + 0.4), size.height / h)
            g.withCGContext { c in
                c.translateBy(x: (size.width - box.w * k) / 2, y: (size.height - h * k) / 2 + (box.a + 0.1) * k); c.scaleBy(x: k, y: k)
                var s = CGSurface(c, ink: UIColor(hex: tone).cgColor)
                Ink.draw(box, on: &s, bold: k < 14 ? 0.2 : 0.4)
            }
        }
    }
}
