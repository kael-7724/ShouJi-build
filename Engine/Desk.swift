import Foundation

/// 改版面时的一张桌子：选中、挪动、写、插文本框、擦、补空位、撤销。界面只管收手势和显示
final class Desk {
    private var base: Manuscript
    let style: Style
    private(set) var edits: Edits
    private(set) var pages: [Page] = []
    private(set) var patches: [Patch] = []
    private(set) var selected = Set<String>()
    private var past: [Edits] = [], future: [Edits] = []
    private let dresser: Dresser
    private var single: [String: [Patch]] = [:]
    /// 点谁加谁
    var multi = false
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// m：排好、还没套上改动的稿子
    init(_ m: Manuscript, style: Style, edits: Edits, writer: Writer) { base = m; self.style = style; self.edits = edits; laid = (edits.lift, edits.hold); dresser = Dresser(writer); refresh() }
    private var laid: (Set<String>, Set<Int>)
    private func refresh() {
        if laid.0 != edits.lift || laid.1 != edits.hold { dresser.writer.style = style; base = dresser.writer.compose(edits.text, edits); laid = (edits.lift, edits.hold) }
        pages = dresser.dress(base.pages, edits, style, taken: base.taken); patches = dresser.patches(pages, style); single = [:]
    }
    private func remember() { past.append(edits); if past.count > 80 { past.removeFirst() }; future = [] }
    func undo() { guard let e = past.popLast() else { return }; future.append(edits); edits = e; selected = []; gap = nil; refresh() }
    func redo() { guard let e = future.popLast() else { return }; past.append(edits); edits = e; selected = []; gap = nil; refresh() }

    // MARK: 选中
    struct Frame { var page: Int; var x0, y0, x1, y1: Double; func has(_ x: Double, _ y: Double, _ o: Double = 0) -> Bool { x > x0 - o && x < x1 + o && y > y0 - o && y < y1 + o } }
    private func singles(_ b: Patch) -> [Patch] { if let s = single[b.id] { return s }; let s = dresser.singles(b, pages, style); single[b.id] = s; return s }
    var chosen: [Patch] {
        var o = patches.filter { selected.contains($0.id) }
        let got = Set(o.map(\.id)), up = Set(selected.subtracting(got).compactMap(Edits.whole))
        if !up.isEmpty { for b in patches where up.contains(b.id) { o += singles(b).filter { selected.contains($0.id) } } }
        return o
    }
    private static func frame(_ c: [Patch]) -> Frame? {
        guard let f = c.first else { return nil }
        return Frame(page: f.page, x0: c.map(\.x0).min()!, y0: c.map(\.y0).min()!, x1: c.map(\.x1).max()!, y1: c.map(\.y1).max()!)
    }
    var frame: Frame? { Self.frame(chosen) }
    var figureRow: Int? { let c = chosen; return c.count == 1 && c[0].f == "fig" ? c[0].row : nil }
    var note: Int? { let c = chosen; return c.count == 1 ? c[0].note : nil }
    private func kids(_ id: String) -> [String] { (Array(edits.pin.keys) + Array(edits.cut.keys)).filter { Edits.whole($0) == id } }
    var touched: Bool { chosen.contains { $0.own && (edits.pin[$0.id] != nil || edits.cut[$0.id] != nil || !kids($0.id).isEmpty) } }
    func clear() { selected = []; multi = false }

