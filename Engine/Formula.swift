import Foundation

/// LaTeX 子集 → 手写公式
extension Writer {
    enum Kind { case ord, rel, bin, punct, big, fn, space }
    struct Atom { var b: Box; var t: Kind; var c: String? = nil; var lim = false; var frac = false }

    static func tokenize(_ s: String) -> [String] {
        var o: [String] = []
        let u = Array(s.unicodeScalars)
        func letter(_ c: UnicodeScalar) -> Bool { (65...90).contains(c.value) || (97...122).contains(c.value) }
        var i = 0
        while i < u.count {
            var t = String(u[i])
            if u[i] == "\\" {
                i += 1
                guard i < u.count else { break }
                t.unicodeScalars.append(u[i])
                if letter(u[i]) { while i + 1 < u.count, letter(u[i + 1]) { i += 1; t.unicodeScalars.append(u[i]) } }
            } else if u[i].properties.isWhitespace {
                while i + 1 < u.count, u[i + 1].properties.isWhitespace { i += 1; t.unicodeScalars.append(u[i]) }
            }
            o.append(t); i += 1
        }
        return o
    }

    private var cur: String? { pos < tokens.count ? tokens[pos] : nil }
    private func skipSpace() { while let t = cur, t.first!.isWhitespace { pos += 1 } }
    private func next() -> String { defer { pos += 1 }; return cur ?? "" }

    private func raw() -> String {
        skipSpace()
        if cur != "{" { return next() }
        var n = 1, o = ""
        pos += 1
        while let t = cur {
            pos += 1
            if t == "{" { n += 1 }
            if t == "}" { n -= 1; if n == 0 { break } }
            o += t
        }
        return o
    }
    private func arg(_ dp: Bool) -> Box {
        skipSpace()
        if cur == "{" { pos += 1; let b = join(list(dp, ["}"])); pos += 1; return b }
        return atom(dp)?.b ?? Box()
    }
    private func delimiter() -> String {
        skipSpace()
        let t = next()
        return Self.delimiters[t] ?? t
    }
    static let delimiters = ["\\{": "{", "\\}": "}", "\\|": "‖", "\\lbrace": "{", "\\rbrace": "}", "\\langle": "⟨", "\\rangle": "⟩", "\\lvert": "|", "\\rvert": "|", "\\vert": "|"]

    /// 一种字迹画长线条的习惯：-1…1，自己的笔迹是 0
    private func trait(_ i: Int) -> Double { style.hand.map { BoneShelf.hit("m\(i)" + $0.a, $0.k) * 2 - 1 } ?? 0 }
    private func knob(_ n: String) -> Double { style.hand?.p[n] ?? 0 }
    private var tilt: Double { style.hand == nil ? 0 : -(knob("rise") * 0.04 + trait(0) * 0.025) }

    /// 拉高的括号：高 h，底在 lo
    private func paren(_ c: String, _ h: Double, _ lo: Double) -> Box { tagged(bracket(c, h, lo)) }
    private func bracket(_ c: String, _ h: Double, _ lo: Double) -> Box {
        let t = lo - h, w = min(0.12 + h * 0.08, 0.3)
        var p: [[Double]], W: Double
        switch c {
        case "(": W = w; p = [[w, t, 0.03 + w * 0.15, t + h * 0.28, 0.03, t + h * 0.55, 0.03 + w * 0.2, t + h * 0.82, w, lo]]
        case ")": W = w; p = [[0.02, t, w * 0.85, t + h * 0.25, w, t + h * 0.5, w * 0.8, t + h * 0.8, 0.02, lo]]
        case "[": W = 0.22; p = [[0.2, t, 0.03, t + 0.01], [0.03, t + 0.01, 0.04, lo], [0.04, lo, 0.22, lo - 0.01]]
        case "]": W = 0.22; p = [[0.02, t, 0.2, t + 0.01], [0.2, t + 0.01, 0.19, lo], [0.19, lo, 0.01, lo - 0.01]]
        case "{": W = 0.26; p = [[0.24, t, 0.13, t + h * 0.06, 0.12, t + h * 0.4, 0.02, t + h * 0.5, 0.12, t + h * 0.6, 0.13, lo - h * 0.06, 0.25, lo]]
        case "}": W = 0.26; p = [[0.02, t, 0.13, t + h * 0.06, 0.13, t + h * 0.4, 0.24, t + h * 0.5, 0.13, t + h * 0.6, 0.13, lo - h * 0.06, 0.02, lo]]
        case "|": W = 0.07; p = [[0.04, t, 0.03, lo]]
        case "‖": W = 0.19; p = [[0.04, t, 0.03, lo], [0.16, t, 0.15, lo]]
        default: return Box()
        }
        if style.hand != nil, c != "|", c != "‖" {
            let k = 1 + trait(6) * 0.3, s = knob("slant") * 0.1 + trait(7) * 0.04
            p = p.map { q in q.indices.map { i in i % 2 == 1 ? q[i] : W / 2 + (q[i] - W / 2) * k - s * (q[i + 1] - t - h / 2) / max(1, h) } }
        }
        return Box(w: W, a: -t, d: lo, items: p.map { curve(wobble($0, 0.012)) })
    }
    private func fence(_ l: String, _ b: Box, _ r: String) -> Box {
        let a = max(b.a, 0.6) + 0.05, d = max(b.d, 0.14) + 0.05, tall = a + d > 1.02
        func f(_ c: String) -> Box {
            if c == "." || c.isEmpty { return Box() }
            return tall || c == "{" || c == "}" || c == "‖" ? paren(c, a + d, d) : char(c)
        }
        var B = Box()
        B.add(f(l)); B.add(b, gap: spread(0.07)); B.add(f(r), gap: spread(0.07))
        return B
    }

