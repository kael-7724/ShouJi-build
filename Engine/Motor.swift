import Foundation

/// 一笔：在转折处分成几段，每段是一次发力
struct StagedStroke: Sendable {
    var parts: [[InkPoint]]
    /// 收笔甩出去的程度
    var flick: Double
    /// 捺
    var heavyFoot: Bool
    var length: Double
    /// 你自己写这一笔时角度、长短的波动（推算的字才有）
    var spread: (angle: Double, length: Double)?
}

/// 运笔：笔画由若干段推进按时间叠加而成。每次只改力度和快慢，转角、粗细、笔锋、牵丝都随之算出
enum Motor {
    static func length(_ p: [InkPoint]) -> Double {
        var L = 0.0
        for i in 1..<max(1, p.count) { L += hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y) }
        return L
    }
    static func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { max(a, min(b, v)) }
    private static func angle(_ a: InkPoint, _ b: InkPoint) -> Double { atan2(b.y - a.y, b.x - a.x) * 57.3 }

    /// 沿着一笔均匀取 n 个点
    static func even(_ p0: [InkPoint], _ n: Int) -> [InkPoint] {
        let p = p0.count > 1 ? p0 : [p0[0], InkPoint(x: p0[0].x + 0.01, y: p0[0].y, w: p0[0].w)], L = max(length(p), 1e-6)
        var i = 1, s = 0.0, l = hypot(p[1].x - p[0].x, p[1].y - p[0].y)
        return (0..<n).map { k in
            let t = L * Double(k) / Double(n - 1)
            while i < p.count - 1, s + l < t { s += l; i += 1; l = hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y) }
            let u = l > 0 ? min(1, (t - s) / l) : 0, a = p[i - 1], b = p[i]
            return InkPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u, w: a.w + (b.w - a.w) * u)
        }
    }
    /// 每隔 d 取一个点
    static func spaced(_ p: [InkPoint], _ d: Double) -> [InkPoint] { p.count < 2 ? p : even(p, max(2, Int((length(p) / d).rounded())) + 1) }

    static func stage(_ t: [InkPoint], real: Bool, spread: (Double, Double)? = nil) -> StagedStroke {
        var p = spaced(t, 0.016)
        for _ in 0..<4 { for i in 1..<(p.count - 1) {
            p[i].x = (p[i - 1].x + 2 * p[i].x + p[i + 1].x) / 4
            p[i].y = (p[i - 1].y + 2 * p[i].y + p[i + 1].y) / 4
            p[i].w = (p[i - 1].w + 2 * p[i].w + p[i + 1].w) / 4
        } }
        p = spaced(p, 0.012)
        let n = p.count
        var turn = [Double](repeating: 0, count: n)
        if n > 7 { for i in 3...(n - 4) {
            let q = p[i], a = p[max(0, i - 4)], b = p[min(n - 1, i + 4)]
            let x = q.x - a.x, y = q.y - a.y, X = b.x - q.x, Y = b.y - q.y, m = hypot(x, y) * hypot(X, Y)
            turn[i] = acos(clamp((x * X + y * Y) / (m == 0 ? 1 : m), -1, 1)) * 57.3
        } }
        var cut = [0]
        for i in 1..<max(1, n - 1) where turn[i] > 42 && turn[i] >= turn[i - 1] && turn[i] > turn[i + 1] && i - cut[cut.count - 1] > 3 { cut.append(i) }
        cut.append(n - 1)
        let Q = (1..<cut.count).map { Array(p[cut[$0 - 1]...cut[$0]]) }
        let q = Q[Q.count - 1], L = length(q), a = angle(q[max(0, q.count - 8)], q[q.count - 1])
        var fl = 0.15, foot = false
        if real { fl = 0 }
        else if Q.count > 1, L < 0.22, length(Q[Q.count - 2]) > 0.15, turn[cut[cut.count - 2]] > 60 { fl = 0.95 }
        else if a > 103, a < 170 { fl = 0.95 }
        else if a > 16, a <= 72 { foot = L > 0.28; fl = foot ? 0.9 : 0.2 }
        else if a < -15, a > -80 { fl = 0.9 }
        else if a > 72, a <= 103 { fl = L > 0.35 ? 0.55 : 0.2 }
        return StagedStroke(parts: Q, flick: fl, heavyFoot: foot, length: length(p), spread: spread.map { (angle: $0.0, length: $0.1) })
    }

    static func ease(_ v: Double) -> Double {
        let u = pow(clamp(v, 0, 1), 0.92)
        return u * u * u * (10 - 15 * u + 6 * u * u)
    }

    /// 一段推进：纸上的一笔，或者抬笔时在空中的移动
    struct Push {
        var p: [InkPoint]
        var T, t0: Double
        var air = 0.0, linked = false
        var L = 0.0, first = 0.0
        var last = false, foot = false, f = 0.0
        var end: Double { t0 + T }
    }
}

