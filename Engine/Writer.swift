import Foundation

/// 把文字写成笔迹。每写一个字都从真迹重新变形一次，所以同一个字不会重样。
final class Writer {
    var style = Style()
    var library: GlyphLibrary
    var missing: [String] = []
    var measure: (String, Bool) -> FallbackMetrics = { _, _ in FallbackMetrics(left: 0.05, right: 0.9, ascent: 0.8, descent: 0.1) }

    // 公式解析状态，见 Formula.swift
    var tokens: [String] = []
    var pos = 0
    // 排版缓存，见 Layout.swift
    var cache: [RowKey: RowResult] = [:]
    /// 画图引擎：代码、量标注宽度的办法 → 线条，见 Sketch.swift
    var sketch: ((String, @escaping (String) -> Double) -> Sketch)?
    var widths: [Int: Double] = [:]

    /// 上下起伏有惯性
    var drift = 0.0
    /// 写字的快慢，前后字连着变
    var tempo = 1.0
    /// 松紧、基线、大小各有惯性：前后连着变，不会每处都一样
    var easy = 0.0, rise = 0.0, swell = 0.0

    init(library: GlyphLibrary) { self.library = library }

    // MARK: 随机
    var rs = 1
    func R() -> Double { rs = (rs * 16807) % 2147483647; return Double(rs) / 2147483647 }
    func N() -> Double { let a = R(), b = R(), c = R(); return (a + b + c - 1.5) / 1.5 }
    func G() -> Double { max(-2, min(2, N() * 1.5)) }