    private func fraction(_ n: Box, _ d: Box, _ s: Double) -> Box {
        // 分子分母各有各的大小，不一定居中；横线有长有短，有时压得近有时离得远
        let m = style.mess, q = loosely, sn = s * (1 + G() * 0.11 * q), sd = s * (1 + G() * 0.11 * q)
        let W = max(n.w * sn, d.w * sd), w = W + 0.16 + (R() * 0.34 - 0.1) * q
        let tl = tilt * min(1, 2.5 / w) * w + G() * 0.06 * q * min(w, 2), bw = trait(1) * 0.03 + G() * 0.012 * q
        let up = mathAxis - max(0.04, 0.11 * (1 + G() * 0.45 * q)) - n.d * sn, dn = mathAxis + max(0.04, 0.12 * (1 + G() * 0.45 * q)) + d.a * sd
        let ln = G() * min(0.035, 0.08 / max(n.w, 0.1)) * q, ld = G() * min(0.035, 0.08 / max(d.w, 0.1)) * q
        /// 往哪边偏，窄的那个可以偏得多一些
        func off(_ v: Double) -> Double { max(-0.03, min(w - v + 0.03, (w - v) / 2 + G() * min(0.32, 0.06 + (w - v) * 0.34) * q)) }
        let xn = off(n.w * sn), xd = off(d.w * sd)
        var B = Box(w: w, a: n.a * sn - up, d: d.d * sd + dn)
        B.items += n.leaned(ln).shifted(xn, up, sn)
        B.items += d.leaned(ld).shifted(xd, dn, sd)
        let x0 = -N() * 0.05 * m, y0 = mathAxis + 0.012 + N() * 0.02 * m - tl / 2
        let x1 = w * (0.3 + R() * 0.15), y1 = mathAxis + N() * 0.022 * m - tl / 6 + bw
        let x2 = w * (0.65 + R() * 0.15), y2 = mathAxis + N() * 0.022 * m + tl / 6 + bw
        let x3 = w + N() * 0.06 * m, y3 = mathAxis - 0.015 - R() * 0.04 * m + tl / 2
        B.items.append(pen([Knot(x: x0, y: y0, w: 0.85), Knot(x: x1, y: y1, w: 1.05), Knot(x: x2, y: y2, w: 1), Knot(x: x3, y: y3, w: 0.7)], 0.008))
        return B
    }