    /// 点到这一块的笔画有多远。落在字框里就算碰到
    private func far(_ b: Patch, _ x: Double, _ y: Double) -> Double {
        let l = pages[b.page].lines[b.at], e = style.size * l.scale, c = cos(l.slope), s = sin(l.slope), dx = x - l.x, dy = y - l.y, u = (dx * c + dy * s) / e, v = (-dx * s + dy * c) / e
        var m = 1e9
        for i in l.box.items[b.start..<min(l.box.items.count, b.start + b.count)] {
            guard case .pen(let P, let ddx) = i.mark else { if let q = Dresser.bounds(i) { m = min(m, hypot(max(q[0] - u, 0, u - q[2]), max(q[1] - v, 0, v - q[3])) * e) }; continue }
            let a = (u - i.x) / i.s, w = (v - i.y - Dresser.swing(l, i.x, style.mess)) / i.s, cr = cos(i.r), sr = sin(i.r), q = (-a * sr + w * cr) / i.z, p = ((a * cr + w * sr) / i.z + i.shear * q) / i.aspect - ddx, f = i.s * i.z * e
            for o in P { for L in o.lines where L.count > 1 { for k in 1..<L.count {
                let x0 = Double(L[k - 1].x), y0 = Double(L[k - 1].y), X = Double(L[k].x) - x0, Y = Double(L[k].y) - y0, n = X * X + Y * Y, t = n > 0 ? max(0, min(1, ((p - x0) * X + (q - y0) * Y) / n)) : 0
                m = min(m, hypot(p - x0 - X * t, q - y0 - Y * t) * f)
            } } }
        }
        let inside = x >= b.x0 - 2 && x <= b.x1 + 2 && y >= b.y0 - 2 && y <= b.y1 + 2
        return inside && b.ink == nil ? min(m, 2.5) : m
    }
    func hit(_ page: Int, _ x: Double, _ y: Double, slack: Double) -> Patch? {
        var best: Patch?, a = 1e18
        for b in patches where b.page == page && x > b.x0 - slack && x < b.x1 + slack && y > b.y0 - slack && y < b.y1 + slack {
            let d = far(b, x, y); if d > slack { continue }
            let s = d.rounded() * 1e6 + (b.x1 - b.x0) * (b.y1 - b.y0)
            if s < a { a = s; best = b }
        }
        return best
    }
    private func inner(_ h: Patch, _ x: Double, _ y: Double) -> Patch? {
        var best: Patch?, a = 1e18
        for b in singles(h) {
            let d = max(0, b.x0 - x, x - b.x1), e = max(0, b.y0 - y, y - b.y1)
            if d > 9 || e > 9 { continue }
            let s = (min(far(b, x, y), d + e > 0 ? 1e3 : 6) * 2).rounded() * 1e6 + (b.x1 - b.x0) * (b.y1 - b.y0)
            if s < a { a = s; best = b }
        }
        return best
    }
    /// 从小到大：点着的那一个字 → 整行或整个公式
    private func rungs(_ h: Patch, _ x: Double, _ y: Double) -> [[Patch]] {
        if !h.own || h.f == "fig" { return [[h]] }
        let up = patches.filter { $0.page == h.page && $0.row == h.row && $0.line == h.line && $0.f == h.f }, lo = h.f.isEmpty ? h : inner(h, x, y) ?? h
        return up.count == 1 && up[0].id == lo.id ? [[lo]] : [[lo], up]
    }
    /// 点一下选中正好点着的那个字；再点一下放大到整行、整个公式，再点又回到这个字
    func tap(_ page: Int, _ x: Double, _ y: Double, slack: Double, add: Bool = false) {
        let add = add || multi
        guard let h = hit(page, x, y, slack: slack) else { if !add { selected = [] }; return }
        let R = rungs(h, x, y)
        if !add { let i = R.firstIndex { Set($0.map(\.id)) == selected } ?? -1; selected = Set(R[(i + 1) % R.count].map(\.id)); return }
        if let f = frame, f.page != page { return }
        let U = R[0]
        if selected.contains(h.id), U[0].up != nil { selected.remove(h.id); for c in singles(h) where c.id != U[0].id { selected.insert(c.id) }; return }
        if U.allSatisfy({ selected.contains($0.id) }) { for b in U { selected.remove(b.id) } } else { for b in U { selected.insert(b.id) } }
        gather()
    }
    /// 一段里的字全选上了，就等于选了这一段
    private func gather() {
        for b in patches {
            let C = single[b.id] ?? []
            if C.isEmpty { continue }
            if selected.contains(b.id) { for c in C { selected.remove(c.id) } } else if C.allSatisfy({ selected.contains($0.id) }) { for c in C { selected.remove(c.id) }; selected.insert(b.id) }
        }
    }
    /// 框选：框住谁就是谁，公式里也按单个字算
    func box(_ page: Int, _ X0: Double, _ Y0: Double, _ X1: Double, _ Y1: Double) {
        if !multi || (frame.map { $0.page != page } ?? false) { selected = [] }
        let x0 = min(X0, X1), x1 = max(X0, X1), y0 = min(Y0, Y1), y1 = max(Y0, Y1)
        func got(_ b: Patch) -> Bool {
            let cx = (b.x0 + b.x1) / 2, cy = (b.y0 + b.y1) / 2, w = min(x1, b.x1) - max(x0, b.x0), h = min(y1, b.y1) - max(y0, b.y0)
            return cx > x0 && cx < x1 && cy > y0 && cy < y1 || w > 0 && h > 0 && w * h > 0.5 * (b.x1 - b.x0) * (b.y1 - b.y0)
        }
        var n = 0
        for b in patches where b.page == page && b.f != "fig" && b.x1 > x0 && b.x0 < x1 && b.y1 > y0 && b.y0 < y1 {
            let C = singles(b), I = C.filter(got)
            if C.isEmpty ? got(b) : I.count == C.count { selected.insert(b.id); n += 1 } else { for c in I { selected.insert(c.id); n += 1 } }
        }
        for b in patches where b.page == page && b.f == "fig" { if got(b) || n == 0 && x0 > b.x0 - 4 && x1 < b.x1 + 4 && y0 > b.y0 - 4 && y1 < b.y1 + 4 { selected.insert(b.id); n += 1 } }
        // 框得太小，没有框全任何东西：取框里最近的那一个
        if n == 0 { let x = (x0 + x1) / 2, y = (y0 + y1) / 2; if let h = hit(page, x, y, slack: max(4, hypot(x1 - x0, y1 - y0) / 2)) { for b in rungs(h, x, y)[0] { selected.insert(b.id) } } }
        gather()
    }
    /// 选中的笔画，画高亮用
    var strokes: [PlacedLine] {
        chosen.map { b in
            var l = pages[b.page].lines[b.at]
            let o = l
            l.box.items = l.box.items[b.start..<min(l.box.items.count, b.start + b.count)].map { var i = $0; i.y += Dresser.swing(o, i.x, style.mess); return i }
            l.still = true
            return l
        }
    }

