import Foundation

/// 一种造出来的字迹：骨架 a（可混入 b）+ 字母 l + 一组参数 + 种子。和网页版用同一套算法和数据
struct Hand: Codable, Hashable {
    var a = "yz", b = "", x = 0.0, l = ""
    var k = 1
    var p: [String: Double] = [:]

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        a = try c.decodeIfPresent(String.self, forKey: .a) ?? "yz"; b = try c.decodeIfPresent(String.self, forKey: .b) ?? ""
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0; l = try c.decodeIfPresent(String.self, forKey: .l) ?? ""
        k = Int(max(1, min(2_147_483_000, try c.decodeIfPresent(Double.self, forKey: .k) ?? 1)))
        p = try c.decodeIfPresent([String: Double].self, forKey: .p) ?? [:]
    }

    struct Knob: Identifiable { let id, name, low, high: String; var oneSided = false }
    static let shapeKnobs: [Knob] = [
        .init(id: "slant", name: "倾斜", low: "往左", high: "往右"), .init(id: "wide", name: "胖瘦", low: "瘦长", high: "扁宽"), .init(id: "grav", name: "重心", low: "偏低", high: "偏高"),
        .init(id: "tight", name: "松紧", low: "收紧", high: "放松"), .init(id: "side", name: "左右", low: "左窄", high: "左宽"), .init(id: "taper", name: "上下", low: "上宽", high: "下宽"),
    ]
    static let strokeKnobs: [Knob] = [
        .init(id: "rise", name: "横画", low: "下垂", high: "上扬"), .init(id: "lean", name: "竖画", low: "内收", high: "外撇"), .init(id: "sweep", name: "撇捺", low: "收短", high: "放长"),
        .init(id: "hook", name: "钩", low: "藏住", high: "挑大"), .init(id: "bend", name: "弯直", low: "挺直", high: "弯软"), .init(id: "round", name: "转折", low: "方硬", high: "圆润"),
    ]
    static let selfKnobs: [Knob] = [.init(id: "quirk", name: "个性", low: "没有", high: "很怪", oneSided: true), .init(id: "uneven", name: "大小", low: "一致", high: "参差", oneSided: true)]
    static var knobs: [Knob] { shapeKnobs + strokeKnobs + selfKnobs }

    /// 随机来一种，连同配套的笔触
    static func random(_ shelf: BoneShelf) -> (hand: Hand, touch: Touch)? {
        let F = shelf.fonts.map(\.id)
        guard let a = F.randomElement() else { return nil }
        func r(_ a: ClosedRange<Double>) -> Double { (Double.random(in: a) * 100).rounded() / 100 }
        var h = Hand()
        h.a = a
        if Bool.random(), let b = F.filter({ $0 != a }).randomElement() { h.b = b; h.x = r(0.2...0.6) }
        if Double.random(in: 0...1) < 0.7 { h.l = shelf.letters.randomElement()?.id ?? "" }
        h.k = Int.random(in: 1...2_000_000_000)
        // 三个随机数相加，极端的少一些
        for n in knobs {
            if n.oneSided { h.p[n.id] = r(0.1...0.75); continue }
            let s = Double.random(in: 0...1) + Double.random(in: 0...1) + Double.random(in: 0...1)
            h.p[n.id] = ((s - 1.5) / 1.5 * 95).rounded() / 100
        }
        return (h, Touch(mess: r(0.6...1.7), tip: r(0.3...1.7), link: r(0...1.6), bold: r(0.1...1.1)))
    }

    /// 别处来的数据先过一遍：只认识的骨架、范围内的数字
    func tidied(_ shelf: BoneShelf) -> Hand {
        func num(_ v: Double, _ a: Double, _ b: Double) -> Double { v.isFinite ? max(a, min(b, v)) : 0 }
        let ids = Set(shelf.fonts.map(\.id)); var h = Hand()
        h.a = ids.contains(a) ? a : shelf.fonts.first?.id ?? "wk"
        h.b = ids.contains(b) && b != h.a ? b : ""
        h.x = h.b.isEmpty ? 0 : num(x, 0, 1)
        h.l = shelf.hasLetters(l) ? l : ""
        h.k = max(1, min(2_147_483_000, k))
        for n in Self.knobs { if let v = p[n.id], v != 0 { h.p[n.id] = num(v, n.oneSided ? 0 : -1, 1) } }
        return h
    }
}

