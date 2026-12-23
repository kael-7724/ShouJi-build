import SwiftUI

/// 改图里的部件：点中一个、拖它，改的是代码，整张图跟着重画，斜线会自己补上或让开
@MainActor @Observable final class PartBoard {
    private(set) var code = ""
    private(set) var list = PartList()
    private(set) var figure = Figure()
    private(set) var chosen: [Int] = []
    private(set) var note = ""
    var tied = true
    private(set) var past: [String] = []
    private(set) var future: [String] = []
    /// 换了选中的部件或撤销以后加一，输入框跟着换内容
    private(set) var round = 0
    @ObservationIgnored private var last = ""
    @ObservationIgnored let writer: Writer
    @ObservationIgnored let style: Style
    var head = ""

    init(writer: Writer, style: Style) { self.writer = writer; self.style = style }
    private var ms: (String) -> Double { writer.style = style; return writer.measureLabel }
    var parts: [Part] { chosen.compactMap { i in list.parts.indices.contains(i) ? list.parts[i] : nil } }
    /// 只选了一个（循环画的一组也算一个）
    var one: Part? { let p = parts; return Set(p.map(\.grp)).count == 1 ? p.first : nil }

    func load(_ c: String) { if c == code, !list.parts.isEmpty { return }; code = c; past = []; future = []; chosen = []; redraw() }
    private func redraw() {
        list = SketchPad.shared.parts(code, ms)
        figure = writer.figure(code, head: head, wide: 60, seed: Writer.hash(head, 5), parts: true)
        chosen = chosen.filter { $0 < list.parts.count }
        note = figure.faults.first.map { f in (f.line.map { code.contains("\n") ? "第 \($0 + 1) 行：" : "" } ?? "") + f.msg } ?? ""
    }
    func pick(_ L: [Int], add: Bool = false) {
        let g = Set(L.compactMap { list.parts.indices.contains($0) ? list.parts[$0].grp : nil }), A = list.parts.filter { g.contains($0.grp) }.map(\.id)
        if add { chosen = !A.isEmpty && A.allSatisfy(chosen.contains) ? chosen.filter { !A.contains($0) } : Array(Set(chosen + A)).sorted() } else { chosen = A }
        last = ""; round += 1
    }
    func at(_ p: CGPoint, slack: Double) -> Int? { SketchPad.shared.pick(p.x, p.y, slack, ms) }
    func inside(_ a: CGPoint, _ b: CGPoint) -> [Int] { SketchPad.shared.inside(a, b, ms) }

    /// key 相同的连着改（打字）只记一步；from 是拖动前的代码，拖动中不记
    @discardableResult func change(_ op: [String: Any], key: String = "", from: String? = nil) -> SketchPad.Edited {
        var op = op
        if op["e"] == nil { op["e"] = chosen }
        op["tie"] = tied ? 1 : 0
        let base = from ?? code, r = SketchPad.shared.edit(base, op, ms)
        if from == nil, r.code != base { if key.isEmpty || key != last { past.append(base); future = [] }; last = key }
        if r.code != code { code = r.code; redraw() }
        if !r.msg.isEmpty { note = r.msg }
        return r
    }
    func settle(_ from: String) { if from != code { past.append(from); future = []; last = "" }; round += 1 }
    /// 拖到一半不算了
    func revert(_ from: String) { if from != code { code = from; redraw() } }
    func undo() { guard let c = past.popLast() else { return }; future.append(code); code = c; last = ""; redraw(); round += 1 }
    func redo() { guard let c = future.popLast() else { return }; past.append(code); code = c; last = ""; redraw(); round += 1 }
    func remove() { change(["t": "del"]); chosen = []; round += 1 }
    func double() { let n = list.parts.count; if let p = one { change(["t": "dup"]); if list.parts.count > n { pick([p.id + 1]) } } }
    func open() { if let p = one, change(["t": "open"]).opened { pick([p.id]) } }
    func add(_ kind: String, _ p: CGPoint) {
        let flat = list.parts.contains { $0.title.contains("坐标轴") } ? "off\n" : ""
        change(["t": "add", "s": flat + SketchPad.shared.fresh(kind, (p.x * 2).rounded() / 2, (p.y * 2).rounded() / 2)]); pick([list.parts.count - 1])
    }
}