extension Writer {
    /// 把一个字重新写一遍。speed 快慢，link 连笔倾向，k 变化幅度
    func perform(_ S: [StagedStroke], speed v: Double, link: Double, amount k0: Double, real: Bool) -> [[InkPoint]] {
        typealias M = Motor
        guard !S.isEmpty else { return [] }
        func n0() -> Double { M.clamp(N() * 2.5, -2, 2) * k0 }
        var x0 = 9.0, x1 = -9.0, y0 = 9.0, y1 = -9.0, total = 0.0
        for s in S { total += s.length; for p in s.parts { for q in p { x0 = min(x0, q.x); x1 = max(x1, q.x); y0 = min(y0, q.y); y1 = max(y1, q.y) } } }
        let cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, D = max(x1 - x0, y1 - y0, 0.12), dense = total / D
        let dv = (v - 1) * min(1, k0), calm = M.clamp(1.5 - dense * 0.1, 0.42, 1.1)
        let J = S.count > 1 ? D * 0.0165 * (0.8 + 0.5 * v) * calm : 0
        // 笔画越密，笔越轻
        let weight = M.clamp(1.1 - dense * 0.03, 0.5, 1) * (dense > 9 ? M.clamp(1 - (dense - 9) * 0.02, 0.72, 1) : 1)
        let sh = n0() * 0.042 + dv * 0.05, ax = 1 + n0() * 0.042 + dv * 0.05, ay = 1 + n0() * 0.042 - dv * 0.04
        let ro = n0() * 0.02, ti = n0() * 0.028 - dv * 0.02, c = cos(ro), s = sin(ro)
        func place(_ q: InkPoint) -> (x: Double, y: Double) {
            var x = (q.x - cx) * ax, y = (q.y - cy) * ay
            x -= y * sh; y += x * ti
            return (x * c - y * s + cx, x * s + y * c + cy)
        }

        var A: [M.Push] = [], ox = 0.0, oy = 0.0, t = 0.0, T0 = 0.0
        var start = (x: 0.0, y: 0.0), pos = (x: 0.0, y: 0.0)
        for (k, st) in S.enumerated() {
            ox = ox * 0.45 + n0() * J; oy = oy * 0.45 + n0() * J
            let b0 = place(st.parts[0][0]), z = min(1, 0.45 + st.length)
            let a0 = (x: b0.x + ox * z, y: b0.y + oy * z)
            if k == 0 { start = a0 } else {
                // 抬笔移动。抬得低就带出牵丝
                let dx = a0.x - pos.x, dy = a0.y - pos.y, d = hypot(dx, dy), pv = S[k - 1], q = pv.parts[pv.parts.count - 1]
                let e = q[q.count - 1], h0 = q[max(0, q.count - 6)]
                let da = abs((atan2(dy, dx) * 57.3 - atan2(e.y - h0.y, e.x - h0.x) * 57.3 + 900).truncatingRemainder(dividingBy: 360) - 180)
                let near = d < D * 0.6 && d > 0.03
                let chance = near ? M.clamp((link - 0.12) * (1.25 - d / (D * 0.75)) * (1.15 - 0.55 * da / 180), 0, 0.97) * M.clamp(1.7 - dense * 0.1, 0.35, 1) : 0
                let linked = R() < chance, lift = linked ? 0.56 + R() * 0.34 + (da > 110 ? 0.04 : 0) : 3.4
                let bow = (R() < 0.5 ? -1.0 : 1.0) * (0.03 + R() * 0.07), T = (0.07 + 0.13 * d.squareRoot()) / v * (linked ? 1 : 1.15)
                let over = linked ? T0 * (0.05 + 0.45 * M.clamp(pv.flick * (0.4 + 0.45 * v), 0.02, 1)) : T0 * 0.03
                let g = (0...12).map { i -> InkPoint in
                    let u = Double(i) / 12, b = sin(.pi * u) * bow
                    return InkPoint(x: dx * u - dy * b, y: dy * u + dx * b, w: 1)
                }
                A[A.count - 1].linked = linked
                let t0 = t - min(over, T * 0.75)
                A.append(M.Push(p: g, T: T, t0: t0, air: lift, linked: linked))
                t = t0 + T - min(T * 0.22, 0.02) * (0.6 + v * 0.6)
            }
            let i0 = A.count
            pos = a0
            for (i, p) in st.parts.enumerated() {
                let L = M.length(p), n = p.count - 1
                let sl = st.spread.map { min(0.13, $0.length * 0.0022) } ?? 0.052, sa = st.spread.map { min(0.1, 0.012 + $0.angle * 0.0022) } ?? (0.026 + 0.03 * exp(-L * 5))
                let k1 = 1 + n0() * sl * calm + dv * (L > 0.25 ? 0.05 : -0.03), th = n0() * sa * calm, bg = n0() * 0.034 * L
                let C = cos(th) * k1, Z = sin(th) * k1, b = place(p[0])
                var q = p.map { e -> InkPoint in let m = place(e), x = m.x - b.x, y = m.y - b.y; return InkPoint(x: x * C - y * Z, y: x * Z + y * C, w: e.w) }
                let e = q[n], h = hypot(e.x, e.y), el = h == 0 ? 1 : h
                for j in q.indices { let w = sin(.pi * Double(j) / Double(n)) * bg; q[j].x -= e.y / el * w; q[j].y += e.x / el * w }
                let T = (0.065 + 0.215 * L.squareRoot()) / v * (1 + n0() * 0.06)
                if i > 0 { t -= min(T, T0) * M.clamp(0.14 + 0.42 * dv + n0() * 0.05, 0.05, 0.48) }
                A.append(M.Push(p: q, T: T, t0: t, L: L))
                t += T; T0 = T; pos = (pos.x + e.x, pos.y + e.y)
            }
            A[i0].first = max(1e-6, A[i0].L)
            let j = A.count - 1
            A[j].last = true; A[j].foot = st.heavyFoot
            let r1 = R(), r2 = R(), r3 = R()
            A[j].f = real ? 0 : M.clamp(st.flick * (0.7 + 0.3 * r1) + dv * 0.22 + (st.flick < 0.3 ? r2 * r3 * 0.5 : 0) + n0() * 0.04, 0, 1) * min(1, 0.35 + style.tip * 0.65)
        }

        // 按时间叠加
        let te = A.map(\.end).max() ?? 0, dt = 0.0034
        var P: [(x: Double, y: Double, f: Double, w: Double, foot: Double)] = []
        P.reserveCapacity(Int(te / dt) + 4)
        var bx = start.x, by = start.y, lo = 0, x = -0.002
        while x <= te + dt {
            while lo < A.count, x >= A[lo].end { let e = A[lo].p[A[lo].p.count - 1]; bx += e.x; by += e.y; lo += 1 }
            var X = bx, Y = by, f = 1.0, wf = 1.0, foot = 0.0
            if lo > 0, lo < A.count, A[lo - 1].last, !A[lo - 1].linked { f = A[lo].air > 0 && A[lo - 1].f > 0.4 ? 0 : 1 }
            var i = lo
            while i < A.count {
                let a = A[i], u = (x - a.t0) / a.T
                if u <= 0 { if i > lo + 2 { break }; i += 1; continue }
                let F = a.last ? a.f * 0.85 : 0, g = min(1, u), s = (1 - F) * M.ease(g) + F * (1.5 * g * g - 0.5 * g * g * g)
                let y = s * Double(a.p.count - 1), j = max(0, min(a.p.count - 2, Int(y))), w = y - Double(j), p = a.p[j], q = a.p[j + 1]
                X += p.x + (q.x - p.x) * w; Y += p.y + (q.y - p.y) * w
                i += 1
                guard u < 1 else { continue }
                if a.air > 0 { f -= a.air * pow(sin(.pi * u), 0.78); continue }
                wf = p.w + (q.w - p.w) * w
                if a.first > 0, !real, s * a.first < 0.03 { f -= 0.35 * (1 - s * a.first / 0.03) }
                if a.last, !a.linked {
                    let m = min(0.62, (0.1 + 0.2 * a.f) / max(a.L, 1e-6)), z = M.clamp((s - 1 + m) / m, 0, 1)
                    f -= a.f * pow(z, a.foot ? 1.7 : 1.15)
                    if a.foot { let e = ((1 - s) * a.L - 0.17) / 0.09; foot = 0.5 * min(1.4, style.tip) * exp(-e * e) }
                }
            }
            P.append((X, Y, max(0, f), wf, foot))
            x += dt
        }

        // 速度 → 粗细；抬笔处断开
        var sp = 0.0, w = 0.9, out: [[InkPoint]] = [], line: [InkPoint] = []
        let tip = min(1.5, style.tip)
        for i in 1..<max(1, P.count) {
            let a = P[i - 1], b = P[i], dy = b.y - a.y, d = hypot(b.x - a.x, dy)
            sp += (d / dt - sp) * 0.24
            let dir = d > 1e-5 ? abs(dy) / d : 0.5, slow = 1 / (1 + pow(sp / (3.4 * v), 1.3))
            let g = real ? (0.8 + 0.3 * slow) * b.w : (1 + (0.55 + 0.5 * slow - 0.85) * tip) * (1 + (0.82 + 0.32 * dir - 1) * tip) * (1 + (b.w - 1) * 0.45)
            w += (g - w) * 0.28
            let q = w * (real ? 1 : weight) * (1 + b.foot) * pow(min(1, b.f), 0.9)
            if q < 0.07 { if line.count > 1 { out.append(line) }; line = [] } else { line.append(InkPoint(x: b.x, y: b.y, w: q)) }
        }
        if line.count > 1 { out.append(line) }
        return out
    }

    /// 按当前快慢写一个字
    func rewrite(_ g: Glyph) -> [[InkPoint]] {
        let m = style.mess
        tempo = Motor.clamp(tempo + (1.02 - tempo) * 0.14 + N() * 0.17 * m, 0.72, 1.6)
        let p = perform(g.staged, speed: tempo, link: g.linkable ? (tempo - 0.6) * 1.05 * style.link : 0, amount: 0.35 + m * 0.42, real: g.isReal)
        return p.isEmpty ? g.strokes.map(\.points) : p
    }
}