    private func root(_ b: Box, _ n: Box?) -> Box {
        let m = 0.5 + style.mess * 0.5
        func j(_ k: Double) -> Double { G() * k * m }
        let q = loosely, a = b.a + 0.19 + (R() - 0.45) * 0.15 * q, d = max(b.d, 0.03) + j(0.03)
        let x = n.map { max(0, $0.w * 0.5 - 0.14) } ?? 0, h = a + d
        let sl = min(0.2, h * 0.09) * (0.7 + R() * 0.7) * (1 + trait(4) * 0.4), w = 0.42 + b.w + sl
        let lean = min(0.12, h * 0.06) * (R() < 0.75 ? 1 : -0.6)
        var B = Box(w: x + w + 0.03, a: a + 0.05, d: d)
        if let n { B.items += n.shifted(0, -h * 0.5 + d - 0.1, 0.5) }
        let y0 = d - min(0.42, h * 0.42) * (1 + trait(2) * 0.4 + G() * 0.22 * q) + j(0.05), bx = x + 0.15 + trait(3) * 0.035 + j(0.02), tx = x + 0.28 + sl + j(0.02)
        let top = -a + j(0.025), e = x + w + (R() - 0.6) * min(0.5, 0.16 + b.w * 0.12) * q // 横线有时盖不满，有时多出来一截
        let drift = max(-0.16, min(0.06, (-0.018 + G() * 0.04) * m * min(b.w, 4) + tilt * min(b.w, 4) * 0.8))
        let side = R() < 0.5 ? -1.0 : 1.0, sag = side * (0.02 + R() * 0.035) * m, ph = R() * 1.2
        var C: [Knot] = []
        func k(_ x: Double, _ y: Double, _ w: Double, _ sharp: Bool = false) { C.append(Knot(x: x, y: y, w: w, sharp: sharp)) }
        do { let p = x - 0.02 - max(0, trait(5)) * 0.04 + j(0.02), q = y0 + 0.07 + j(0.02); k(p, q, 0.65) }
        do { let p = x + 0.05, q = y0 + j(0.02); k(p, q, 0.95, R() < 0.6) }
        do { let p = x + 0.1 + j(0.012), q = (y0 + d) / 2 + j(0.03); k(p, q, 1.1) }
        k(bx, d + j(0.02), 1.12, knob("round") < 0.45)
        k(bx + (tx - bx) * 0.42 - lean * 0.5 + trait(6) * 0.03 + j(0.012), d - h * 0.5, 0.9)
        do { let p = tx - 0.015 - R() * 0.02, q = top + 0.07 + R() * 0.05; k(p, q, 0.85) }
        do { let p = tx + 0.05 + R() * 0.05, q = top - R() * 0.02; k(p, q, 0.95) }
        let K = max(1, (b.w / 1.1 + 0.5).rounded(.down))
        for t in 1...Int(K) {
            let u = Double(t) / (K + 0.6)
            let y = top + drift * Double(t) / K + sag * sin(ph + u * (K > 2 ? 4.4 : 3.1)) + j(0.014)
            k(tx + 0.05 + (e - tx - 0.05) * u, y, 1 + j(0.09))
        }
        k(e, top + drift + j(0.015), 0.7)
        if R() < (trait(5) > 0.2 ? 1 : trait(5) < -0.2 ? 0 : 0.35) { k(e + 0.015, top + drift + 0.05 + R() * 0.04, 0.55) }
        B.items.append(pen(C, 0.015))
        B.items += b.leaned(G() * min(0.02, 0.05 / max(b.w, 0.1)) * q).shifted(x + 0.35 + sl * 0.75 + G() * 0.035 * q, 0)
        return B
    }

    private func boxed(_ b: Box) -> Box {
        let q = 0.2, t = -max(b.a, 0.6) - 0.22, e = max(b.d, 0.12) + 0.22, w = b.w + q * 2, tl = tilt * min(w, 3) * 0.5, ov = trait(7) * 0.05
        var B = Box(w: w, a: -t, d: e, items: b.shifted(q, 0))
        func u() -> Double { G() * 0.022 * style.mess }
        func k(_ x: Double, _ y: Double, _ w: Double) -> Knot { Knot(x: x, y: y, w: w) }
        let sides = [
            [k(-0.03 - ov, t + 0.03 + u() - tl / 2, 0.8), k(w * 0.33, t + u() - tl / 6, 1), k(w * 0.68, t + u() + tl / 6, 1), k(w + 0.06 + ov, t - 0.04 + u() + tl / 2, 0.8)],
            [k(w + u(), t - 0.09 - ov, 0.85), k(w + 0.02 + u(), (t + e) / 2, 1), k(w + u(), e + 0.06 + ov, 0.8)],
            [k(w + 0.05 + ov, e - 0.01 + u() + tl / 2, 0.85), k(w * 0.64, e + u() + tl / 6, 1), k(w * 0.3, e + u() - tl / 6, 1), k(-0.06 - ov, e + 0.03 + u() - tl / 2, 0.75)],
            [k(u(), e + 0.07 + ov, 0.8), k(-0.015 + u(), (t + e) / 2, 1), k(0.01 + u(), t - 0.05 - ov, 0.85)],
        ]
        for s in sides { B.items.append(pen(s, 0.012)) }
        return B
    }