    // MARK: 变形
    func vary(_ g: Glyph, _ k: Double) -> [[InkPoint]] {
        zip(warp(g, k), g.strokes).map { brush($0, start: $1.sharpStart, end: $1.sharpEnd, strength: g.strength, real: $1.real) }
    }
    private func warp(_ g: Glyph, _ k: Double) -> [[InkPoint]] {
        if k == 0 { return g.strokes.map(\.points) }
        struct Wave { var a, p, c, s: Double; var onY: Bool }
        struct Part { var x0 = 9.0, x1 = -9.0, y0 = 9.0, y1 = -9.0, x = 0.0, y = 0.0, c = 1.0, s = 0.0, w = 1.0, h = 1.0, dx = 0.0, dy = 0.0 }
        let cx = g.w / 2, cy = (g.t + g.b) / 2, D = max(g.w, g.b - g.t, 0.12)
        let waves = (0..<6).map { i -> Wave in
            let t = R() * 3.1416, o = Double(i >> 1)
            let a = G() * 0.017 * k / (0.7 + o * 0.4), p = R() * 6.283
            let c = cos(t) * (2.4 + R() * 2) * (1 + o * 0.6) / D
            let s = sin(t) * (2.4 + R() * 2) * (1 + o * 0.6) / D
            return Wave(a: a, p: p, c: c, s: s, onY: i % 2 == 1)
        }
        var parts: [Int: Part] = [:]
        for q in g.strokes {
            var t = parts[q.part] ?? Part()
            for p in q.points { t.x0 = min(t.x0, p.x); t.x1 = max(t.x1, p.x); t.y0 = min(t.y0, p.y); t.y1 = max(t.y1, p.y) }
            parts[q.part] = t
        }
        let one = parts.count < 2
        for i in parts.keys.sorted() {
            var t = parts[i]!
            let a = G() * (one ? 0.02 : 0.045) * k
            t.x = (t.x0 + t.x1) / 2; t.y = (t.y0 + t.y1) / 2
            t.c = cos(a); t.s = sin(a)
            t.w = 1 + G() * 0.06 * k; t.h = 1 + G() * 0.06 * k
            if !one { t.dx = G() * 0.02 * k * D; t.dy = G() * 0.02 * k * D }
            parts[i] = t
        }
        return g.strokes.map { q in
            var p = q.points
            var L = 0.0
            for i in 1..<max(1, p.count) { L += hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y) }
            for e in 0..<2 {
                guard e == 0 ? q.freeStart : q.freeEnd, p.count >= 2 else { continue }
                if e == 1 { p.reverse() }
                let x = G() * 0.07 * k * min(L, 0.5)
                var j = 1
                while j < p.count - 1, hypot(p[j].x - p[0].x, p[j].y - p[0].y) < 0.07 { j += 1 }
                let ux = p[0].x - p[j].x, uy = p[0].y - p[j].y, h = hypot(ux, uy), u = h == 0 ? 1 : h
                if x > 0 {
                    let g1 = G(), g2 = G()
                    p[0] = InkPoint(x: p[0].x + ux / u * x - uy / u * x * g1 * 0.12, y: p[0].y + uy / u * x + ux / u * x * g2 * 0.12, w: p[0].w)
                } else {
                    var c = min(-x, L * 0.14)
                    while p.count > 2, c > 0 {
                        let d = hypot(p[1].x - p[0].x, p[1].y - p[0].y)
                        if d <= c { p.removeFirst(); c -= d } else {
                            let f = c / d
                            p[0] = InkPoint(x: p[0].x + (p[1].x - p[0].x) * f, y: p[0].y + (p[1].y - p[0].y) * f, w: p[0].w + (p[1].w - p[0].w) * f)
                            break
                        }
                    }
                }
                p[0].w *= 1 + G() * 0.18 * k
                if e == 1 { p.reverse() }
            }
            let t = parts[q.part]!, pr = 1 + G() * 0.05 * k
            return p.map { o in
                let x = (o.x - t.x) * t.w, y = (o.y - t.y) * t.h
                let X = x * t.c - y * t.s + t.x + t.dx, Y = x * t.s + y * t.c + t.y + t.dy
                var a = 0.0, b = 0.0
                for f in waves {
                    let v = f.a * D * sin((X - cx) * f.c + (Y - cy) * f.s + f.p)
                    if f.onY { b += v } else { a += v }
                }
                return InkPoint(x: X + a, y: Y + b, w: o.w * pr)
            }
        }
    }

    struct Built { var polys: [Poly]; var dx, w, t, b: Double }

    /// 收笔时粗细不再弹回去，粗细和走向都顺一遍
    func sleek(_ p: [InkPoint]) -> [InkPoint] {
        let n = p.count
        if n < 10 { return p }
        var m = n - 1, q = p
        for i in Int((Double(n) * 0.78).rounded(.down))..<n where p[i].w < p[m].w { m = i }
        if m < n - 2, p[n - 1].w > p[m].w * 1.15 {
            for i in (m + 1)..<n { q[i].w = p[m].w * (1 - 0.35 * Double(i - m) / Double(n - 1 - m)) }
        }
        for z in 0..<3 {
            let o = q
            for i in 1..<(n - 1) {
                if z == 0 {
                    q[i].x = (o[i - 1].x + 2 * o[i].x + o[i + 1].x) / 4
                    q[i].y = (o[i - 1].y + 2 * o[i].y + o[i + 1].y) / 4
                }
                q[i].w = (o[i - 1].w + 2 * o[i].w + o[i + 1].w) / 4
            }
        }
        return q
    }

    /// 按轻重分成几档粗细
    func build(_ P: [[InkPoint]], steps: Double = 28) -> Built {
        var B = [[[V2]]](repeating: [], count: Int(steps * 2.6) + 1)
        var x0 = 9.0, x1 = -9.0, t = 9.0, b = -9.0
        for raw in P {
            let p = sleek(raw)
            var last = -1
            for i in p.indices {
                let q = p[i]
                x0 = min(x0, q.x); x1 = max(x1, q.x); t = min(t, q.y); b = max(b, q.y)
                guard i > 0 else { continue }
                let o = p[i - 1], n = max(1, min(12, Int((abs(q.w - o.w) * steps).rounded(.up)))), m = Double(n)
                for j in 1...n {
                    let u = Double(j - 1) / m, v = Double(j) / m
                    let k = max(1, min(B.count - 1, Int(((o.w + (q.w - o.w) * (Double(j) - 0.5) / m) * steps).rounded())))
                    if k != last { B[k].append([V2(x: Float(o.x + (q.x - o.x) * u), y: Float(o.y + (q.y - o.y) * u))]); last = k }
                    B[k][B[k].count - 1].append(V2(x: Float(o.x + (q.x - o.x) * v), y: Float(o.y + (q.y - o.y) * v)))
                }
            }
        }
        let h = penWidth / 2
        x0 -= h; x1 += h; t -= h; b += h
        let polys = B.enumerated().filter { !$0.element.isEmpty }.map { Poly(width: Double($0.offset) / steps * penWidth, lines: $0.element) }
        return Built(polys: polys, dx: -x0, w: x1 - x0, t: t, b: b)
    }

    // MARK: 单字
    func pick(_ c: String) -> Glyph? {
        if style.hand != nil, !library.mixed { return nil }
        let L = library.usable(c)
        if L.isEmpty { return nil }
        return L[min(L.count - 1, Int(R() * Double(L.count)))]
    }

    /// 造出来的字迹，或者还没写时顶着的字形
    func standIn(_ c: String) -> Glyph? { if let h = style.hand { return library.bones?.glyph(h, c) }; return library.inferred(c) }

    func wobble(_ p: [Double], _ a: Double) -> [Double] { p.map { $0 + N() * a * style.mess } }
    /// 几个点连成的一笔，也带一点笔锋
    func curve(_ p: [Double]) -> Item {
        var a = stride(from: 0, to: p.count - 1, by: 2).map { InkPoint(x: p[$0], y: p[$0 + 1], w: 1) }
        if a.count == 2 { a.insert(InkPoint(x: (a[0].x + a[1].x) / 2, y: (a[0].y + a[1].y) / 2, w: 1), at: 1) }
        return Item(mark: .pen(build([brush(a, start: true, end: true, strength: 0.45)]).polys, dx: 0))
    }

    var tagNo = 0
    func tagged(_ b: Box) -> Box { tagNo += 1; var b = b; for i in b.items.indices { b.items[i].tag = tagNo }; return b }
    func char(_ c: String) -> Box { tagged(glyph(c)) }
    private func glyph(_ raw: String) -> Box {
        let c = Symbols.fold[raw] ?? raw, real = pick(c), g = real ?? standIn(c), m = style.mess, han = isHan(c)
        drift = drift * 0.6 + N() * 0.03 * m
        swell = swell * 0.92 + N() * 0.055 * min(m, 1.6)
        let r = N() * (han ? 0.05 : 0.04) * m, k = 1 + N() * (han ? 0.1 : 0.07) * m + swell
        let shear = N() * 0.09 * m, aspect = 1 + N() * 0.07 * m
        if real == nil, g != nil, style.hand == nil, !missing.contains(c) { missing.append(c) }
        if let g {
            let v = build(rewrite(g)), z = 1 + (k - 1) * 0.6, q = 1 + (aspect - 1) * 0.5
            // 歪斜绕着字的中心转，免得整个字往旁边倒，压到邻居
            let mid = (v.t + v.b) / 2 * z, lean = mid * (r + shear * 0.5), turn = -v.w * z * q / 2 * r
            return Box(w: v.w * z * q, a: -v.t * z, d: v.b * z,
                       items: [Item(x: lean, y: drift + turn, r: r, z: z, shear: shear * 0.5, aspect: q, mark: .pen(v.polys, dx: v.dx))])
        }
        if let (w, L) = Symbols.drawn[c] {
            var b = Box(w: w)
            for p in L {
                let q = wobble(p, 0.016)
                for i in stride(from: 1, to: q.count, by: 2) { b.a = max(b.a, -q[i]); b.d = max(b.d, q[i]) }
                b.items.append(curve(q))
            }
            return b
        }
        if c.trimmingCharacters(in: .whitespaces).isEmpty { return Box(w: 0.3) }
        if !missing.contains(c) { missing.append(c) }
        let wide = han || isCJKPunct(c), fs = han ? 0.94 : 0.84, t = measure(c, wide)
        let dy = han ? -0.36 - (-t.ascent + t.descent) / 2 * fs : 0
        return Box(w: (t.right - t.left) * fs * k, a: t.ascent * fs - dy, d: t.descent * fs + dy,
                   items: [Item(y: drift + dy, r: r, z: k * fs, shear: shear, aspect: aspect, mark: .text(c, han: wide, dx: -t.left))])
    }

    func word(_ t: String) -> Box {
        var B = Box()
        for u in t.unicodeScalars {
            let c = String(u), b = char(c)
            B.add(b, gap: isHan(c) ? style.gap + N() * 0.03 * style.mess : max(0.05, 0.065 + N() * 0.03 * style.mess))
        }
        return B
    }

    // MARK: 长线条
    struct Knot { var x, y, w: Double; var sharp = false }

    /// 手写长线：平滑曲线 + 缓慢抖动 + 轻重变化
    func pen(_ C: [Knot], _ amp: Double = 0.012) -> Item {
        let m = 0.5 + style.mess * 0.5
        let f = (0..<2).map { _ in (a: G() * amp * m, p: R() * 6.28, k: 1.2 + R() * 1.6) }
        var o: [InkPoint] = [], L = 0.0
        for i in 0..<(C.count - 1) {
            let p1 = C[i], p2 = C[i + 1]
            let p0 = p1.sharp || i == 0 ? p1 : C[i - 1], p3 = p2.sharp || i > C.count - 3 ? p2 : C[i + 2]
            let d = hypot(p2.x - p1.x, p2.y - p1.y), n = max(3, min(40, Int((d / 0.06).rounded(.up))))
            for t in (i > 0 ? 1 : 0)...n {
                let u = Double(t) / Double(n), l = L + d * u
                func q(_ k: KeyPath<Knot, Double>) -> Double {
                    let a = p0[keyPath: k], b = p1[keyPath: k], c = p2[keyPath: k], e = p3[keyPath: k]
                    let k1 = (c - a) * u, k2 = (2 * a - 5 * b + 4 * c - e) * u * u, k3 = (3 * b - a - 3 * c + e) * u * u * u
                    return 0.5 * (2 * b + k1 + k2 + k3)
                }
                o.append(InkPoint(x: q(\.x) + f[1].a * 0.5 * sin(l * f[1].k * 2.3 + f[1].p),
                                  y: q(\.y) + f[0].a * sin(l * f[0].k + f[0].p) + f[1].a * 0.5 * sin(l * f[1].k * 2.7),
                                  w: max(0.5, q(\.w))))
            }
            L += d
        }
        let t = min(1, style.tip)
        for i in o.indices { let d = min(i, o.count - 1 - i); if d < 4 { o[i].w *= 1 - t * 0.12 * Double(4 - d) } }
        return Item(mark: .pen(build([o]).polys, dx: 0))
    }
}

extension Writer {
    /// 一串字的原始笔画，供“现场写出来”的动画使用
    func strokes(of text: String, seed: Int, hand: Hand?) -> (strokes: [[InkPoint]], width: Double) {
        let was = style.hand; style.hand = hand; defer { style.hand = was }
        rs = max(1, seed % 2147483646)
        var out: [[InkPoint]] = [], x = 0.0
        for u in text.unicodeScalars {
            let c = String(u)
            guard let g = pick(c) ?? standIn(c) else { continue }
            let P = rewrite(g), b = build(P)
            for p in P { out.append(p.map { InkPoint(x: $0.x + x + b.dx, y: $0.y, w: $0.w) }) }
            x += b.w + 0.1
        }
        return (out, max(0, x - 0.1))
    }
}
