import Foundation

/// 画图引擎（draw.js）算出来的结果：理想的线条和标注。1 = 一个字宽，y 向下
struct Sketch: Codable {
    struct Part: Codable {
        var p: [[Double]]?, c: String?, w: Double?
        var t: String?, x: Double?, y: Double?, h: Double?, v: Double?, z: Double?
        var col: String?
        /// 第几个部件
        var e: Int?
    }
    struct Fault: Codable, Equatable { var line: Int?; var msg: String }
    var o: [Part] = [], w = 0.0, h = 0.0, err: [Fault] = []
    /// 图的左上角在画板坐标里的位置（y 向上）
    var x0: Double? = nil, y1: Double? = nil
}

/// 画好的一张图。部件界面要知道每一笔属于谁（owner）、画板坐标怎么对上
struct Figure {
    var box = Box(), mid = true, indent = 0.0, faults: [Sketch.Fault] = []
    var zoom = 1.0, x0 = 0.0, y1 = 0.0, drop = 0.0
    var owner: [Int] = []
}

extension Writer {
    static let mark: Character = "\u{1}"

    // MARK: 描线
    // 手不是曲线板：会慢慢跑偏再拉回来，力道忽轻忽重，长线中途要抬笔接一下，拐角会冒头或者没接严
    private func waver(_ n: Int, _ st: Double, _ m: Double, _ big: Double) -> [Double] {
        func lay(_ w: Double, _ a: Double) -> [Double] {
            let k = max(1, w / st)
            var o: [Double] = [], p = [N() * a, N() * a, N() * a, N() * a], at = 0, len = k * (0.6 + R() * 0.8)
            for i in 0...n {
                if Double(i - at) >= len { at = i; p = [p[1], p[2], p[3], N() * a]; len = max(1, k * (0.6 + R() * 0.8)) }
                let u = Double(i - at) / len, b = p[0], c = p[1], d = p[2], e = p[3]
                let k1 = (d - b) * u, k2 = (2 * b - 5 * c + 4 * d - e) * u * u, k3 = (3 * c - b - 3 * d + e) * u * u * u
                o.append(0.5 * (2 * c + k1 + k2 + k3))
            }
            return o
        }
        let A = lay(2.4, 0.11 * big * m), B = lay(0.9, 0.042 * min(1, big * 1.3) * m), C = lay(0.3, 0.013 * m)
        return A.indices.map { A[$0] + B[$0] + C[$0] }
    }
    /// 力道：慢慢变，偶尔顿一下
    private func pressure(_ n: Int, _ st: Double, _ m: Double) -> [Double] {
        var v = 1 + N() * 0.16 * m, g = v, o: [Double] = []
        let ph = R() * Double(n)
        for _ in 0...n { if R() < st / 0.9 { g = 1 + N() * 0.34 * m }; v += (g - v) * min(1, st / 0.28); o.append(max(0.55, v)) }
        if R() < 0.4, m > 0.2 {
            let c = Int(ph.rounded()), r = max(1, Int((0.1 / st).rounded()))
            for i in max(0, c - r)...max(0, min(n, c + r)) { o[i] *= 1 + 0.22 * m * (1 - Double(abs(i - c)) / Double(r + 1)) }
        }
        return o
    }
    /// 起笔重一点或轻一点，收笔常常带出去
    private func tips(_ p: [InkPoint], _ m: Double) -> [InkPoint] {
        var o = p
        let n = o.count - 1, a = 1 + N() * 0.35 * m, b = 1 - (0.12 + R() * 0.35) * min(1, style.tip) * min(1, m)
        var l = 0.0, i = 0
        while i <= n, l < 0.16 { o[i].w *= a + (1 - a) * l / 0.16; if i < n { l += hypot(o[i + 1].x - o[i].x, o[i + 1].y - o[i].y) }; i += 1 }
        l = 0; i = n
        while i >= 0, l < 0.2 { o[i].w *= b + (1 - b) * l / 0.2; if i > 0 { l += hypot(o[i - 1].x - o[i].x, o[i - 1].y - o[i].y) }; i -= 1 }
        return o
    }
    /// 一笔直线：起止有出入，中间微微弓着走
    private func segment(_ a: InkPoint, _ b: InkPoint, _ w: Double, _ m: Double) -> [InkPoint]? {
        let L = hypot(b.x - a.x, b.y - a.y)
        if L < 0.004 { return nil }
        let ux = (b.x - a.x) / L, uy = (b.y - a.y) / L, z = min(0.07, 0.016 + L * 0.06) * m
        let s0 = -N() * z * 0.9 - 0.12 * z, s1 = N() * z * 1.1 + 0.25 * z, t0 = N() * z * 0.5
        let e0 = N() * z * 0.9, t1 = e0 + N() * min(0.1, L * 0.014) * m
        let st = max(0.05, min(0.1, L / 5)), n = max(3, min(420, Int((L / st).rounded(.up)))), big = min(1.1, L / 9)
        let V = waver(n, L / Double(n), m * min(1, 0.25 + L / 2.2), big), F = pressure(n, L / Double(n), m), bow = G() * 0.011 * m * min(L, 8)
        var o: [InkPoint] = []
        for i in 0...n {
            let u = Double(i) / Double(n), e = min(1, Double(min(i, n - i)) * L / Double(n) / 0.5), d = s0 + (L + s1 - s0) * u
            let v = t0 + (t1 - t0) * u + bow * sin(.pi * u) + V[i] * (0.3 + 0.7 * e)
            o.append(InkPoint(x: a.x + ux * d - uy * v, y: a.y + uy * d + ux * v, w: w * F[i]))
        }
        return tips(o, m)
    }
    private func V(x: Double, y: Double) -> InkPoint { InkPoint(x: x, y: y, w: 0) }
    /// 把一条理想的线用手描一遍，可能分成几笔
    func trail(_ P: [[Double]], _ c: String, _ w: Double, _ k: Double) -> [[InkPoint]] {
        let m = min(style.mess, 1.8) / 1.4, p = P.compactMap { $0.count > 1 ? V(x: $0[0] * k, y: $0[1] * k) : nil }
        if p.count < 2 { return [] }
        let L = Motor.length(p)
        if L < 0.004 { return [] }
        if L < 0.16 { return [p.map { q in let a = N(), b = N(), d = N(); return InkPoint(x: q.x + a * 0.012 * m, y: q.y + b * 0.012 * m, w: w * (1 + d * 0.12 * m)) }] }
        // 折线一段一段地画，拐角才利落
        if c == "l", p.count > 2 {
            let d = L / Double(p.count - 1), z = min(0.042, d * 0.11) * m, j = p.map { q -> InkPoint in let a = N(), b = N(); return V(x: q.x + a * z, y: q.y + b * z) }
            return (1..<j.count).compactMap { segment(j[$0 - 1], j[$0], w, m) }
        }
        if c == "l" {
            let a = p[0], b = p[1]
            // 很长的直线有时分两笔
            if L > 6.5, R() < 0.42 * m {
                let u = 0.35 + R() * 0.35, ov = 0.06 + R() * 0.16, ux = (b.x - a.x) / L, uy = (b.y - a.y) / L, h = N() * 0.05 * m
                let q = V(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
                let one = segment(a, V(x: q.x + ux * ov * 0.5, y: q.y + uy * ov * 0.5), w, m), w2 = w * (1 + N() * 0.1 * m)
                return [one, segment(V(x: q.x - ux * ov * 0.5 - uy * h, y: q.y - uy * ov * 0.5 + ux * h), b, w2, m)].compactMap { $0 }
            }
            return [segment(a, b, w, m)].compactMap { $0 }
        }
        // 曲线、圆
        let round = c == "o", n = max(4, min(520, Int((L / 0.085).rounded(.up)))), dl = L / Double(n)
        var q = Motor.even(p, n + 1)
        if L > 1.2 {
            for _ in 0..<4 { let o = q; for i in 1..<n { q[i] = V(x: (o[i - 1].x + 2 * o[i].x + o[i + 1].x) / 4, y: (o[i - 1].y + 2 * o[i].y + o[i + 1].y) / 4) } }
        }
        let big = min(1.25, 0.34 + L / 8) * (round ? min(1, L / 5) : 1)
        let X = waver(n, dl, m, big), Y = waver(n, dl, m, big), F = pressure(n, dl, m)
        let ex = round ? G() * 0.045 * m * min(1, L / 4) : 0, ey = round ? G() * 0.045 * m * min(1, L / 4) : 0
        let o = q.indices.map { i -> InkPoint in
            let u = Double(i) / Double(n), e = min(1, min(Double(i), Double(n - i)) * dl / 0.35), g = round ? 1 : 0.45 + 0.55 * e
            return InkPoint(x: q[i].x + X[i] * g + ex * u, y: q[i].y + Y[i] * g + ey * u, w: w * F[i])
        }
        if !round && L > 7 || round && L > 13, R() < (round ? 0.4 : 0.5) * m { // 一口气画不完：抬笔，退一点再接着画
            let at = Int((Double(n) * (0.35 + R() * 0.32)).rounded()), bk = Int(((0.08 + R() * 0.2) / dl).rounded()), hx = N() * 0.05 * m, hy = N() * 0.05 * m
            let A = Array(o[0...at]), B = o[max(0, at - bk)...].enumerated().map { i, v -> InkPoint in
                let f = max(0, 1 - Double(i) * dl / 1.6)
                return InkPoint(x: v.x + hx * f, y: v.y + hy * f, w: v.w)
            }
            let a1 = tips(A, m)
            return [a1, tips(B, m)]
        }
        return [tips(o, m)]
    }

    // MARK: 标注
    private func label(_ t: String) -> Box {
        var B = Box()
        for q in parse(t) {
            if let b = q.b { B.add(b, gap: B.items.isEmpty ? 0 : max(q.han ? -0.02 : 0.04, q.g)) } else if !B.items.isEmpty { B.w += q.space }
        }
        return B
    }
    /// 一段标注有多宽：真的写一遍，再把随机数还原
    func measureLabel(_ t: String) -> Double {
        var h = Hasher(); h.combine(style.hand); h.combine(style.mess); h.combine(style.gap); h.combine(library.version); h.combine(t)
        let key = h.finalize()
        if let w = widths[key] { return w }
        let keep = (rs, tempo, drift, easy, rise, swell, missing)
        rs = Self.hash(t, 9); tempo = 1; drift = 0; easy = 0; rise = 0; swell = 0
        let w = label(t).w
        (rs, tempo, drift, easy, rise, swell, missing) = keep
        if widths.count > 3000 { widths = [:] }
        widths[key] = w
        return w
    }

    /// 一整张图。head 是 @draw 后面的设置：宽=10 大小=0.8 左/右 图="图 1"
    func figure(_ code: String, head: String, wide: Double, seed: Int, number: Int = 0, parts: Bool = false) -> Figure {
        let S = sketch?(code, measureLabel) ?? Sketch(err: [.init(line: nil, msg: "画图没有加载出来")])
        var B = Box()
        guard !S.o.isEmpty, S.w > 0 || S.h > 0 else { return Figure(faults: S.err) }
        func opt(_ names: [String]) -> String? {
            for n in names {
                guard let r = head.range(of: n + "=") else { continue }
                let rest = head[r.upperBound...]
                if rest.first == "\"" { return rest.dropFirst().split(separator: "\"", omittingEmptySubsequences: false).first.map(String.init) }
                return rest.split(separator: " ").first.map(String.init)
            }
            return nil
        }
        var k = (opt(["大小", "size"]).flatMap(Double.init) ?? 1) * 0.95
        if let w = opt(["宽", "width", "w"]).flatMap(Double.init), w > 0 { k = w / max(S.w, 0.1) }
        k = min(k, wide / max(S.w, 0.1), 30 / max(S.h, 0.1))
        let tz = max(0.6, min(1.25, k / 0.95))
        rs = max(1, seed); tempo = 1; drift = 0; easy = 0; rise = 0; swell = 0
        var order: [String] = [], G: [String: [[InkPoint]]] = [:], owner: [Int] = []
        for q in S.o {
            guard let p = q.p else { continue }
            let t = trail(p, q.c ?? "l", (q.w ?? 1) * max(0.8, min(1, k + 0.2)), k), col = (q.col ?? "") + (parts ? "|\(q.e ?? -1)" : "")
            if t.isEmpty { continue }
            if G[col] == nil { order.append(col) }
            G[col, default: []] += t
        }
        for col in order {
            let P = G[col]!
            for i in stride(from: 0, to: P.count, by: 60) { owner.append(parts ? Int(col.split(separator: "|").last ?? "") ?? -1 : -1); B.items.append(Item(tint: Self.tint(parts ? String(col.prefix { $0 != "|" }) : col), mark: .pen(build(Array(P[i..<min(P.count, i + 60)])).polys, dx: 0))) }
        }
        for q in S.o {
            guard let t = q.t else { continue }
            let b = label(t), z = (q.z ?? 0.8) * tz, h = (b.a + b.d) * z, tint = Self.tint(q.col ?? "")
            let x = (q.x ?? 0) * k - b.w * z * (q.h ?? 0.5), y = (q.y ?? 0) * k + h * (q.v ?? 0.5) - b.d * z
            B.items += b.shifted(x, y, z).map { var i = $0; i.tint = tint; return i }; owner += b.items.map { _ in q.e ?? -1 }
        }
        var h = S.h * k
        B.w = S.w * k
        let title = style.caption == 0 ? nil : opt(["图", "题", "caption"]).flatMap { $0.isEmpty ? nil : $0 } ?? (style.caption == 2 && number > 0 ? "图 \(number)" : nil)
        if let t = title {
            let b = label(t), z = 0.85
            B.items += b.shifted(B.w / 2 - b.w * z / 2, h + 0.35 + b.a * z, z); owner += b.items.map { _ in -1 }
            h += 0.45 + (b.a + b.d) * z
        }
        for i in B.items.indices { B.items[i].y -= h }
        B.a = h + 0.1; B.d = 0.15
        let left = head.contains("左") || head.contains("left"), right = head.contains("右") || head.contains("right")
        return Figure(box: B, mid: !left && !right, indent: right ? max(0, wide - B.w) : left ? 0.3 : 0, faults: S.err, zoom: k, x0: S.x0 ?? 0, y1: S.y1 ?? 0, drop: h, owner: owner)
    }
    static func tint(_ c: String) -> String { c.hasPrefix("#") ? String(c.dropFirst()) : c }
}