/// 骨架数据。每款 64 个小文件，用到才读；改过参数的字算好后留着
final class BoneShelf: @unchecked Sendable {
    struct Font: Decodable, Identifiable { let id, n, by: String }
    struct Letters: Decodable, Identifiable { let id, n: String }
    private struct Index: Decodable { let fonts: [Font]; let abc: [Letters] }
    let fonts: [Font], letters: [Letters]
    private let load: (String) -> Data?
    private let lock = NSLock()
    private var parts: [String: [String: String]] = [:]
    private lazy var abc: [String: [String: String]] = load("latin").flatMap { try? JSONDecoder().decode([String: [String: String]].self, from: $0) } ?? [:]
    private var made: [Hand: [String: Glyph]] = [:], order: [Hand] = []
    private var habits: [Int: Habit] = [:]

    /// load 的参数是去掉 .json 的相对路径，如 index、latin、wk/3
    init(_ load: @escaping (String) -> Data?) {
        self.load = load
        let i = load("index").flatMap { try? JSONDecoder().decode(Index.self, from: $0) }
        fonts = i?.fonts ?? []; letters = i?.abc ?? []
    }
    func hasLetters(_ id: String) -> Bool { lock.lock(); defer { lock.unlock() }; return abc[id] != nil }

    func glyph(_ h: Hand, _ c: String) -> Glyph? {
        lock.lock(); defer { lock.unlock() }
        if let g = made[h]?[c] { return g }
        guard let g = forge(h, c) else { return nil }
        if made[h] == nil {
            if order.count > 24 { made[order.removeFirst()] = nil }
            order.append(h)
        }
        made[h, default: [:]][c] = g
        return g
    }

    // MARK: 读骨架
    private typealias Line = [InkPoint]
    private static let digits: [UInt8: Int] = Dictionary(uniqueKeysWithValues: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".utf8.enumerated().map { ($1, $0) })
    private static func decode(_ s: String) -> (lines: [Line], ordered: Bool) {
        let u = Array(s.utf8); var i = 1, o: [Line] = []
        func d() -> Int { defer { i += 1 }; return i < u.count ? digits[u[i]] ?? 0 : 0 }
        while i < u.count {
            let n = d(); var p = Line(); p.reserveCapacity(n)
            for _ in 0..<n {
                let x = d() * 64 + d(), y = d() * 64 + d(), w = d()
                p.append(InkPoint(x: Double(x - 1400) / 1000, y: Double(y - 1400) / 1000, w: Double(w * 2 + 20) / 100))
            }
            if !p.isEmpty { o.append(p) }
        }
        return (o, u.first == UInt8(ascii: "m"))
    }
    private func bone(_ id: String, _ c: String) -> String? {
        guard let u = c.unicodeScalars.first?.value else { return nil }
        let k = "\(id)/\(u % 64)"
        if parts[k] == nil { parts[k] = load(k).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:] }
        return parts[k]?[c]
    }
    private enum Kind { case han, letter, sign, math }

