import Foundation

/// 笔锋：按笔画走向决定起笔、行笔、转折和收笔的轻重
extension Writer {
    /// 越靠近笔尖越细
    static func sharp(_ d: Double, _ l: Double, _ m: Double) -> Double { d < l ? m + (1 - m) * pow(max(0, d) / l, 0.85) : 1 }
    /// 顿笔
    private static func press(_ d: Double, _ a: Double, _ c: Double = 0.045) -> Double {
        let q = (d - c) / 0.05
        return (1 + a * exp(-q * q)) * (d < 0.018 ? 0.82 + d * 10 : 1)
    }

    /// a 是笔画伸向端点的角度（向右 0，向下 90），L 是笔画长，hook 是离转折的距离
    private static func edge(_ a: Double, _ L: Double, _ hook: Double) -> (Double) -> Double {
        if hook > 0 { let l = min(hook, 0.2); return { sharp($0, l, 0.12) } }
        if a > 105, a <= 163 { let l = min(0.42, L * 0.7); return { sharp($0, l, 0.1) } }      // 撇尾
        if a > 22, a <= 75 {                                                                      // 捺脚、点
            if L > 0.28 { return { d in let q = (d - 0.19) / 0.09; return sharp(d, 0.17, 0.08) * (1 + 0.6 * exp(-q * q)) } }
            return { press($0, 0.6, 0.06) }
        }
        if a > 75, a <= 105 { return L > 0.4 ? { sharp($0, 0.2, 0.22) } : { press($0, 0.2) } }    // 竖尾
        if a < -105, a >= -158 { return { sharp($0, 0.13, 0.38) } }                               // 捺头、点头
        if a < -22, a >= -105 { return { press($0, 0.38) } }                                      // 撇头、竖头
        let k = abs(a) <= 22 ? 0.4 : 0.26                                                         // 横尾、横头
        return { press($0, k) }
    }

    /// real：轻重是手写板实际记下来的，只做平滑，不再大改
    func brush(_ p: [InkPoint], start: Bool, end: Bool, strength: Double = 1, real: Bool = false) -> [InkPoint] {
        let n = p.count, T = style.tip * strength
        guard n > 1 else { return p }
        var at = [0.0]
        for i in 1..<n { at.append(at[i - 1] + hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y)) }
        let L = at[n - 1]
        if L < 0.05 { return p.map { InkPoint(x: $0.x, y: $0.y, w: $0.w * (1 + 0.15 * T)) } }

        var turn = [Double](repeating: 0, count: n)
        for i in 1..<max(1, n - 1) {
            var a = i, b = i
            while a > 0, at[i] - at[a] < 0.05 { a -= 1 }
            while b < n - 1, at[b] - at[i] < 0.05 { b += 1 }
            let x = p[i].x - p[a].x, y = p[i].y - p[a].y, X = p[b].x - p[i].x, Y = p[b].y - p[i].y
            let m = hypot(x, y) * hypot(X, Y)
            turn[i] = 1 - (x * X + y * Y) / (m == 0 ? 1 : m)
        }
        let corner = (0..<n).map { i in i > 0 && i < n - 1 && turn[i] > 0.45 && turn[i] >= turn[i - 1] && turn[i] > turn[i + 1] }
        let corners = (0..<n).filter { corner[$0] }.map { at[$0] }