struct PartsPane: View {
    let board: PartBoard
    @State private var view = View0()
    @State private var act = Act.none
    /// 放大以后的视野。没有就是整张图摆在正中
    @State private var near: View0?
    @State private var pinch: (from: View0, mid: CGPoint, wide: Double)?
    /// 刚才那一指之前选中的，第二指落下时还回去
    @State private var before: [Int] = []
    @FocusState private var typing: Bool

    /// 画板坐标 → 屏幕：x*s+x0，y0-y*s
    struct View0: Equatable { var s = 1.0, x = 0.0, y = 0.0, size = CGSize.zero }
    enum Act { case none, box(CGPoint, CGPoint), drag(from: String, at: CGPoint, point: Part.Spot?, go: Bool) }

    var body: some View {
        VStack(spacing: 14) {
            canvas.frame(maxWidth: .infinity, maxHeight: .infinity).background(.white).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).padding(.horizontal, 18)
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 0) { key("arrow.uturn.backward", "撤销", !board.past.isEmpty) { board.undo() }; key("arrow.uturn.forward", "重做", !board.future.isEmpty) { board.redo() } }
                        .padding(3).glass(Capsule(), interactive: false).padding(.leading, 28).padding(.bottom, 10)
                }
                .overlay(alignment: .bottomTrailing) {
                    if let near, percent(near) != 100 {
                        Button("\(percent(near))%") { self.near = nil }.font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(Tone.ink).padding(.horizontal, 16).frame(height: 44)
                            .buttonStyle(.plain).glass(Capsule()).padding(.trailing, 28).padding(.bottom, 13).accessibilityLabel("放大到 \(percent(near))%").accessibilityHint("回到整张图")
                    }
                }
            if !board.note.isEmpty { Text(board.note).font(.system(size: 14)).foregroundStyle(Tone.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24) }
            ScrollView { panel.padding(.horizontal, 24).padding(.bottom, 24) }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).frame(maxHeight: 330)
        }
    }
    private func key(_ icon: String, _ name: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Tone.ink).frame(width: 44, height: 44).contentShape(Circle()) }.buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.3).accessibilityLabel(name)
    }

    // MARK: 图
    private func fit(_ size: CGSize) -> View0 {
        let f = board.figure, w = f.box.w, h = f.drop
        guard w > 0 || h > 0 else { return View0(size: size) }
        let s = min(46, (size.width - 48) / (w + 0.2), (size.height - 56) / (h + 0.2))
        return View0(s: s * f.zoom, x: (size.width - w * s) / 2 - f.x0 * s * f.zoom, y: (size.height - h * s) / 2 + f.y1 * s * f.zoom, size: size)
    }
    private func percent(_ v: View0) -> Int { let s = fit(v.size).s; return s > 0 ? Int((v.s / s * 100).rounded()) : 100 }
    /// mid 是两指中间，was 是它原来的位置，from 是原来的视野
    private func zoomed(_ from: View0, _ k: Double, _ mid: CGPoint, _ was: CGPoint) -> View0 {
        let base = fit(from.size), s = max(base.s, min(base.s * 12, from.s * k)), q = s / from.s, f = board.figure, z = max(f.zoom, 0.01)
        var v = View0(s: s, x: mid.x - (was.x - from.x) * q, y: mid.y - (was.y - from.y) * q, size: from.size)
        // 图至少留一角在眼前
        let l = v.x + f.x0 * s, t = v.y - f.y1 * s
        v.x += max(0, 70 - (l + f.box.w * s / z)) - max(0, l - (v.size.width - 70)); v.y += max(0, 70 - (t + f.drop * s / z)) - max(0, t - (v.size.height - 70))
        return v
    }
    private func two(_ a: CGPoint, _ b: CGPoint, _ v: View0) {
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), wide = max(20, hypot(a.x - b.x, a.y - b.y))
        guard let p = pinch else {
            // 第二指落下来就是要缩放，刚才那一下不算
            if case .drag(let from, _, _, true) = act { board.revert(from) }
            if case .none = act {} else if board.chosen != before { board.pick(before) }
            act = .none; pinch = (v, mid, wide); return
        }
        near = zoomed(p.from, wide / p.wide, mid, p.mid)
    }
    private var canvas: some View {
        GeometryReader { geo in
            let _ = board.code
            let v = { if case .drag = act { return view }; return near ?? fit(geo.size) }()
            Canvas { g, _ in
                let f = board.figure, k = v.s / max(f.zoom, 0.01), on = Set(board.chosen), ink = UIColor(hex: board.style.ink).cgColor, thin = k < 14 ? 0.2 : board.style.bold
                guard !f.box.items.isEmpty else { return }
                g.withCGContext { c in
                    c.saveGState()
                    c.translateBy(x: f.x0 * v.s + v.x, y: v.y - f.y1 * v.s + f.drop * k); c.scaleBy(x: k, y: k)
                    var s = CGSurface(c, ink: ink)
                    Ink.draw(f.box, on: &s, bold: thin)
                    // 盖一层白纱压淡，线条交叉的地方才不会发黑
                    if !on.isEmpty { c.setFillColor(CGColor(gray: 1, alpha: 0.6)); c.fill(CGRect(x: -500, y: -500, width: 1000, height: 1000)); c.setFillColor(ink) }
                    let picked = f.box.items.indices.filter { $0 < f.owner.count && on.contains(f.owner[$0]) }.map { f.box.items[$0] }
                    if !picked.isEmpty {
                        for (w, gray) in [(6.2, 0.04), (4.9, 1.0)] { c.setStrokeColor(CGColor(gray: gray, alpha: 1)); c.setFillColor(CGColor(gray: gray, alpha: 1)); for i in picked { Ink.halo(i, on: &s, width: 2 * w / k) } }
                        c.setStrokeColor(ink); c.setFillColor(ink); for i in picked { Ink.draw(i, on: &s, bold: thin) }
                    }
                    c.restoreGState()
                    if let p = board.one, p.pts.count > 1, !p.loop {
                        for q in p.pts { let r = CGRect(x: q.x * v.s + v.x - 7, y: v.y - q.y * v.s - 7, width: 14, height: 14); c.setFillColor(CGColor(gray: 1, alpha: 1)); c.setStrokeColor(CGColor(gray: 0.04, alpha: 1)); c.setLineWidth(2); c.fillEllipse(in: r); c.strokeEllipse(in: r) }
                    }
                    if case .box(let a, let b) = act, a != b { let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)); c.setFillColor(CGColor(gray: 0, alpha: 0.07)); c.fill(r); c.setStrokeColor(CGColor(gray: 0.04, alpha: 1)); c.setLineWidth(1.2); c.stroke(r) }
                }
            }
            .overlay(Fingers { e in
                switch e {
                case .one(let a, let b): moved(Reach(startLocation: a, location: b), v)
                case .up(let a, let b): ended(Reach(startLocation: a, location: b), v)
                case .two(let a, let b): two(a, b, v)
                case .lift: pinch = nil
                case .done: pinch = nil; if let n = near, n.s <= fit(n.size).s * 1.02 { near = nil }
                }
            })
            .accessibilityElement().accessibilityLabel("图").accessibilityValue("选中 \(Set(board.parts.map(\.grp)).count) 部件 \(board.list.parts.count) 缩放 \(near.map(percent) ?? 100)")
        }
    }
    private func spot(_ p: CGPoint, _ v: View0) -> CGPoint { CGPoint(x: (p.x - v.x) / v.s, y: (v.y - p.y) / v.s) }
    private struct Reach { let startLocation: CGPoint, location: CGPoint }
    private func moved(_ e: Reach, _ v: View0) {
        let far = hypot(e.location.x - e.startLocation.x, e.location.y - e.startLocation.y)
        switch act {
        case .none:
            typing = false; before = board.chosen
            let p = spot(e.startLocation, v), m = 20 / v.s
            view = v
            if let o = board.one, o.pts.count > 1, !o.loop, let q = o.pts.min(by: { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) }), hypot(q.x - p.x, q.y - p.y) < m * 1.2 { act = .drag(from: board.code, at: p, point: q, go: false); return }
            guard let h = board.at(p, slack: m) else { act = .box(e.startLocation, e.location); return }
            if !board.chosen.contains(h) { board.pick([h]) }
            act = .drag(from: board.code, at: p, point: nil, go: false)
        case .box(let a, _): act = .box(a, e.location)
        case .drag(let from, let a, let q, let go):
            if !go, far < 5 { return }
            if !go { act = .drag(from: from, at: a, point: q, go: true) }
            drag(e, v, from, a, q)
        }
    }
    private func drag(_ e: Reach, _ v: View0, _ from: String, _ a: CGPoint, _ q: Part.Spot?) {
        let b = spot(e.location, v), dx = b.x - a.x, dy = b.y - a.y
        func snap(_ d: Double, _ o: Double?) -> Double { o.map { (($0 + d) * 10).rounded() / 10 - $0 } ?? (d * 10).rounded() / 10 }
        if let q { board.change(["t": "pt", "k": q.k, "d": [snap(dx, q.x), snap(dy, q.y)]], from: from) } else { board.change(["t": "move", "d": [snap(dx, nil), snap(dy, nil)], "at": [a.x, a.y]], from: from) }
    }
    private func ended(_ e: Reach, _ v: View0) {
        let a = act; act = .none
        switch a {
        case .none: return
        case .box(let p, let q): board.pick(hypot(p.x - q.x, p.y - q.y) > 8 ? board.inside(spot(p, v), spot(q, v)) : [])
        case .drag(let from, let p, let q, let go): if go { drag(e, v, from, p, q); board.settle(from) }
        }
    }

    // MARK: 属性
    @ViewBuilder private var panel: some View {
        let P = board.parts, p = board.one
        VStack(alignment: .leading, spacing: 14) {
            if P.isEmpty {
                Text("点图里的部件").font(.system(size: 20, weight: .semibold))
                Text("点中后可以拖动、改字、改大小。改的是图的代码，整张图会重新画，斜线也会跟着让开或补上。").font(.system(size: 15)).foregroundStyle(Tone.quiet)
                if board.list.kind == "code" {
                    Text("加一个").font(.system(size: 15)).foregroundStyle(Tone.quiet)
                    HStack(spacing: 8) { ForEach([("框", "box"), ("圆", "circle"), ("线", "line"), ("箭头", "arrow"), ("字", "text")], id: \.1) { n, k in pill(n) { board.add(k, middle) } } }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(p?.title ?? "选中 \(Set(P.map(\.grp)).count) 个部件").font(.system(size: 20, weight: .semibold))
                    if let p, p.loop { Text("循环画的 \(P.count) 个").font(.system(size: 14)).foregroundStyle(Tone.quiet) }
                }
                if let p, !p.why.isEmpty { Text(p.why).font(.system(size: 15)).foregroundStyle(Tone.quiet) }
                if let p { ForEach(p.fields, id: \.k) { f in row(f.label) { FieldBox(start: f.v, number: f.t == "num") { v in board.change(["t": "set", "k": f.k, "v": v, "e": [p.id]], key: "\(p.id)\(f.k)") }.focused($typing).accessibilityLabel(f.label) } }.id("\(p.id)-\(board.round)") }
                if let F = p?.flags ?? (P.allSatisfy { $0.flags != nil } ? P.first?.flags : nil) {
                    if let d = F.dash { choose("线", ["实线": "", "虚线": "dash", "点线": "dot"], ["实线", "虚线", "点线"], d) { flag("dash", $0.isEmpty ? 0 : $0) } }
                    if let t = F.thick { choose("粗细", ["细": -1, "中": 0, "粗": 1], ["细", "中", "粗"], t) { flag("thick", $0) } }
                    if let c = F.col {
                        row("颜色") { HStack(spacing: 6) { ForEach([("", "黑"), ("#c8322b", "红"), ("#2456c4", "蓝"), ("#1f8a4c", "绿")], id: \.0) { h, n in
                            Button { flag("col", h) } label: { Circle().fill(Color(uiColor: UIColor(hex: h.isEmpty ? board.style.ink : String(h.dropFirst())))).frame(width: 22, height: 22).padding(6).overlay(Circle().stroke(Tone.ink, lineWidth: c == h ? 2 : 0)).frame(width: 40, height: 44) }.buttonStyle(.plain).accessibilityLabel(n).accessibilityAddTraits(c == h ? .isSelected : [])
                        } } }
                    }
                    if p?.shape == true, let f = F.fill { choose("斜线", ["没有": false, "涂上": true], ["没有", "涂上"], f) { flag("fill", $0) } }
                    if let a = F.arrow { choose("箭头", ["没有": "", "→": "->", "↔": "<->"], ["没有", "→", "↔"], a == "--" ? "" : a) { flag("arrow", $0) } }
                }
                if board.list.kind != "flow", !P.allSatisfy({ !$0.why.isEmpty }) { Toggle("连着的线和字一起动", isOn: Binding(get: { board.tied }, set: { board.tied = $0 })).font(.system(size: 15)).tint(Tone.on) }
                HStack(spacing: 8) {
                    if let p, board.list.kind != "flow", !p.loop { pill("复制一个") { board.double() } }
                    if p?.loop == true { pill("拆开单独改") { board.open() } }
                    if P.allSatisfy({ $0.del == 1 }) { pill("删掉") { board.remove() } }
                }
                if let p, let c = p.code {
                    Text("这一条的代码").font(.system(size: 15)).foregroundStyle(Tone.quiet)
                    FieldBox(start: c, number: false, mono: true, live: false) { v in board.change(["t": "line", "v": v, "e": [p.id]]) }.focused($typing).id("\(c)-\(board.round)").accessibilityLabel("这一条的代码")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// 新部件放在眼前的正中
    private var middle: CGPoint { if let n = near { return spot(CGPoint(x: n.size.width / 2, y: n.size.height / 2), n) }; let f = board.figure; return CGPoint(x: f.x0 + f.box.w / max(f.zoom, 0.01) / 2, y: f.y1 - f.drop / max(f.zoom, 0.01) / 2) }
    private func flag(_ k: String, _ v: Any) { board.change(["t": "flag", "k": k, "v": v]) }
    private func row<C: View>(_ n: String, @ViewBuilder _ c: () -> C) -> some View { HStack(spacing: 12) { Text(n).font(.system(size: 15)).frame(width: 66, alignment: .leading); c(); Spacer(minLength: 0) } }
    private func pill(_ n: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Text(n).font(.system(size: 15, weight: .medium)).foregroundStyle(Tone.ink).padding(.horizontal, 16).frame(height: 44).background(Tone.sheet, in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain) }
    private func choose<V: Equatable>(_ n: String, _ m: [String: V], _ order: [String], _ now: V, _ f: @escaping (V) -> Void) -> some View {
        row(n) { HStack(spacing: 6) { ForEach(order, id: \.self) { t in let on = m[t] == now
            Button { f(m[t]!) } label: { Text(t).font(.system(size: 14, weight: .medium)).foregroundStyle(on ? Tone.onSolid : Tone.ink).padding(.horizontal, 15).frame(height: 40).background(on ? Tone.solid : Tone.sheet, in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
        } } }
    }
}

/// 自己记着正在打的字，改一下就告诉外面；live 关掉时按回车才算
private struct FieldBox: View {
    let start: String, number: Bool
    var mono = false, live = true
    let done: (String) -> Void
    @State private var text = ""
    @State private var ready = false
    var body: some View {
        TextField("", text: $text).font(.system(size: mono ? 14 : 16, design: mono ? .monospaced : .default)).keyboardType(number ? .numbersAndPunctuation : .default).autocorrectionDisabled().textInputAutocapitalization(.never)
            .padding(.horizontal, 16).frame(height: 44).background(Tone.sheet, in: Capsule())
            .onAppear { text = start; DispatchQueue.main.async { ready = true } }
            .onChange(of: text) { _, t in if ready, live, !number || Double(t) != nil { done(t) } }
            .onSubmit { if !live { done(text) } }
    }
}

/// 一指选中、拖动，两指缩放、平移。用 UIKit 收触点，外面的下拉和滚动抢不走
private struct Fingers: UIViewRepresentable {
    enum Move { case one(CGPoint, CGPoint), up(CGPoint, CGPoint), two(CGPoint, CGPoint), lift, done }
    let on: (Move) -> Void
    func makeUIView(context: Context) -> Pad { Pad() }
    func updateUIView(_ v: Pad, context: Context) { v.on = on }

    final class Pad: UIView {
        var on: ((Move) -> Void)?
        private var down: [UITouch] = []
        private var start = CGPoint.zero, pinching = false
        override init(frame: CGRect) { super.init(frame: frame); backgroundColor = .clear; isMultipleTouchEnabled = true; addGestureRecognizer(Claim(target: nil, action: nil)) }
        required init?(coder: NSCoder) { fatalError() }
        private func two() { on?(.two(down[0].location(in: self), down[1].location(in: self))) }
        override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) {
            down += t.filter { !down.contains($0) }
            if down.count > 1 { if !pinching || down.count == 2 { pinching = true; two() } } else if !pinching { start = down[0].location(in: self); on?(.one(start, start)) }
        }
        override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) {
            if pinching { if down.count > 1 { two() } } else if let p = down.first { on?(.one(start, p.location(in: self))) }
        }
        private func gone(_ t: Set<UITouch>, _ ok: Bool) {
            let last = down.first?.location(in: self) ?? start; down.removeAll { t.contains($0) }
            if pinching { if down.isEmpty { pinching = false; on?(.done) } else { on?(.lift); if down.count > 1 { two() } } } else if down.isEmpty { on?(.up(start, ok ? last : start)) }
        }
        override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { gone(t, true) }
        override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { gone(t, false) }
    }
}
