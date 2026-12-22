import Foundation

/// 版面上的改动：挪动、擦掉、直接写。都记在“第几行第几块”上，原文改了别处也不会错位
struct Edits: Codable, Equatable {
    /// 挪到哪：从这一行的开头算起，所以前面加字它会跟着往下走。k 是字号 29 时的大小
    struct Pin: Codable, Equatable { var x, y, k, sl, w: Double; /** 改跟哪一行（原来那行已经被补上了） */ var r: Int? = nil }
    /// 直接写在纸上的一笔，跟着离它最近的那一行 r
    struct Stroke: Codable, Hashable { var r: Int; var q: [[Double]]; var w = 1.0; var c = ""; var e = [true, true] }
    /// 文本框：用当前的字迹写，自己换行。w 是最宽几个字，n 是随机种子
    struct Note: Codable, Hashable { var r: Int; var x, y: Double; var k = 1.0; var w = 12.0; var c = ""; var t = ""; var n = 1 }
    var pin: [String: Pin] = [:]
    /// 擦掉的圆点 [x,y,半径]，是这一块自己的坐标
    var cut: [String: [[Double]]] = [:]
    var ink: [Stroke] = []
    var box: [Note] = []
    /// 拿走以后要补上空位的块：排版时跳过它们；hold 这些行另起一页
    var lift = Set<String>(), hold = Set<Int>()
    var text = ""
    var isEmpty: Bool { pin.isEmpty && cut.isEmpty && ink.isEmpty && box.isEmpty && lift.isEmpty }
    var sign: Int {
        var h = Hasher()
        for k in pin.keys.sorted() { let p = pin[k]!; h.combine(k); h.combine(p.x); h.combine(p.y); h.combine(p.k) }
        for k in cut.keys.sorted() { h.combine(k); h.combine(cut[k]!.count) }
        h.combine(ink); h.combine(box); h.combine(lift); h.combine(hold)
        return h.finalize()
    }
    init(text: String = "") { self.text = text }
    // 以后加东西时旧文稿也能读
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pin = try c.decodeIfPresent([String: Pin].self, forKey: .pin) ?? [:]; cut = try c.decodeIfPresent([String: [[Double]]].self, forKey: .cut) ?? [:]
        ink = try c.decodeIfPresent([Stroke].self, forKey: .ink) ?? []; box = try c.decodeIfPresent([Note].self, forKey: .box) ?? []
        lift = try c.decodeIfPresent(Set<String>.self, forKey: .lift) ?? []; hold = try c.decodeIfPresent(Set<Int>.self, forKey: .hold) ?? []
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
    }
    /// 编号是 行:块:段；段到了 1000 以上是里面的单个字：(段+1)*1000+第几个。这里取它所在的整段
    static func whole(_ id: String) -> String? {
        guard let i = id.lastIndex(of: ":"), let u = Int(id[id.index(after: i)...]), u >= 1000 else { return nil }
        return "\(id[...i])\(u / 1000 - 1)"
    }

    /// 原文改了：对出前后没变的部分，标记跟着走；写的内容没了，标记也就没了
    mutating func follow(_ t: String) {
        if text == t { return }
        defer { text = t }
        if isEmpty { return }
        let A = Writer.rows(text).map(\.text), B = Writer.rows(t).map(\.text)
        func same(_ x: [String], _ y: [String]) -> (Int, Int) {
            var i = 0, j = 0
            while i < x.count, i < y.count, x[i] == y[i] { i += 1 }
            while j < x.count - i, j < y.count - i, x[x.count - 1 - j] == y[y.count - 1 - j] { j += 1 }
            return (i, j)
        }
        let (h, e) = same(A, B)
        var memo: [Int: (Int, Int, Int, Int)] = [:]
        func go(_ k: String) -> String? {
            let n = k.split(separator: ":").compactMap { Int($0) }
            guard n.count == 3 else { return nil }
            let r = n[0], l = n[1], u = n[2]
            if r < h { return k }
            if r >= A.count - e { return "\(r + B.count - A.count):\(l):\(u)" }
            if r >= B.count || r >= B.count - e && A.count != B.count { return nil }
            if A[r].hasPrefix("@draw"), B[r].hasPrefix("@draw") { return k }
            let c = memo[r] ?? { let x = Writer.lex(A[r]), y = Writer.lex(B[r]), s = same(x, y); return (x.count, y.count, s.0, s.1) }()
            memo[r] = c
            if l <= c.2 { return k }
            if l > c.0 - c.3 { return "\(r):\(l + c.1 - c.0):\(u)" }
            return nil
        }
        var p: [String: Pin] = [:], q: [String: [[Double]]] = [:]
        for (k, v) in pin { if let n = go(k) { p[n] = v } }
        for (k, v) in cut { if let n = go(k) { q[n] = v } }
        func row(_ r: Int) -> Int { r < h ? r : r >= A.count - e ? r + B.count - A.count : max(0, min(r, B.count - 1)) }
        for (k, v) in p { if let r = v.r { p[k]!.r = row(r) } }
        pin = p; cut = q; lift = Set(lift.compactMap(go)); hold = Set(hold.map(row))
        for i in ink.indices { ink[i].r = row(ink[i].r) }
        for i in box.indices { box[i].r = row(box[i].r) }
    }
}