    private func grid(_ env: String, _ dp: Bool) -> Box {
        var rows: [[Box]] = [[]], guardN = 0
        while pos < tokens.count, guardN < 500 {
            guardN += 1
            let c = join(list(dp, ["&", "\\\\", "\\end"])), t = next()
            rows[rows.count - 1].append(c)
            if t == "\\\\" { rows.append([]) } else if t != "&" { break }
        }
        _ = raw()
        if rows.last!.count == 1, rows.last![0].items.isEmpty { rows.removeLast() }
        let n = max(1, rows.map(\.count).max() ?? 1), al = env.contains("align") || env.contains("split")
        let cw = (0..<n).map { i in max(0, rows.map { i < $0.count ? $0[i].w : 0 }.max() ?? 0) }
        var y = 0.0, ys: [Double] = []
        for (i, r) in rows.enumerated() {
            let a = max(0.5, r.map(\.a).max() ?? 0), d = max(0.12, r.map(\.d).max() ?? 0)
            y += i > 0 ? a + max(0.12, 0.28 + G() * 0.08 * loosely) : a
            ys.append(y); y += d
        }
        let top = mathAxis - y / 2, sep = al ? 0.1 : 0.5
        var B = Box(w: cw.reduce(0, +) + Double(n - 1) * sep, a: -top, d: top + y)
        for (i, r) in rows.enumerated() {
            var x = 0.0
            for (k, c) in r.enumerated() {
                let o = env == "cases" ? 0 : al ? (k % 2 == 1 ? 0 : cw[k] - c.w) : (cw[k] - c.w) / 2
                B.items += c.shifted(x + o + G() * (al ? 0.03 : 0.08) * loosely, top + ys[i] + G() * 0.03 * loosely)
                x += cw[k] + sep
            }
        }
        switch env {
        case "cases": return fence("{", B, ".")
        case "pmatrix": return fence("(", B, ")")
        case "bmatrix": return fence("[", B, "]")
        case "vmatrix": return fence("|", B, "|")
        default: return B
        }
    }

    private func accent(_ n: String, _ dp: Bool) -> Box {
        var b = arg(dp)
        let y = -b.a - 0.1, w = b.w, M = w / 2, q = style.mess
        // 没单独写过向量箭头时，拿写过的 → 来用
        let own = n == "vec" ? pick("\u{20d7}") ?? pick("→") : nil
        if n == "vec", own == nil, style.hand == nil, !missing.contains("\u{20d7}") { missing.append("\u{20d7}") }
        if n == "vec", let g = own ?? standIn("→") {
            let v = build(vary(g, 0.35 + q * 0.3)), W0 = max(0.42, min(w + 0.06, 1.1))
            let z = min(W0 / v.w / 0.82, 0.24 / (v.b - v.t)), ax = min(2.2, W0 / v.w / z), h = (v.b - v.t) * z, cy = -b.a - 0.085 - h / 2
            let x = (w - W0) / 2 + 0.03 + N() * 0.03 * q, yy = cy + N() * 0.02 * q - (v.t + v.b) / 2 * z
            b.items.append(Item(x: x, y: yy, r: N() * 0.05 * q, z: z, aspect: ax, mark: .pen(v.polys, dx: v.dx)))
            b.a += 0.07 + h
            return b
        }
        let hw = 0.12 * (1 + trait(8) * 0.35), hh = 0.12 * (1 + trait(9) * 0.4), tw = 1 + trait(8) * 0.3, ta = 0.035 * (1 + trait(9) * 0.5)
        let dl = trait(9) * 0.02, tb = tilt * min(w, 3) * 0.5
        let p: [[Double]]
        switch n {
        case "hat": p = [[M - hw, y + 0.04, M + trait(2) * 0.04, y + 0.04 - hh, M + hw, y + 0.04]]
        case "vec": p = [[0, y, w + 0.04, y - 0.01], [w - 0.07, y - 0.08, w + 0.05, y, w - 0.07, y + 0.07]]
        case "dot": p = [[M, y, M + 0.02 + dl, y + 0.01 + dl]]
        case "ddot": p = [[M - 0.08, y, M - 0.06 + dl, y + 0.01 + dl], [M + 0.07, y, M + 0.09 + dl, y + 0.01 + dl]]
        case "tilde": p = [[M - 0.14 * tw, y - 0.015 + ta, M - 0.05 * tw, y - 0.015 - ta, M + 0.05 * tw, y - 0.015 + ta, M + 0.14 * tw, y - 0.015 - ta]]
        case "underline": p = [[0, b.d + 0.1 - tb, w, b.d + 0.09 + tb]]
        default: p = [[0, y - tb, w, y - 0.01 + tb]]
        }
        for s in p { b.items.append(curve(wobble(s, 0.01))) }
        if n == "underline" { b.d += 0.14 } else { b.a += 0.18 }
        return b
    }