    // 符号：先用这款字体自己的写法，没有的话固定向另一款借；大小和位置对齐到公式需要的样子
    private static let dots = Set("÷·…⋯∵∴∅".map(String.init))
    private static let alias = ["\u{20d7}": "→", "⟨": "〈", "⟩": "〉", "∉": "∈"]
    private static let flip: [String: (String, Bool, Bool)] = ["∓": ("±", false, true), "⇐": ("⇒", true, false)]
    /// 这几款字体里的这个字容易认错，不用
    private static let poor = ["α": ["mg", "hn"], "∂": ["mg"], "≤": ["xl"], "≥": ["xl"], "π": ["hn"]]
    private func sign(_ h: Hand, _ c: String) -> [Line]? {
        let F = Self.flip[c], q = Self.alias[c] ?? F?.0 ?? c
        let D = Symbols.drawn[c]?.1.map { p in stride(from: 0, to: p.count - 1, by: 2).map { InkPoint(x: p[$0], y: p[$0 + 1], w: 1) } }
        var T: [Line]?
        if !Self.dots.contains(c) {
            func of(_ id: String) -> String? { Self.poor[q]?.contains(id) == true ? nil : abc[id]?[q] }
            var s = of(h.l) ?? of(h.a)
            if s == nil { let L = fonts.filter { of($0.id) != nil }; if !L.isEmpty { s = abc[L[Int(Self.hit("d" + h.a, h.k) * Double(L.count))].id]?[q] } }
            T = s.map { Self.decode($0).lines }
        }
        if let F, let t = T { let e = Bounds(t); T = t.map { $0.map { InkPoint(x: F.1 ? 2 * e.x - $0.x : $0.x, y: F.2 ? 2 * e.y - $0.y : $0.y, w: $0.w) } } }
        guard let D else { return T }
        guard let t = T else { return D }
        let A = Bounds(t), B = Bounds(c == "∉" ? Array(D.prefix(2)) : D), k = B.h >= B.w ? B.h / A.h : B.w / A.w
        return t.map { $0.map { InkPoint(x: ($0.x - A.x) * k + B.x, y: ($0.y - A.y) * k + B.y, w: $0.w) } } + (c == "∉" ? [D[2]] : [])
    }

    private func forge(_ h: Hand, _ c: String) -> Glyph? {
        var T: [Line], ordered = false, kind = Kind.han
        if isHan(c) {
            guard let s = bone(h.a, c) else { return nil }
            let a = Self.decode(s); T = a.lines; ordered = a.ordered
            if h.x > 0, !h.b.isEmpty, let t = bone(h.b, c) {
                let b = Self.decode(t)
                if a.ordered, b.ordered, a.lines.count == b.lines.count {
                    T = zip(a.lines, b.lines).map { p, q in
                        zip(Motor.even(p, 18), Motor.even(q, 18)).map { InkPoint(x: $0.x + ($1.x - $0.x) * h.x, y: $0.y + ($1.y - $0.y) * h.x, w: $0.w + ($1.w - $0.w) * h.x) }
                    }
                } else if h.x > 0.5 { T = b.lines; ordered = b.ordered }
            }
        } else {
            guard let u = c.unicodeScalars.first?.value else { return nil }
            let plain = (33...126).contains(u)
            guard let t = plain ? ((abc[h.l] ?? abc[h.a])?[c] ?? abc[h.a]?[c] ?? abc["wk"]?[c]).map({ Self.decode($0).lines }) : sign(h, c) else { return nil }
            kind = (48...57).contains(u) || (65...90).contains(u) || (97...122).contains(u) || (0x370...0x3ff).contains(u) ? .letter : plain ? .sign : .math
            T = t
        }
        guard !T.isEmpty else { return nil }
        // 数学符号和希腊字母各家写得太像，每种字迹再加一点固定的歪法
        var own = h
        if kind == .math || kind == .letter && c > "~" { own.k = Int(Self.hit("s" + h.a, h.k) * 1e9) + 1 }
        let O = shape(T, own, c, kind), b = Bounds(O)
        return Glyph(id: "h" + c, char: c, w: b.w + 0.052, t: b.y - b.h / 2 - 0.026, b: b.y + b.h / 2 + 0.026,
                     strokes: O.enumerated().map { GlyphStroke(points: $1, freeStart: true, freeEnd: true, part: $0) }, whole: O, linkable: ordered)
    }