/// 纸上可以单独选中的一块
struct Patch {
    var id: String
    var page: Int, row: Int
    /// 同一条公式的几块 f 相同；图是 "fig"
    var f: String
    /// 同一行的几块 line 相同
    var line: String
    var x0, y0, x1, y1: Double
    var ox = 0.0, oy = 0.0, k = 1.0, sl = 0.0, w = 0.0
    var ink: Int?, note: Int?
    /// 单独拿出来的（挪过或擦过的）；at 是它在这一页的第几行，start、count 是那一行里的哪些笔画
    var loose = false, at = 0, start = 0, count = 0
    /// 单个字：属于哪一段
    var up: String?
    var own: Bool { ink == nil && note == nil }
    var tiny: Bool { own && Edits.whole(id) != nil }
}

/// 把改动套到排好的页面上
final class Dresser {
    let writer: Writer
    static let unit = 29.0
    init(_ w: Writer) { writer = w }
    private(set) var origins: [Int: (page: Int, x: Double, y: Double)] = [:]
    private var cuts: [String: (sign: Int, dots: [[Double]], box: Box)] = [:]
    private var notes: [Int: (Box, [String])] = [:]
    /// 文本框里用到、还没有真迹的字
    private(set) var missing: [String] = []
    private var inks: [Edits.Stroke: (Box, [Double])] = [:]

    func origin(_ row: Int) -> (page: Int, x: Double, y: Double) {
        var i = row
        while i >= 0 { if let o = origins[i] { return o }; i -= 1 }
        return (0, 0, 0)
    }
    static func swing(_ l: PlacedLine, _ x: Double, _ mess: Double) -> Double { l.still ? 0 : (sin(x * 0.33 + l.phase) * 0.05 + sin(x * 0.13 + l.phase * 2) * 0.07) * mess }

    /// 一段里的每个字，各占哪些笔画、多大地方
    static func pieces(_ items: [Item], _ g: Chunk) -> [Chunk] {
        guard g.f != "fig", let c = g.key.lastIndex(of: ":"), let u = Int(g.key[g.key.index(after: c)...]) else { return [] }
        var o: [(n: Int, i: Int, c: Int, b: [Double])] = []
        for i in g.start..<min(items.count, g.start + g.count) {
            guard items[i].piece >= 0, let b = bounds(items[i]) else { continue }
            if let l = o.last, l.n == items[i].piece { o[o.count - 1].c = i - l.i + 1; o[o.count - 1].b = [min(l.b[0], b[0]), min(l.b[1], b[1]), max(l.b[2], b[2]), max(l.b[3], b[3])] } else { o.append((items[i].piece, i, 1, b)) }
        }
        return o.map { Chunk(key: "\(g.key[...c])\((u + 1) * 1000 + $0.n)", f: g.f, start: $0.i, count: $0.c, x: $0.b[0] - 0.03, w: $0.b[2] - $0.b[0] + 0.06, a: 0.03 - $0.b[1], d: $0.b[3] + 0.03) }
    }
    static func bounds(_ i: Item) -> [Double]? {
        let cr = cos(i.r), sr = sin(i.r)
        var b = [1e9, 1e9, -1e9, -1e9]
        func see(_ x: Double, _ y: Double) {
            let u = (x * i.aspect - i.shear * y) * i.z, v = y * i.z, X = i.x + (u * cr - v * sr) * i.s, Y = i.y + (u * sr + v * cr) * i.s
            b = [min(b[0], X), min(b[1], Y), max(b[2], X), max(b[3], Y)]
        }
        switch i.mark {
        case .pen(let P, let dx): for p in P { for l in p.lines { for v in l { see(Double(v.x) + dx, Double(v.y)) } } }
        case .text: see(0, -0.8); see(0.8, 0.1)
        }
        return b[0] > b[2] ? nil : b
    }