        // 平滑曲线重新取点；d 是沿笔画走过的长度
        var Q: [(x: Double, y: Double, w: Double, d: Double)] = []
        for i in 0..<(n - 1) {
            let b = p[i], c = p[i + 1], l = at[i + 1] - at[i]
            let a: InkPoint? = i == 0 || corner[i] ? nil : p[i - 1], f: InkPoint? = i + 2 >= n || corner[i + 1] ? nil : p[i + 2]
            let la = i > 0 ? at[i] - at[i - 1] : l, lf = i + 2 < n ? at[i + 2] - at[i + 1] : l
            let mb = min(1, 2 * l / max(1e-9, l + la)), mc = min(1, 2 * l / max(1e-9, l + lf)), m = max(1, Int((l / 0.022).rounded(.up)))
            func tangents(_ k: KeyPath<InkPoint, Double>) -> (Double, Double) {
                let s = c[keyPath: k] - b[keyPath: k]
                return (a.map { (c[keyPath: k] - $0[keyPath: k]) * 0.5 * mb } ?? s, f.map { ($0[keyPath: k] - b[keyPath: k]) * 0.5 * mc } ?? s)
            }
            let tx = tangents(\.x), ty = tangents(\.y)
            for j in (i > 0 ? 1 : 0)...m {
                let u = Double(j) / Double(m), h = u * u * (3 - 2 * u), g1 = u * (1 - u) * (1 - u), g2 = -u * u * (1 - u)
                Q.append((b.x + (c.x - b.x) * h + tx.0 * g1 + tx.1 * g2, b.y + (c.y - b.y) * h + ty.0 * g1 + ty.1 * g2, b.w + (c.w - b.w) * u, at[i] + l * u))
            }
        }

        func shape(_ tail: Bool) -> ((Double) -> Double)? {
            let o = tail ? p[n - 1] : p[0]
            var j = tail ? n - 2 : 1
            if tail { while j > 0, L - at[j] < 0.09 { j -= 1 } } else { while j < n - 1, at[j] < 0.09 { j += 1 } }
            let a = atan2(o.y - p[j].y, o.x - p[j].x) * 57.3
            var hook = 0.0
            if let c = tail ? corners.last : corners.first { let d = tail ? L - c : c; if d < 0.3, L - d > 0.12 { hook = d } }
            if real, o.w < 0.5 || (!(hook > 0 && tail) && !(a > 22 && a <= 163) && abs(a) > 22) { return nil }
            return Self.edge(a, L, hook)
        }
        let head = start ? shape(false) : nil, tail = end ? shape(true) : nil, cap = min(T, 1.15)
        return Q.indices.map { i in
            let q = Q[i], a = Q[max(0, i - 1)], b = Q[min(Q.count - 1, i + 1)], X = b.x - a.x, Y = b.y - a.y, l = hypot(X, Y)
            let v = abs(Y) / (l == 0 ? 1 : l)
            // 竖重横轻，撇再轻一点
            let body = real ? 1 : 0.76 + 0.42 * v - (X * Y < 0 ? 0.1 * v : 0)
            var g = 1 + (body - 1) * T
            for c in corners { let k = (q.d - c) / 0.045; g *= 1 + (real ? 0.06 : 0.24) * T * exp(-k * k) }
            if let head { g *= max(0.06, 1 + (head(q.d) - 1) * cap) }
            if let tail { g *= max(0.06, 1 + (tail(L - q.d) - 1) * cap) }
            let w = real ? 1 + (q.w - 1) * min(T, 1.3) : T > 0 ? 1 + (q.w - 1) * (1 - 0.5 * min(1, T)) : q.w
            return InkPoint(x: q.x, y: q.y, w: max(0.09, w * g * (1 - 0.05 * T)))
        }
    }

    /// 真迹原样（带笔锋，不变形）
    func plain(_ g: Glyph) -> Built { build(g.strokes.map { brush($0.points, start: $0.sharpStart, end: $0.sharpEnd, strength: g.strength, real: $0.real) }, steps: 40) }
}

/// 手写板的笔：把一次落笔变成有轻重、有笔锋的笔画。坐标单位 em，时间单位毫秒
struct PadPen {
    private(set) var points: [InkPoint] = []
    private var speed = 0.002, weight = 0.95, last = 0.0
    private var log: [(t: Double, d: Double)] = []
    /// 直接写在纸上时字很小，手其实走得一样快：按屏幕上的距离算快慢
    var reach = 1.0