    // MARK: 挪动
    private var grabbed: (from: [String], at: Frame)?
    /// 开始拖：还留在行里的先单独拿出来
    func grab() {
        guard let f = frame else { return }
        grabbed = (holes.filter { edits.pin[$0] == nil }, f); gap = nil; remember()
        for b in chosen where b.own && !b.loose { edits.pin[b.id] = pin(b, b.ox, b.oy) }
        refresh()
    }
    func ungrab() { if grabbed != nil, let e = past.popLast() { edits = e; grabbed = nil; refresh() } }
    var carried: [PlacedLine] { guard let f = frame else { return [] }; return pages[f.page].lines.filter { $0.id.map(selected.contains) ?? false } }
    func without(_ page: Int) -> Page { Page(lines: pages[page].lines.filter { !($0.id.map(selected.contains) ?? false) }) }
    private func r2(_ v: Double) -> Double { (v * 100).rounded() / 100 }
    private func pin(_ b: Patch, _ x: Double, _ y: Double, _ s: Double = 1) -> Edits.Pin {
        let Y = y + Double(b.page) * Page.height, old = edits.pin[b.id], r = edits.lift.contains(Edits.whole(b.id) ?? b.id) ? near(Y) : old?.r, o = dresser.origin(r ?? b.row)
        return .init(x: r2(x - o.x), y: r2(Y - Double(o.page) * Page.height - o.y), k: b.k * s / (style.size / Dresser.unit), sl: b.sl, w: old?.w ?? b.w, r: r)
    }
    func move(_ dx: Double, _ dy: Double, scale s: Double = 1, to page: Int? = nil) {
        if grabbed == nil { grab() }
        guard let f = frame, let g = grabbed else { return }
        grabbed = nil
        let dp = Double((page ?? f.page) - f.page) * Page.height
        func at(_ x: Double, _ y: Double) -> (Double, Double) { (f.x0 + (x - f.x0) * s + dx, f.y0 + (y - f.y0) * s + dy + dp) }
        for b in chosen {
            if let i = b.ink {
                edits.ink[i].w *= s.squareRoot()
                edits.ink[i].q = edits.ink[i].q.map { let p = at($0[0] + b.ox, $0[1] + b.oy); return [r2(p.0 - b.ox), r2(p.1 - b.oy), $0[2]] }
            } else if let i = b.note {
                let p = at(b.ox, b.oy), Y = p.1 + Double(b.page) * Page.height, r = near(Y), o = dresser.origin(r)
                edits.box[i].r = r; edits.box[i].x = r2(p.0 - o.x); edits.box[i].y = r2(Y - Double(o.page) * Page.height - o.y); edits.box[i].k *= s
            } else { let p = at(b.ox, b.oy); edits.pin[b.id] = pin(b, p.0, p.1, s) }
        }
        refresh()
        let w = g.at, X = max(0, min(w.x1, w.x1 + dx) - max(w.x0, w.x0 + dx)), Y = max(0, min(w.y1, w.y1 + dy) - max(w.y0, w.y0 + dy))
        if dp != 0 || s == 1 && X * Y < 0.5 * (w.x1 - w.x0) * (w.y1 - w.y0) { offer(g.from, f.page, w) }
    }
    func remove() {
        guard !selected.isEmpty, let f = frame else { return }
        remember()
        let c = chosen, ink = Set(c.compactMap(\.ink)), box = Set(c.compactMap(\.note)), ids = holes, still = ids.allSatisfy { edits.pin[$0] == nil }
        for b in c where b.own { edits.cut[b.id] = [[0, 0, 1e4]] }
        edits.ink = edits.ink.enumerated().filter { !ink.contains($0.offset) }.map(\.element)
        edits.box = edits.box.enumerated().filter { !box.contains($0.offset) }.map(\.element)
        selected = []; refresh()
        let at = ids.first.flatMap(home)
        offer(ids, at?.page ?? f.page, still ? f : at ?? f)
    }
    func restore() {
        remember()
        for b in chosen where b.own { for k in kids(b.id) + [b.id] { edits.pin[k] = nil; edits.cut[k] = nil }; edits.lift.remove(b.id) }
        if edits.lift.isEmpty { edits.hold = [] }
        gap = nil; refresh()
    }
    func restoreAll() { remember(); edits = Edits(text: edits.text); selected = []; gap = nil; refresh() }