    private func symbol(_ c: String) -> Atom {
        Atom(b: char(c), t: Symbols.relations.contains(c) ? .rel : Symbols.binaries.contains(c) ? .bin : .ord, c: c)
    }

    private func atom(_ dp: Bool) -> Atom? {
        skipSpace()
        guard let t = cur else { return nil }
        pos += 1
        if t == "{" { let b = join(list(dp, ["}"])); pos += 1; return Atom(b: b, t: .ord) }
        guard t.hasPrefix("\\") else {
            let c = Symbols.fold[t] ?? t
            var a = symbol(c)
            if a.t == .ord, c == "," || c == ";" { a.t = .punct }
            return a
        }
        let n = String(t.dropFirst())
        if let s = Symbols.big[n] {
            let b = char(s), L = n != "int" && n != "oint" && dp
            var B = Box(); B.add(b, k: L ? 1.15 : 1)
            return Atom(b: B, t: .big, lim: L)
        }
        if let c = Symbols.latex[n] { return symbol(c) }
        if Symbols.functions.contains(n) { return Atom(b: word(n), t: .fn, lim: Symbols.limits.contains(n)) }
        switch n {
        case "iint":
            var B = Box(); B.add(char("∫")); B.add(char("∫"), gap: -0.14)
            return Atom(b: B, t: .big)
        case "frac", "dfrac", "tfrac":
            let s = n == "dfrac" || (dp && n != "tfrac") ? 0.92 : 0.74, a = arg(false), b = arg(false)
            return Atom(b: fraction(a, b, s), t: .ord, frac: true)
        case "sqrt":
            var k: Box?
            skipSpace()
            if cur == "[" { pos += 1; k = join(list(false, ["]"])); pos += 1 }
            return Atom(b: root(arg(dp), k), t: .ord)
        case "boxed": return Atom(b: boxed(arg(dp)), t: .ord)
        case "left":
            let l = delimiter(), b = join(list(dp, ["\\right"]))
            pos += 1
            return Atom(b: fence(l, b, delimiter()), t: .ord)
        case "begin":
            let e = raw().replacingOccurrences(of: "*", with: "")
            if e == "array" { _ = raw() }
            return Atom(b: grid(e, dp), t: .ord)
        case "text", "mathrm", "mbox", "textrm", "operatorname", "mathbf", "textbf":
            var B = Box()
            for u in raw().unicodeScalars {
                let c = String(u)
                if c == " " { B.w += 0.25 } else { B.add(char(c), gap: isHan(c) ? style.gap : 0.045) }
            }
            return Atom(b: B, t: .ord)
        case "overline", "bar", "hat", "vec", "dot", "ddot", "tilde", "underline": return Atom(b: accent(n, dp), t: .ord)
        case "{", "}": return Atom(b: paren(n, 0.86, 0.14), t: .ord)
        case "|": return Atom(b: paren("‖", 0.86, 0.14), t: .ord)
        case "displaystyle", "limits", "nolimits", "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr": return Atom(b: Box(), t: .space)
        default:
            if let s = Symbols.spaces[n] { return Atom(b: Box(w: s), t: .space) }
            return Atom(b: word(n), t: .ord)
        }
    }

    private func list(_ dp: Bool, _ end: Set<String>) -> [Atom] {
        var L: [Atom] = [], g = 0
        let stops: Set<String> = ["}", "&", "\\\\", "\\right", "\\end"]
        while pos < tokens.count, g < 3000 {
            g += 1
            skipSpace()
            guard let t = cur, !end.contains(t) else { break }
            if stops.contains(t) { if end.isEmpty { pos += 1; continue }; break }
            guard var a = t == "^" || t == "_" ? Atom(b: Box(), t: .ord) : atom(dp) else { break }
            var up: Box?, dn: Box?
            while true {
                skipSpace()
                if cur == "^" { pos += 1; up = arg(false) } else if cur == "_" { pos += 1; dn = arg(false) } else { break }
            }
            if up != nil || dn != nil { a.b = script(a, up, dn) }
            L.append(a)
        }
        for i in L.indices where L[i].t == .bin {
            if i == 0 || [.rel, .bin, .punct].contains(L[i - 1].t) || "([{|".contains(L[i - 1].c ?? "!") { L[i].t = .ord }
        }
        return L
    }