    func dress(_ pages: [Page], _ E: Edits, _ st: Style, taken: [Taken] = []) -> [Page] {
        origins = [:]; missing = []
        for (i, p) in pages.enumerated() { for l in p.lines where l.index >= 0 && origins[l.index] == nil { origins[l.index] = (i, l.x, l.y) } }
        if E.isEmpty { cuts = [:]; inks = [:]; notes = [:]; return pages }
        let H = Page.height
        var out = pages.map { _ in Page() }, late: [(Int, PlacedLine)] = [], usedCut = Set<String>(), usedInk = Set<Edits.Stroke>(), usedNote = Set<Int>()
        var single: [String: Set<String>] = [:]
        for k in Array(E.pin.keys) + Array(E.cut.keys) { if let b = Edits.whole(k) { single[b, default: []].insert(k) } }
        // 一行里动过的几块；拿走了的那些（loose）没有原来的位置，只按 pin 放
        func explode(_ l: PlacedLine, _ pi: Int, loose: Bool) -> [Chunk] {
            var hit: [Chunk] = []
            for g in l.chunks {
                let id = "\(l.index):\(g.key)"
                var skip = Set<Int>()
                if let F = single[id] {
                    for c in Self.pieces(l.box.items, g) where F.contains("\(l.index):\(c.key)") {
                        skip.formUnion(c.start..<(c.start + c.count))
                        if E.pin["\(l.index):\(c.key)"] != nil { place(l, c, [], pi) }
                    }
                } else if E.pin[id] == nil, E.cut[id] == nil { continue }
                hit.append(g)
                if !loose || E.pin[id] != nil { place(l, g, skip, pi) }
            }
            return hit
        }
        func place(_ l: PlacedLine, _ g: Chunk, _ skip: Set<Int>, _ pi: Int) {
            let id = "\(l.index):\(g.key)", dots = E.cut[id] ?? [], e0 = st.size * l.scale
            usedCut.insert(id)
            if dots.first?.last ?? 0 >= 1e4 { return }
            var b: Box, hs = Hasher(); hs.combine(l.sign); hs.combine(l.phase); hs.combine(g.key); hs.combine(skip)
            let base = hs.finalize()
            if let c = cuts[id], c.sign == base, c.dots.count == dots.count, c.dots.last == dots.last { b = c.box } else {
                b = Box(w: g.w, a: g.a, d: g.d, items: (g.start..<(g.start + g.count)).filter { !skip.contains($0) }.map { n in var q = l.box.items[n]; q.y += Self.swing(l, q.x, st.mess); q.x -= g.x; return q })
                // 只是多擦了几下，就接着上次擦
                if let c = cuts[id], c.sign == base, dots.count > c.dots.count, Array(dots.prefix(c.dots.count)) == c.dots { b = c.box; b.items = b.items.compactMap { Self.gnaw($0, Array(dots[c.dots.count...])) } }
                else if !dots.isEmpty { b.items = b.items.compactMap { Self.gnaw($0, dots) } }
                cuts[id] = (base, dots, b)
            }
            var P = pi, x = l.x + g.x * e0 * cos(l.slope), y = l.y + g.x * e0 * sin(l.slope), k = l.scale, sl = l.slope
            if let pin = E.pin[id] {
                let q = pin.w > 0 && g.w > pin.w * 1.12 ? pin.w * 1.12 / g.w : 1, o = origin(pin.r ?? l.index), Y = Double(o.page) * H + o.y + pin.y
                P = max(0, Int((Y / H).rounded(.down))); x = o.x + pin.x; y = Y - Double(P) * H; k = pin.k * q * st.size / Self.unit; sl = pin.sl
            }
            var s = Hasher(); s.combine(base); s.combine(dots.count); s.combine(dots.last); s.combine(k)
            let z = PlacedLine(box: b, x: x, y: y, slope: sl, scale: k, phase: 0, row: -1, sign: s.finalize(), still: true, index: l.index, id: id, f: g.f)
            if P == pi { out[pi].lines.append(z) } else { late.append((P, z)) }
        }
        for (pi, p) in pages.enumerated() {
            for l in p.lines {
                let n = out[pi].lines.count, hit = explode(l, pi, loose: false)
                if hit.isEmpty { out[pi].lines.append(l); continue }
                var gone = Set<Int>()
                for g in hit { gone.formUnion(g.start..<(g.start + g.count)) }
                var rest = l
                rest.box.items = l.box.items.indices.filter { !gone.contains($0) }.map { l.box.items[$0] }
                // 剩下的几块在新的一串笔画里排到第几
                var at = 0, keep: [Int: Int] = [:]
                for i in l.box.items.indices where !gone.contains(i) { keep[i] = at; at += 1 }
                rest.chunks = l.chunks.filter { c in !hit.contains { $0.key == c.key } }.map { var c = $0; c.start = keep[c.start] ?? 0; return c }
                var h = Hasher(); h.combine(l.sign); for g in hit { h.combine(g.key) }
                rest.sign = h.finalize()
                out[pi].lines.insert(rest, at: n)
            }
        }
        for t in taken {
            var h = Hasher(); h.combine(t.row); h.combine(t.chunk.key); h.combine(t.box.w); h.combine(t.box.items.count); h.combine(t.box.items.first?.x); h.combine(st.seed)
            if out.isEmpty { out.append(Page()) }
            _ = explode(PlacedLine(box: t.box, x: 0, y: 0, slope: 0, scale: 1, phase: 0, row: -1, sign: h.finalize(), still: true, index: t.row, chunks: [t.chunk]), 0, loose: true)
        }
        func put(_ P: Int, _ l: PlacedLine) { while out.count <= P { out.append(Page()) }; out[P].lines.append(l) }
        for (P, z) in late { put(P, z) }
        for (i, q) in E.box.enumerated() {
            let (b, lack) = note(q, st), o = origin(q.r), Y = Double(o.page) * H + o.y + q.y, P = max(0, Int((Y / H).rounded(.down)))
            for c in lack where !missing.contains(c) { missing.append(c) }
            usedNote.insert(sign(q, st))
            put(P, PlacedLine(box: b, x: o.x + q.x, y: Y - Double(P) * H, slope: 0, scale: q.k * st.size / Self.unit, phase: 0, row: -1, sign: sign(q, st), still: true, id: "b:\(i)", f: "note", note: i))
        }
        for (i, q) in E.ink.enumerated() {
            let (b, r) = stroke(q), o = origin(q.r), Y = Double(o.page) * H + o.y, P = max(0, Int(((Y + (r[1] + r[3]) / 2) / H).rounded(.down)))
            usedInk.insert(q)
            put(P, PlacedLine(box: b, x: o.x, y: Y - Double(P) * H, slope: 0, scale: Self.unit / st.size, phase: 0, row: -1, sign: q.hashValue, still: true, id: "i:\(i)", f: "ink", ink: i, bounds: r))
        }
        cuts = cuts.filter { usedCut.contains($0.key) }; inks = inks.filter { usedInk.contains($0.key) }; notes = notes.filter { usedNote.contains($0.key) }
        return out
    }
    private func sign(_ q: Edits.Note, _ st: Style) -> Int { var h = Hasher(); h.combine(q.t); h.combine(q.w); h.combine(q.c); h.combine(q.n); h.combine(st.hand); h.combine(st.mess); h.combine(st.tip); h.combine(st.link); h.combine(st.gap); h.combine(st.lead); h.combine(writer.library.version); return h.finalize() }
    private func note(_ q: Edits.Note, _ st: Style) -> (Box, [String]) {
        let k = sign(q, st)
        if let b = notes[k] { return b }
        writer.style = st
        let b = writer.note(q.t, wide: q.w, seed: q.n, tint: q.c)
        notes[k] = b
        return b
    }
    /// 一笔墨迹：跟手写板一样的笔触
    func stroke(_ q: Edits.Stroke) -> (Box, [Double]) {
        if let b = inks[q] { return b }
        let u = Self.unit, p = q.q.map { InkPoint(x: $0[0] / u, y: $0[1] / u, w: $0[2] * q.w) }
        let b = Box(items: [Item(tint: q.c, mark: .pen(writer.build([writer.brush(p, start: q.e[0], end: q.e[1], real: true)], steps: 40).polys, dx: 0))])
        let xs = q.q.map { $0[0] }, ys = q.q.map { $0[1] }, r: [Double] = [xs.min() ?? 0, ys.min() ?? 0, xs.max() ?? 0, ys.max() ?? 0]
        inks[q] = (b, r)
        return (b, r)
    }