    // MARK: 补空位
    /// 内容挪走或删掉后，问一句后面的要不要补上来；一页搬空了，问要不要删掉这一页
    struct Gap { var title, yes, no: String; var page: Int; var at: Frame; fileprivate var ids: [String] }
    private(set) var gap: Gap?
    func keep() { gap = nil }
    private var holes: [String] { chosen.filter { $0.own && !$0.tiny && !edits.lift.contains($0.id) }.map(\.id) }
    private var tokens: [(id: String, row: Int, page: Int)] { base.pages.enumerated().flatMap { i, p in p.lines.flatMap { l in l.chunks.map { ("\(l.index):\($0.key)", l.index, i) } } } }
    /// 原来在哪
    private func home(_ id: String) -> Frame? {
        for (i, p) in base.pages.enumerated() { for l in p.lines { for g in l.chunks where "\(l.index):\(g.key)" == id {
            let e = style.size * l.scale; return Frame(page: i, x0: l.x + g.x * e, y0: l.y - g.a * e, x1: l.x + (g.x + g.w) * e, y1: l.y + g.d * e)
        } } }
        return nil
    }
    private func offer(_ ids: [String], _ p: Int, _ f: Frame) {
        let T = tokens, here = T.filter { $0.page == p }.map(\.id)
        gap = nil
        if !here.isEmpty, pages.count > 1, p < pages.count, !patches.contains(where: { $0.page == p }) {
            let m = style.margin
            gap = Gap(title: "第 \(p + 1) 页空了，删掉这一页吗？", yes: "删掉这页", no: "留着", page: p, at: Frame(page: p, x0: m, y0: m, x1: Page.width - m, y1: Page.height - m), ids: here)
        } else if let n = T.lastIndex(where: { ids.contains($0.id) }), T[(n + 1)...].contains(where: { edits.cut[$0.id]?.first?.last ?? 0 < 1e4 }) {
            gap = Gap(title: "后面的内容补上来吗？", yes: "补上", no: "留着空位", page: p, at: f, ids: ids)
        }
    }
    /// 选中的东西挪走后还空着：可以现在补
    var fillable: Bool { let h = holes; guard gap == nil, !h.isEmpty, h.allSatisfy({ edits.pin[$0] != nil }) else { return false }; let T = tokens; guard let n = T.lastIndex(where: { h.contains($0.id) }) else { return false }; return n < T.count - 1 }
    func fillSelected() { let h = holes; guard let a = h.first.flatMap(home) else { return }; selected = []; fill(h, a.page) }
    func fill() { guard let g = gap else { return }; gap = nil; fill(g.ids, g.page) }
    /// 离这个高度最近的一行，先找同一页的
    private func near(_ Y: Double, not gone: Set<Int> = []) -> Int {
        let H = Page.height
        var r = -1, best = 1e18
        for (i, o) in dresser.origins where !gone.contains(i) {
            let d = abs(Double(o.page) * H + o.y - 8 - Y) + (o.page == Int((Y / H).rounded(.down)) ? 0 : H)
            if d < best || d == best && i < r { best = d; r = i }
        }
        return max(0, r)
    }
    private func fill(_ ids: [String], _ p: Int) {
        let T = tokens, I = Set(ids), H = Page.height, O = dresser.origins
        var count: [Int: (Int, Int)] = [:]
        for t in T { count[t.row, default: (0, 0)].0 += 1; if I.contains(t.id) { count[t.row]!.1 += 1 } }
        let gone = Set(count.filter { $0.value.0 == $0.value.1 }.keys), next = O.filter { $0.value.page >= p && !gone.contains($0.key) }.keys.min()
        remember()
        // 拿走的、还有跟着这几行走的，都改成跟着留下来的行，位置不变
        func prev(_ r: Int) -> Int { var r = r - 1; while r >= 0 { if O[r] != nil, !gone.contains(r) { return r }; r -= 1 }; return -1 }
        func shift(_ a: Int, _ b: Int) -> (Double, Double) { let u = dresser.origin(a), v = dresser.origin(b); return (u.x - v.x, Double(u.page - v.page) * H + u.y - v.y) }
        for (k, v) in edits.pin {
            let row = Int(k.prefix { $0 != ":" }) ?? 0, r0 = v.r ?? row, mine = I.contains(Edits.whole(k) ?? k)
            if !mine, !gone.contains(r0) { continue }
            let o = dresser.origin(r0), r = mine ? near(Double(o.page) * H + o.y + v.y, not: gone) : prev(r0), d = shift(r0, r)
            edits.pin[k]!.x = r2(v.x + d.0); edits.pin[k]!.y = r2(v.y + d.1); edits.pin[k]!.r = r
        }
        for i in edits.ink.indices where gone.contains(edits.ink[i].r) { let r = prev(edits.ink[i].r), d = shift(edits.ink[i].r, r); edits.ink[i].r = r; edits.ink[i].q = edits.ink[i].q.map { [r2($0[0] + d.0), r2($0[1] + d.1), $0[2]] } }
        for i in edits.box.indices where gone.contains(edits.box[i].r) { let r = prev(edits.box[i].r), d = shift(edits.box[i].r, r); edits.box[i].r = r; edits.box[i].x = r2(edits.box[i].x + d.0); edits.box[i].y = r2(edits.box[i].y + d.1) }
        edits.lift.formUnion(ids); selected = []
        refresh()
        // 后面的内容只补到这一页的开头，别跑到前一页去压住刚挪过去的东西
        if let n = next, let o = dresser.origins[n], o.page < p { edits.hold.insert(n); refresh() }
    }