    private func script(_ a: Atom, _ up: Box?, _ dn: Box?) -> Box {
        // 角标每次大小、高低、歪斜都不同
        let b = a.b, m = loosely, su = max(0.48, 0.62 * (1 + G() * 0.2 * m)), sd = max(0.48, 0.62 * (1 + G() * 0.2 * m))
        let ux = G() * m, uy = G() * m, ur = G() * 0.08 * m, dx = G() * m, dy = G() * m, dr = G() * 0.07 * m
        var B = Box()
        if a.lim {
            let w = max(b.w, (up?.w ?? 0) * su, (dn?.w ?? 0) * sd)
            B = Box(w: w, a: b.a, d: b.d, items: b.shifted((w - b.w) / 2, 0))
            if let up { let y = -b.a - max(0.04, 0.1 + uy * 0.05) - up.d * su; B.items += up.leaned(ur).shifted((w - up.w * su) / 2 + ux * 0.07, y, su); B.a = -y + up.a * su }
            if let dn { let y = b.d + max(0.05, 0.12 + dy * 0.05) + dn.a * sd; B.items += dn.leaned(dr).shifted((w - dn.w * sd) / 2 + dx * 0.09, y, sd); B.d = y + dn.d * sd }
            return B
        }
        B.add(b)
        let x = B.w + (b.w > 0 ? 0.05 : 0), big = a.t == .big
        var w = x
        if let up {
            let y = min(-0.28, min(-0.36, -(b.a - 0.22)) + uy * (big ? 0.1 : 0.12)) - up.d * su - (dn != nil && !big ? 0.1 : 0), X = x + (big ? 0.06 + ux * 0.05 : max(-0.03, ux * 0.035))
            B.items += up.leaned(ur).shifted(X, y, su)
            w = max(w, X + up.w * su); B.a = max(B.a, -y + up.a * su)
        }
        if let dn {
            let y = (big ? b.d + 0.02 : max(0.16, min(b.d, 0.9) + 0.04)) + max(-0.09, dy * 0.09) + (up != nil ? 0.05 : 0), X = x + (big ? -0.12 + dx * 0.05 : max(-0.03, dx * 0.035))
            B.items += dn.leaned(dr).shifted(X, y, sd)
            w = max(w, X + dn.w * sd); B.d = max(B.d, y + dn.d * sd)
        }
        B.w = w
        return B
    }
    /// 排布的随意程度，跟着“潦草”走
    private var loosely: Double { min(style.mess, 1.6) }
    /// 一阵松一阵紧，公式里前后的间距连着变
    private func spread(_ v: Double) -> Double { easy = easy * 0.8 + N() * 0.85; return v * max(0.6, min(1.9, 1 + easy * 0.42 * loosely)) }
    /// 基线慢慢起伏
    private func float() -> Double { rise = rise * 0.72 + N() * 0.075 * loosely; return rise }
    private func gap(_ p: Atom?, _ q: Atom) -> Double {
        guard let p else { return 0 }
        if q.frac, "-+±∓".contains(p.c ?? "!") { return 0.19 }
        if p.frac, q.frac || q.t == .bin { return 0.17 }
        if p.t == .space || q.t == .space { return 0.02 }
        if p.t == .rel || q.t == .rel { return 0.17 }
        if p.t == .bin || q.t == .bin { return 0.11 }
        if p.t == .punct { return 0.2 }
        if p.t == .fn { return "([".contains(q.c ?? "!") ? 0.05 : 0.14 }
        return q.t == .fn || p.t == .big ? 0.12 : 0.06
    }
    private func join(_ L: [Atom]) -> Box {
        var B = Box()
        for (i, a) in L.enumerated() { if i > 0 { B.w += spread(gap(L[i - 1], a)) }; B.add(a.b, y: float()) }
        return B
    }

    /// 一整条公式，在关系符后面断开，方便换行
    func formula(_ src: String, display: Bool) -> [Box] {
        tokens = Self.tokenize(src); pos = 0
        var out: [Box] = [], B = Box(), pv: Atom?
        for a in list(display, []) {
            if pv != nil { B.w += spread(gap(pv, a)) }
            B.add(a.b, y: float()); pv = a
            if a.t == .rel || a.t == .punct { out.append(B); B = Box() }
        }
        if !B.items.isEmpty { out.append(B) }
        return out
    }
}