    /// 所有能选中的块在纸上的位置
    func patches(_ pages: [Page], _ st: Style) -> [Patch] {
        var o: [Patch] = []
        for (pi, p) in pages.enumerated() {
            for (li, l) in p.lines.enumerated() {
                let e = st.size * l.scale
                if let i = l.note { o.append(Patch(id: "b:\(i)", page: pi, row: -1, f: "note", line: "b\(i)", x0: l.x, y0: l.y - l.box.a * e, x1: l.x + l.box.w * e, y1: l.y + l.box.d * e, ox: l.x, oy: l.y, k: l.scale, w: l.box.w, note: i, loose: true, at: li, count: l.box.items.count)); continue }
                if let i = l.ink { let b = l.bounds; o.append(Patch(id: "i:\(i)", page: pi, row: -1, f: "ink", line: "i\(i)", x0: l.x + b[0], y0: l.y + b[1], x1: l.x + b[2], y1: l.y + b[3], ox: l.x, oy: l.y, k: l.scale, ink: i, loose: true, at: li, count: l.box.items.count)); continue }
                if let id = l.id { o.append(Patch(id: id, page: pi, row: l.index, f: l.f, line: "p\(l.index)", x0: l.x, y0: l.y - l.box.a * e, x1: l.x + l.box.w * e, y1: l.y + l.box.d * e, ox: l.x, oy: l.y, k: l.scale, sl: l.slope, w: l.box.w, loose: true, at: li, count: l.box.items.count)); continue }
                for g in l.chunks {
                    let x = l.x + g.x * e * cos(l.slope), y = l.y + g.x * e * sin(l.slope), s = Self.swing(l, g.x, st.mess) * e
                    o.append(Patch(id: "\(l.index):\(g.key)", page: pi, row: l.index, f: g.f, line: "\(pi)/\(li)", x0: x, y0: y + s - g.a * e, x1: x + g.w * e, y1: y + s + g.d * e, ox: x, oy: y, k: l.scale, sl: l.slope, w: g.w, at: li, start: g.start, count: g.count))
                }
            }
        }
        return o
    }
    /// 一段里的每个字在纸上的位置
    func singles(_ b: Patch, _ pages: [Page], _ st: Style) -> [Patch] {
        guard b.own, b.f != "fig", !b.tiny, let c = b.id.firstIndex(of: ":") else { return [] }
        let l = pages[b.page].lines[b.at], e = st.size * l.scale
        let P = Self.pieces(l.box.items, Chunk(key: String(b.id[b.id.index(after: c)...]), f: b.f, start: b.start, count: b.count, x: 0, w: 0, a: 0, d: 0))
        return P.count < 2 ? [] : P.map { g in
            let x = l.x + g.x * e * cos(l.slope), y = l.y + g.x * e * sin(l.slope), s = Self.swing(l, g.x, st.mess) * e
            return Patch(id: "\(b.row):\(g.key)", page: b.page, row: b.row, f: b.f, line: b.line, x0: x, y0: y + s - g.a * e, x1: x + g.w * e, y1: y + s + g.d * e, ox: x, oy: y, k: l.scale, sl: l.slope, w: g.w, at: b.at, start: g.start, count: g.count, up: b.id)
        }
    }