    // MARK: 写
    func write(_ page: Int, _ p: [InkPoint], width: Double, color: String) {
        guard !p.isEmpty else { return }
        let r = near(p.map(\.y).reduce(0, +) / Double(p.count) + Double(page) * Page.height), o = dresser.origin(r), dy = Double(page - o.page) * Page.height - o.y
        remember()
        edits.ink.append(.init(r: r, q: p.map { [r2($0.x - o.x), r2($0.y + dy), ($0.w * 1000).rounded() / 1000] }, w: width, c: color))
        refresh()
    }
    /// 正在写、还没抬笔的那一笔
    func preview(_ p: [InkPoint], width: Double, color: String) -> Box {
        let u = Dresser.unit, q = p.map { InkPoint(x: $0.x / u, y: $0.y / u, w: $0.w * width) }
        return Box(items: [Item(tint: color, mark: .pen(dresser.writer.build([dresser.writer.brush(q, start: false, end: false, real: true)], steps: 40).polys, dx: 0))])
    }

    // MARK: 文本框
    private var beforeNote: Edits?
    /// 在这里开一个新的，返回编号
    func addNote(_ page: Int, _ x: Double, _ y: Double, scale k: Double, color: String) -> Int {
        let e = style.size * k, Y = y + e * 0.33 + Double(page) * Page.height, r = near(Y), o = dresser.origin(r)
        beforeNote = edits; gap = nil; selected = []
        edits.box.append(.init(r: r, x: r2(x - o.x), y: r2(Y - Double(o.page) * Page.height - o.y), k: k, w: (max(3, (Page.width - style.margin * 0.6 - x) / (e * style.size / Dresser.unit)) * 10).rounded() / 10, c: color, t: "", n: Int.random(in: 1...2_000_000_000)))
        refresh()
        return edits.box.count - 1
    }
    func openNote(_ i: Int) { if beforeNote == nil { beforeNote = edits }; gap = nil; selected = [] }
    func setNote(_ i: Int, _ t: String) { guard edits.box.indices.contains(i) else { return }; edits.box[i].t = t; refresh() }
    func closeNote(_ i: Int) {
        guard let b = beforeNote, edits.box.indices.contains(i) else { return }
        beforeNote = nil
        if edits.box[i].t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { edits.box.remove(at: i) } else { selected = ["b:\(i)"] }
        if edits != b { past.append(b); future = [] }
        refresh()
    }
    func noteFrame(_ i: Int) -> Frame? { patches.first { $0.note == i }.map { Frame(page: $0.page, x0: $0.x0, y0: $0.y0, x1: $0.x1, y1: $0.y1) } }