    // MARK: 几何
    private struct Bounds {
        var x, y, w, h: Double
        init(_ T: [Line]) {
            var a = 9.0, b = -9.0, c = 9.0, d = -9.0
            for p in T { for q in p { a = min(a, q.x); b = max(b, q.x); c = min(c, q.y); d = max(d, q.y) } }
            x = (a + b) / 2; y = (c + d) / 2; w = max(b - a, 0.05); h = max(d - c, 0.05)
        }
    }
    /// 0…1 的固定随机数，和网页版逐位一致
    static func hit(_ s: String, _ n: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: n) ^ 2166136261
        for c in s.utf16 { h = (h ^ UInt32(c)) &* 16777619 }
        h ^= h >> 13; h = h &* 1540483477
        return Double(h ^ (h >> 15)) / 4294967296
    }

    /// 每种字迹自己的习惯：走向不同，偏转和长短也不同；位置不同，挤压也不同
    private struct Habit {
        var turn, reach: [(Double, Double)], squeeze: [(Double, Double, Double, Double)], bow: Double
        init(_ k: Int) {
            func r(_ i: Int) -> Double { BoneShelf.hit("h\(i)", k) * 2 - 1 }
            turn = (1...3).map { (r($0) / Double($0).squareRoot(), r($0 + 9) * 3.1) }
            reach = (1...3).map { (r($0 + 20) / Double($0).squareRoot(), r($0 + 30) * 3.1) }
            squeeze = (0...4).map { (r($0 + 40), r($0 + 50) * 3.4, r($0 + 60) * 3.4, r($0 + 70) * 3.1) }
            bow = r(80)
        }
    }
    private struct Joint { var a, i, b, j: Int; var dx, dy: Double }

    private static func corners(_ p: [V], _ e: Double) -> [Int] {
        var keep = [0, p.count - 1], todo = [(0, p.count - 1)]
        while let (i, j) = todo.popLast() {
            let X = p[j].x - p[i].x, Y = p[j].y - p[i].y, l = max(hypot(X, Y), 1e-9)
            var m = e, at = 0
            for k in stride(from: i + 1, to: j, by: 1) { let d = abs((p[k].x - p[i].x) * Y - (p[k].y - p[i].y) * X) / l; if d > m { m = d; at = k } }
            if at > 0 { keep.append(at); todo.append((i, at)); todo.append((at, j)) }
        }
        return keep.sorted()
    }
    private struct V { var x, y: Double }

    private func shape(_ T: [Line], _ hand: Hand, _ c: String, _ kind: Kind) -> [Line] {
        let H: Habit
        if let h = habits[hand.k] { H = h } else { if habits.count > 60 { habits = [:] }; H = Habit(hand.k); habits[hand.k] = H }
        func g(_ k: String) -> Double { hand.p[k] ?? 0 }
        let han = kind == .han, greek = kind == .letter && c > "~"
        let q = kind == .math ? 0.55 + g("quirk") * 0.3 : greek ? 0.3 + g("quirk") * 0.35 : g("quirk") * (han ? 1 : kind == .letter ? 0.55 : 0.2), f = han ? 1 : kind == .letter ? 0.7 : kind == .math ? 0.5 : 0.0
        let B = Bounds(T), D = max(B.w, B.h)
        let R = T.map { t in Motor.even(t, max(4, min(26, Int((Motor.length(t) / 0.035).rounded()) + 2))) }, n = R.count

        // 先记下哪里相接、哪里相交，改完再接回去
        var J: [Joint] = []
        if n > 1, n < 40 {
            for a in 0..<n { for b in 0..<n where a != b {
                let A = R[a], C = R[b]
                func near(_ i: Int, _ m: Double) -> (Int, Double) {
                    var j = -1, d = m
                    for k in C.indices { let e = hypot(C[k].x - A[i].x, C[k].y - A[i].y); if e < d { d = e; j = k } }
                    return (j, d)
                }
                for e in [0, A.count - 1] { let j = near(e, 0.07).0; if j >= 0 { J.append(Joint(a: a, i: e, b: b, j: j, dx: A[e].x - C[j].x, dy: A[e].y - C[j].y)) } }
                if a < b {
                    var m = 0.04, I = -1, K = 0
                    for i in 1..<(A.count - 1) { let (j, d) = near(i, m); if j > 0, j < C.count - 1 { m = d; I = i; K = j } }
                    if I > 0 { J.append(Joint(a: a, i: I, b: b, j: K, dx: A[I].x - C[K].x, dy: A[I].y - C[K].y)) }
                }
            } }
        }
        func bump(_ a: Double, _ c: Double, _ w: Double) -> Double {
            var d = abs(a - c).truncatingRemainder(dividingBy: 360); if d > 180 { d = 360 - d }
            return exp(-(d / w) * (d / w))
        }
        func deg(_ a: InkPoint, _ b: InkPoint) -> Double { atan2(b.y - a.y, b.x - a.x) * 57.3 }
        let hr = g("rise") * 0.27, vl = g("lean") * 0.2, sw = g("sweep") * 0.42, hook = g("hook"), rd = g("round") * f, bend = g("bend")

        struct Moved { var p: [V]; var x, y: Double }
        let M = R.enumerated().map { si, t -> Moved in
            let L = Motor.length(t), N = t.count, cx = t.reduce(0) { $0 + $1.x } / Double(N)
            // 收尾的钩：先有一段长的，再急转出一小段
            var hk = N
            for i in stride(from: N - 3, to: 1, by: -1) {
                let a = deg(t[i - 2], t[i]), b = deg(t[i], t[min(N - 1, i + 2)]), d = abs((b - a + 540).truncatingRemainder(dividingBy: 360) - 180)
                if d > 55 { let l = Motor.length(Array(t[i...])); if l < 0.2, L - l > 0.16 { hk = i }; break }
            }
            var P = [V(x: 0, y: 0)]
            for i in 1..<N {
                let dx = t[i].x - t[i - 1].x, dy = t[i].y - t[i - 1].y, a = atan2(dy, dx) * 57.3, w = f * min(1, L / 0.12)
                var th = 0.0, ll = 0.0
                if i > hk { ll += hook * (hook > 0 ? 0.75 : 1.5) * f } else {
                    th -= hr * bump(a, 0, 26) * w
                    th += vl * bump(a, 90, 24) * w * (cx > B.x + 0.02 ? -1 : cx < B.x - 0.02 ? 1 : 0)
                    ll += sw * (bump(a, 125, 30) + bump(a, 48, 24)) * w * (si > 0 ? 1 : 0.5)
                }
                if q != 0 { let r = a / 57.3; for k in 0..<3 {
                    th += H.turn[k].0 * sin(Double(k + 1) * r + H.turn[k].1) * 0.16 * q
                    ll += H.reach[k].0 * sin(Double(k + 1) * r + H.reach[k].1) * 0.2 * q
                } }
                let k = exp(max(-1.6, min(0.7, ll))), C = cos(th) * k, Z = sin(th) * k, e = P[i - 1]
                P.append(V(x: e.x + dx * C - dy * Z, y: e.y + dx * Z + dy * C))
            }
            let e = P[N - 1], h = hypot(e.x, e.y), el = h == 0 ? 1 : h, bd = bend * f + H.bow * q * 0.5
            // 弯直：放大或压平弓起的部分，弯软时再添一点弧
            if bd != 0, L > 0.1, el > L * 0.55 {
                let ux = e.x / el, uy = e.y / el, v0 = ux * 0.6 + 0.2, s = (v0 > 0 ? 1.0 : v0 < 0 ? -1 : 0) * 0.055 * max(0, bd) * el
                P = P.map { z in
                    let u = z.x * ux + z.y * uy, v = -z.x * uy + z.y * ux
                    let nv = v * (1 + (bd > 0 ? 0.5 : 0.85) * bd) - s * sin(.pi * min(1, max(0, u / el)))
                    return V(x: u * ux - nv * uy, y: u * uy + nv * ux)
                }
            }
            if rd > 0, N > 4 {
                var z = 0.0
                while z < rd * 7 { for i in stride(from: 1, to: min(N - 1, hk), by: 1) { P[i] = V(x: (P[i - 1].x + 2 * P[i].x + P[i + 1].x) / 4, y: (P[i - 1].y + 2 * P[i].y + P[i + 1].y) / 4) }; z += 1 }
            }
            if rd < 0, N > 4 {
                let K = Self.corners(P, 0.045)
                for a in 0..<(K.count - 1) { let i = K[a], j = K[a + 1]; for k in stride(from: i + 1, to: j, by: 1) {
                    let u = Double(k - i) / Double(j - i)
                    P[k].x += (P[i].x + (P[j].x - P[i].x) * u - P[k].x) * -rd * 0.9
                    P[k].y += (P[i].y + (P[j].y - P[i].y) * u - P[k].y) * -rd * 0.9
                } }
            }
            let mx = P.reduce(0) { $0 + $1.x } / Double(N), my = P.reduce(0) { $0 + $1.y } / Double(N)
            return Moved(p: P.map { V(x: $0.x - mx, y: $0.y - my) }, x: cx, y: t.reduce(0) { $0 + $1.y } / Double(N))
        }
        var X = M.map { V(x: $0.x, y: $0.y) }
        if !J.isEmpty { for _ in 0..<14 { for k in 0..<n {
            var sx = M[k].x * 0.3, sy = M[k].y * 0.3, w = 0.3
            for j in J {
                if j.a == k { sx += X[j.b].x + M[j.b].p[j.j].x + j.dx - M[k].p[j.i].x; sy += X[j.b].y + M[j.b].p[j.j].y + j.dy - M[k].p[j.i].y; w += 1 }
                else if j.b == k { sx += X[j.a].x + M[j.a].p[j.i].x - j.dx - M[k].p[j.j].x; sy += X[j.a].y + M[j.a].p[j.i].y - j.dy - M[k].p[j.j].y; w += 1 }
            }
            X[k] = V(x: sx / w, y: sy / w)
        } } }

        // 整个字的架构
        let O = M.indices.map { k in M[k].p.indices.map { InkPoint(x: M[k].p[$0].x + X[k].x, y: M[k].p[$0].y + X[k].y, w: R[k][$0].w) } }, C = Bounds(O)
        let sc = han ? min(1.12, max(0.8, D / max(C.w, C.h))) : 1, ww = exp(g("wide") * 0.34 * (han ? 1 : f * 0.7)), hh = exp(-g("wide") * 0.16 * (han ? 1 : 0))
        let un = g("uneven") * (han ? 1 : f * 0.6), z1 = 1 + un * 0.17 * (Self.hit("s" + c, hand.k) * 2 - 1), yy = un * 0.09 * (Self.hit("y" + c, hand.k) * 2 - 1)
        let tight = g("tight"), grav = g("grav"), side = g("side"), taper = g("taper"), slant = g("slant")
        return O.map { $0.map { e in
            let v0 = (e.y - C.y) / (C.h / 2)
            var u = (e.x - C.x) / (C.w / 2), v = v0
            if han {
                let r = min(1, u * u * 0.5 + v * v * 0.5), ti = 1 + tight * 0.3 * (1 - r)
                var U = u * ti, V = v * ti
                V += -grav * 0.24 * (1 - V * V)
                U += side * 0.24 * (1 - U * U) * (C.w > 0.45 ? 1 : 0.3)
                U *= 1 + taper * 0.22 * V
                u = U; v = V
            }
            if q != 0 { for (i, s) in H.squeeze.enumerated() { let d = s.0 * 0.05 * q * sin(u * s.1 + v * s.2 + s.3); if i % 2 == 1 { u += d } else { v += d } } }
            var px = u * C.w / 2 * sc * ww * z1, py = v * C.h / 2 * sc * hh * z1
            if !han { py = e.y + (v - v0) * C.h / 2 }
            px -= slant * 0.36 * (kind == .sign ? 0.5 : kind == .math ? 0.7 : 1) * (han ? py : py + 0.3)
            return InkPoint(x: px + C.x, y: han ? py + B.y + yy : py * (1 + un * 0.5 * (z1 - 1)) + yy * 0.5, w: e.w)
        } }
    }
}