    /// 把折线落在圆点里的部分去掉
    static func bite(_ p: [InkPoint], _ C: [[Double]]) -> [[InkPoint]] {
        var o: [[InkPoint]] = [], open = false
        for i in 1..<max(1, p.count) {
            let a = p[i - 1], b = p[i], dx = b.x - a.x, dy = b.y - a.y, A = dx * dx + dy * dy
            var V: [(Double, Double)] = []
            for c in C {
                let fx = a.x - c[0], fy = a.y - c[1], r = c[2]
                if A < 1e-14 { if fx * fx + fy * fy < r * r { V.append((0, 1)) }; continue }
                let B = fx * dx + fy * dy, q = B * B - A * (fx * fx + fy * fy - r * r)
                if q <= 0 { continue }
                let s = q.squareRoot(), t0 = (-B - s) / A, t1 = (-B + s) / A
                if t1 > 0, t0 < 1 { V.append((max(0, t0), min(1, t1))) }
            }
            func P(_ t: Double) -> InkPoint { InkPoint(x: a.x + dx * t, y: a.y + dy * t, w: a.w + (b.w - a.w) * t) }
            var K: [(Double, Double)] = []
            if V.isEmpty { K = [(0, 1)] } else {
                V.sort { $0.0 < $1.0 }
                var at = 0.0
                for (s, e) in V { if s > at + 1e-6 { K.append((at, s)) }; at = max(at, e) }
                if at < 1 - 1e-6 { K.append((at, 1)) }
            }
            if K.isEmpty { open = false; continue }
            for (s, e) in K {
                if !open || s > 0 { o.append([P(s)]); open = true }
                o[o.count - 1].append(P(e))
                if e < 1 { open = false }
            }
        }
        return o
    }
    /// 擦一个字（或一笔线）。圆点是块里的坐标，笔画是字自己的坐标，来回换算
    static func gnaw(_ i: Item, _ C: [[Double]]) -> Item? {
        let cr = cos(i.r), sr = sin(i.r), z = i.z, ax = i.aspect, sh = i.shear, s = i.s
        func T(_ x: Double, _ y: Double) -> (Double, Double) { let u = (x * ax - sh * y) * z, v = y * z; return (i.x + (u * cr - v * sr) * s, i.y + (u * sr + v * cr) * s) }
        func U(_ x: Double, _ y: Double) -> (Double, Double) { let a = (x - i.x) / s, b = (y - i.y) / s, u = (a * cr + b * sr) / z, v = (-a * sr + b * cr) / z; return ((u + sh * v) / ax, v) }
        guard case .pen(let P, let dx) = i.mark else {
            let q = T(0.4, -0.36)
            return C.contains { hypot($0[0] - q.0, $0[1] - q.1) < $0[2] + 0.2 } ? nil : i
        }
        var hit = false
        let n = P.map { p -> Poly in
            var L: [[V2]] = []
            for l in p.lines {
                let a = l.map { v -> InkPoint in let t = T(Double(v.x) + dx, Double(v.y)); return InkPoint(x: t.0, y: t.1, w: 1) }
                let x0 = a.map(\.x).min() ?? 0, x1 = a.map(\.x).max() ?? 0, y0 = a.map(\.y).min() ?? 0, y1 = a.map(\.y).max() ?? 0
                let near = C.filter { $0[0] > x0 - $0[2] && $0[0] < x1 + $0[2] && $0[1] > y0 - $0[2] && $0[1] < y1 + $0[2] }
                if near.isEmpty { L.append(l); continue }
                let b = bite(a, near)
                if b.count == 1, b[0].count == a.count, b[0].first?.x == a.first?.x, b[0].last?.x == a.last?.x { L.append(l); continue }
                hit = true
                for q in b { L.append(q.map { let v = U($0.x, $0.y); return V2(x: Float(v.0 - dx), y: Float(v.1)) }) }
            }
            return Poly(width: p.width, lines: L)
        }
        if !hit { return i }
        var q = i; q.mark = .pen(n, dx: dx)
        return q
    }
}