    // MARK: 擦
    private var before: Edits?
    func eraseBegan() { before = edits; gap = nil }
    func erase(_ page: Int, _ P: [(Double, Double)], radius R: Double) {
        var ink = edits.ink.map { [$0] }, changed = false
        for b in patches where b.page == page && b.note == nil && P.contains(where: { $0.0 > b.x0 - R - 12 && $0.0 < b.x1 + R + 12 && $0.1 > b.y0 - R - 12 && $0.1 < b.y1 + R + 12 }) {
            if let n = b.ink {
                let o = edits.ink[n], src = o.q.map { InkPoint(x: $0[0], y: $0[1], w: $0[2]) }, K = Dresser.bite(src, P.map { [$0.0 - b.ox, $0.1 - b.oy, R] })
                if K.count == 1, K[0].count == src.count, K[0][0].x == src[0].x, K[0].last!.x == src.last!.x { continue }
                changed = true
                ink[n] = K.filter { q in var l = 0.0; for i in 1..<q.count { l += hypot(q[i].x - q[i - 1].x, q[i].y - q[i - 1].y) }; return l > 0.8 }.map { q in
                    var s = o; s.q = q.map { [$0.x, $0.y, $0.w] }
                    s.e = [q[0].x == src[0].x && q[0].y == src[0].y && o.e[0], q.last!.x == src.last!.x && q.last!.y == src.last!.y && o.e[1]]
                    return s
                }
            } else {
                let e = style.size * b.k, c = cos(b.sl), s = sin(b.sl)
                edits.cut[b.id, default: []] += P.map { let u = $0.0 - b.ox, v = $0.1 - b.oy; return [(u * c + v * s) / e, (-u * s + v * c) / e, R / e].map { ($0 * 1000).rounded() / 1000 } }
                changed = true
            }
        }
        if changed { edits.ink = ink.flatMap { $0 }; refresh() }
    }
    func eraseCancelled() { if let b = before { edits = b; refresh() }; before = nil }
    func eraseEnded() { if let b = before, b != edits { past.append(b); future = [] }; before = nil }
}