    /// force：有压感的笔给 0…1，手指给 nil
    mutating func begin(_ x: Double, _ y: Double, time: Double, force: Double?) {
        speed = 0.002; weight = force == nil ? 0.95 : 0.6; last = time; log = []
        points = [InkPoint(x: x, y: y, w: weight)]
    }
    mutating func move(_ x: Double, _ y: Double, time: Double, force: Double?) {
        guard let q = points.last else { return }
        let d = hypot(x - q.x, y - q.y)
        guard d > 0.006 else { return }
        let dt = max(1, time - last)
        speed += (d * reach / dt - speed) * min(1, dt / 28)
        last = time; log.append((time, d * reach))
        // 慢则重，快则轻
        let w = force.map { 0.3 + 1.25 * pow($0, 0.8) } ?? 0.4 + 0.86 / (1 + pow(speed / 0.0026, 1.25))
        weight += (w - weight) * min(1, dt / (force == nil ? 36 : 14))
        points.append(InkPoint(x: x, y: y, w: max(0.3, min(1.45, weight))))
    }
    /// 正在写的样子
    var draft: [InkPoint] { Self.tidy(points) }

    /// 抬笔：甩出去就拉尖，停住就顿笔
    mutating func finish(time: Double) -> [InkPoint] {
        defer { points = [] }
        guard let o = points.first else { return [] }
        if points.count < 3 { let e = points.count > 1 ? points[1] : InkPoint(x: o.x + 0.012, y: o.y + 0.012, w: 1); return [o, e].map { InkPoint(x: $0.x, y: $0.y, w: 1.2) } }
        let a = Self.tidy(points), v = log.filter { time - $0.t < 45 }.reduce(0) { $0 + $1.d } / 45
        guard v > 0.0011, a.count > 1 else { return a }
        var L = 0.0
        for i in 1..<a.count { L += hypot(a[i].x - a[i - 1].x, a[i].y - a[i - 1].y) }
        let l = min(L * 0.5, 0.09 + v * 45)
        var out: [InkPoint] = [], d = 0.0
        for i in a.indices.reversed() {
            let q = a[i]
            if i < a.count - 1 {
                let n = a[i + 1], g = hypot(q.x - n.x, q.y - n.y), m = Int((g / 0.03).rounded(.up))
                if d < l, m > 1 { for j in 1..<m {
                    let u = Double(j) / Double(m)
                    out.append(InkPoint(x: n.x + (q.x - n.x) * u, y: n.y + (q.y - n.y) * u, w: (n.w + (q.w - n.w) * u) * Writer.sharp(d + g * u, l, 0.12)))
                } }
                d += g
            }
            out.append(InkPoint(x: q.x, y: q.y, w: q.w * Writer.sharp(d, l, 0.12)))
        }
        return out.reversed()
    }

    /// 去手抖，再抽掉多余的点
    static func tidy(_ p: [InkPoint]) -> [InkPoint] {
        let n = p.count
        guard n > 2 else { return p }
        var a = p
        for _ in 0..<3 { for i in 1..<(n - 1) {
            a[i].x = (a[i - 1].x + 2 * a[i].x + a[i + 1].x) / 4
            a[i].y = (a[i - 1].y + 2 * a[i].y + a[i + 1].y) / 4
            a[i].w = (a[i - 1].w + 2 * a[i].w + a[i + 1].w) / 4
        } }
        var keep = [Bool](repeating: false, count: n), todo = [(0, n - 1)]
        keep[0] = true; keep[n - 1] = true
        while let (i, j) = todo.popLast() {
            guard j > i + 1 else { continue }
            let o = a[i], X = a[j].x - o.x, Y = a[j].y - o.y, l2 = max(1e-12, X * X + Y * Y)
            var worst = 1.0, at = 0
            for k in (i + 1)..<j {
                let u = max(0, min(1, ((a[k].x - o.x) * X + (a[k].y - o.y) * Y) / l2))
                let e = max(hypot(a[k].x - o.x - X * u, a[k].y - o.y - Y * u) / 0.007, abs(a[k].w - o.w - (a[j].w - o.w) * u) / 0.09)
                if e > worst { worst = e; at = k }
            }
            if at > 0 { keep[at] = true; todo.append((i, at)); todo.append((at, j)) }
        }
        return a.indices.filter { keep[$0] }.map { a[$0] }
    }
}
