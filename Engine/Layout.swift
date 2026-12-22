import Foundation

struct RowKey: Hashable { var text: String; var seed, version: Int; var wide, gap, mess, tip, link: Double; var inside, title: Bool; var layout: PageLayout; var hand: Hand?; var gone = ""; var narrow = 0; var side = 0.0; var caption = 1; var number = 0 }
struct RowLine { var box: Box; var indent: Double; var head: Bool; var flat = false, mid = false; var headEnd: Double?; var chunks: [Chunk] = []; var still = false; var narrow: Double? = nil; var side = false }
struct RowResult { var lines: [RowLine]; var missing: [String]; var taken: [Taken] = []; var narrow = 0.0 }

extension Writer {
    struct Token { var key = ""; var f = ""; var b: Box? = nil; var g = 0.0; var space = 0.0; var afterDash = false, noBreak = false, han = false }
    struct Row { var text: String; var line: Int; var display = false; var lines = 1 }

    // MARK: 一行文字 → 小块
    func parse(_ line: String) -> [Token] {
        var o: [Token] = [], li = 0
        let u = Array(line.unicodeScalars)
        func sub(_ a: Int, _ b: Int) -> String { var s = String.UnicodeScalarView(); s.append(contentsOf: u[a..<b]); return String(s) }
        func letter(_ i: Int) -> Bool { i < u.count && ((65...90).contains(u[i].value) || (97...122).contains(u[i].value)) }
        func digit(_ i: Int) -> Bool { i < u.count && (48...57).contains(u[i].value) }
        func close(_ from: Int) -> Int? { var j = from; while j < u.count, u[j] != "$" { j += 1 }; return j < u.count && j > from ? j : nil }
        var i = 0
        while i < u.count {
            li += 1
            if u[i] == "$" {
                let dbl = i + 1 < u.count && u[i + 1] == "$", s = i + (dbl ? 2 : 1)
                if let e = close(s), !dbl || (e + 1 < u.count && u[e + 1] == "$") {
                    for (k, b) in formula(sub(s, e), display: dbl).enumerated() { o.append(Token(key: "\(li):\(k)", f: "\(li)", b: b, g: k > 0 ? 0.17 : 0.1 + style.gap * 0.6)) }
                    o.append(Token(space: max(0.02, 0.04 + style.gap * 0.6)))
                    i = e + (dbl ? 2 : 1)
                    continue
                }
            }
            if letter(i) || digit(i) {
                var e = i
                if letter(i) {
                    while letter(e) { e += 1 }
                    while e + 1 < u.count, u[e] == "'" || u[e] == "’" || u[e] == "-", letter(e + 1) { e += 1; while letter(e) { e += 1 } }
                } else {
                    while digit(e) { e += 1 }
                    if e < u.count, u[e] == ".", digit(e + 1) { e += 1; while digit(e) { e += 1 } }
                }
                let glued = o.last?.b != nil && o.last?.g == 0.1 // “1-1” 的横杠两边留空
                o.append(Token(key: "\(li):0", b: word(sub(i, e)), g: glued ? 0.13 : 0.08 + style.gap * 0.4, afterDash: glued))
                i = e
                continue
            }
            let c = String(u[i])
            i += 1
            if c == "²" || c == "³" {
                var B = Box(); B.add(char(c == "²" ? "2" : "3"), y: -0.36, k: 0.6)
                o.append(Token(key: "\(li):0", b: B, g: 0.04, noBreak: true))
            } else if u[i - 1].properties.isWhitespace {
                o.append(Token(space: c == "\t" ? 1.6 : c == "\u{3000}" ? 1 : 0.32))
            } else {
                let p = "，。、；：？！,.;:?!）)]》”".contains(c), b = char(c)
                o.append(Token(key: "\(li):0", b: b, g: p ? 0.04 + style.gap * 0.4 : c == "-" ? 0.1 : style.gap, noBreak: p, han: isHan(c)))
                if "，。；：？！,;:?!".contains(c) { o.append(Token(space: 0.16 + style.gap)) }
            }
        }
        for i in o.indices {
            guard var b = o[i].b else { continue }
            var n = -1, last = 0
            for j in b.items.indices { if b.items[j].tag == 0 || b.items[j].tag != last { n += 1 }; last = b.items[j].tag; b.items[j].piece = n }
            o[i].b = b
        }
        return o
    }

    /// 跟 parse 一样切开，只要文字。用来对出前后没变的部分
    private static let words = try! NSRegularExpression(pattern: #"\$\$[^$]+\$\$|\$[^$]+\$|[A-Za-z]+(?:['’-][A-Za-z]+)*|[0-9]+(?:\.[0-9]+)?|[\s\S]"#)
    static func lex(_ line: String) -> [String] {
        if line.hasPrefix("@draw") { return ["fig"] }
        let s = line as NSString
        return words.matches(in: line, range: NSRange(location: 0, length: s.length)).map { s.substring(with: $0.range) }
    }

    // MARK: 原文 → 行（把 $$…$$ 单独成行，并记住来自第几行）
    static func rows(_ text: String) -> [Row] {
        let u = Array(text.unicodeScalars.filter { $0 != "\r" })
        var out: [Row] = [], cur = String.UnicodeScalarView(), line = 0, i = 0, fresh = true
        func flush() { out.append(Row(text: String(cur), line: line)); cur = .init() }
        // 画图的几行收成一行：@draw … @end、```mermaid、单独的一段 <svg>
        func lineEnd(_ a: Int) -> Int { var j = a; while j < u.count, u[j] != "\n" { j += 1 }; return j }
        func str(_ a: Int, _ b: Int) -> String { var s = String.UnicodeScalarView(); s.append(contentsOf: u[a..<b]); return String(s) }
        func block(_ at: Int) -> (head: String, code: String, end: Int)? {
            let e = lineEnd(at), first = str(at, e), t = first.trimmingCharacters(in: .whitespaces)
            if t == "@fig1" || t == "@fig2" { return ("", String(t.dropFirst()), e) } // 早先的两张示意图，代码在 draw.js
            var stop: (String) -> Bool, head = "", from = e + 1, keep = false
            if t.hasPrefix("@draw") || t.hasPrefix("@画图") { head = String(t.dropFirst(t.hasPrefix("@draw") ? 5 : 3)); stop = { $0 == "@end" || $0 == "@完" } }
            else if ["```mermaid", "```svg", "```draw", "```xml"].contains(t) { stop = { $0 == "```" } }
            else if t.hasPrefix("<svg") { from = at; keep = true; stop = { $0.hasSuffix("</svg>") } }
            else { return nil }
            var j = from
            while j < u.count {
                let f = lineEnd(j)
                if stop(str(j, f).trimmingCharacters(in: .whitespaces)) { return (head, str(from, keep ? f : max(from, j - 1)), f) }
                j = f + 1
            }
            return nil
        }
        while i < u.count {
            if fresh, "@`<".unicodeScalars.contains(u[i]), let b = block(i) {
                let n = u[i..<b.end].filter { $0 == "\n" }.count
                out.append(Row(text: "@draw" + b.head + String(mark) + b.code.trimmingCharacters(in: .whitespacesAndNewlines), line: line, display: true, lines: n + 1))
                line += n; i = b.end; fresh = true
                if i < u.count { i += 1; line += 1 }
                if i >= u.count, u.last == "\n" { break }
                continue
            }
            if u[i] == "$", i + 1 < u.count, u[i + 1] == "$" {
                var e = i + 2
                while e + 1 < u.count, !(u[e] == "$" && u[e + 1] == "$") { e += 1 }
                if e + 1 < u.count, e > i + 2 {
                    if !fresh { flush() }
                    var m = String.UnicodeScalarView(), n = 0
                    for c in u[(i + 2)..<e] { if c == "\n" { n += 1; m.append(" ") } else { m.append(c) } }
                    out.append(Row(text: "$$" + String(m) + "$$", line: line, display: true))
                    line += n; i = e + 2; fresh = true
                    // 公式后面紧跟的换行不算空行
                    while i < u.count, u[i] == " " { i += 1 }
                    if i < u.count, u[i] == "\n" { i += 1; line += 1 }
                    continue
                }
            }
            if u[i] == "\n" { flush(); line += 1; fresh = true } else { cur.append(u[i]); fresh = false }
            i += 1
        }
        flush()
        return out
    }

    static func hash(_ s: String, _ salt: Int) -> Int {
        var h: UInt64 = 14695981039346656037 &+ UInt64(bitPattern: Int64(salt)) &* 1099511628211
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Int((h >> 7) % 2147483600) + 1
    }

    private func write(_ row: Row, wide: Double, gapSeed: Int, inside: Bool, title: Bool, gone: Set<String> = [], narrow: Int = 0, side: Double = 0, number: Int = 0, pitch: Double = 1) -> RowResult {
        missing = []; drift = 0; tempo = 1; easy = 0; rise = 0; swell = 0
        let ln = row.text
        if ln.hasPrefix("@draw"), let at = ln.firstIndex(of: Self.mark) {
            let code = String(ln[ln.index(after: at)...]), head = String(ln[ln.index(ln.startIndex, offsetBy: 5)..<at])
            // 嵌在右边：只占不到一半宽。缩得太小看不清，就还是单独一块
            var f = figure(code, head: head, wide: side > 0 ? side : wide, seed: gapSeed, number: number), beside = side > 0
            if beside, f.box.items.isEmpty || f.zoom < 0.42 { beside = false; f = figure(code, head: head, wide: wide, seed: gapSeed, number: number) }
            if f.box.items.isEmpty { return RowResult(lines: [], missing: missing) }
            let c = Chunk(key: "0:0", f: "fig", start: 0, count: f.box.items.count, x: 0, w: f.box.w, a: f.box.a, d: f.box.d)
            if gone.contains("0:0") { return RowResult(lines: [], missing: missing, taken: [Taken(row: 0, chunk: c, box: f.box)]) }
            return RowResult(lines: [RowLine(box: f.box, indent: f.indent, head: false, flat: true, mid: f.mid, chunks: [c], still: true, side: beside)], missing: missing)
        }
        let Y = style.layout, isHead = isQuestionHead(ln), disp = row.display
        var head = isHead, out: [RowLine] = []
        // inside：在某一题里面；base 是题目正文的缩进
        let base = inside && !isHead ? Y.hang : 0, off = Y.formula == .far ? 3.6 : Y.formula == .flush ? 0.3 : 1.6
        let mid = disp && Y.formula == .mid || title && Y.title == .mid
        let indent = disp ? (mid ? 0 : base + off) : isHead || title ? 0 : base + Y.indent
        let next = disp ? (mid ? 0 : base + off + 0.6) : isHead ? Y.hang : base
        var L = Box(), K: [Chunk] = [], x = indent, x0 = indent, headEnd: Double?
        // 这一行整体偏松还是偏紧、行尾挤得多厉害；flow 让松紧一阵一阵地变
        let q = min(style.mess, 1.6)
        var base1 = 0.0, pinch = 0.0, flow = 0.0
        var left = Double(narrow), room = narrow > 0 ? side : wide, taken: [Taken] = [], cut = false
        func mood() { base1 = G() * 0.05 * q; pinch = R() * 0.09 * q }
        func push() {
            if !L.items.isEmpty {
                out.append(RowLine(box: L, indent: x0, head: head, mid: mid, headEnd: out.isEmpty ? headEnd : nil, chunks: K, narrow: left > 0 ? side : nil)); head = false
                if left > 0 { left -= max(1, (L.a + L.d + 0.25) / pitch) }
            }
            room = left > 0 ? side : wide
            L = Box(); K = []; x = next; x0 = next; mood()
        }
        let T = parse(ln)
        // 字距另用一组随机数：在行尾接着写时，前面的字不动
        rs = gapSeed
        mood()
        for (i, t) in T.enumerated() {
            guard let b = t.b else {
                if cut { continue }
                if isHead, headEnd == nil, !L.items.isEmpty { headEnd = i < 8 ? L.w : 0 }
                if !L.items.isEmpty || i < 9 { x += t.space * (1 + G() * 0.28 * q) }
                continue
            }
            if gone.contains(t.key) {
                let z = b.w > wide ? wide / b.w : 1
                taken.append(Taken(row: 0, chunk: Chunk(key: t.key, f: t.f, start: 0, count: b.items.count, x: 0, w: b.w * z, a: b.a * z, d: b.d * z), box: Box(w: b.w * z, a: b.a * z, d: b.d * z, items: b.shifted(0, 0, z))))
                cut = true; continue
            }
            cut = false
            flow = flow * 0.88 + N() * 0.075 * q
            let edge = max(0, x / room - 0.74) / 0.26
            let lean = t.han ? 0.055 : 0
            var jit = t.g + lean + base1 + flow + N() * 0.06 * style.mess - edge * pinch
            // 挤的时候越挤越难挤，最多轻轻碰到
            if t.han { let soft = t.g * (t.g < 0 ? 0.5 : 1) + 0.03; if jit < soft { jit = soft + (jit - soft) * 0.35 } }
            var g = L.items.isEmpty ? 0 : max(t.han ? min(0, t.g * 0.5) - 0.02 : t.afterDash ? 0.12 : t.noBreak ? 0.02 : 0.05, jit)
            if x + g + b.w > room + (t.noBreak ? 0.5 : 0), !L.items.isEmpty { push(); g = 0 }
            if left > 0, b.w > (room - x) * 1.3 { left = 0; room = wide }
            let s = b.w > room - x ? max(0.45, (room - x) / b.w) : 1
            x += max(g, -0.16)
            K.append(Chunk(key: t.key, f: t.f, start: L.items.count, count: b.items.count, x: x, w: b.w * s, a: b.a * s, d: b.d * s))
            L.items += b.shifted(x, 0, s)
            x += b.w * s
            L.w = x; L.a = max(L.a, b.a * s); L.d = max(L.d, b.d * s)
        }
        push()
        if let F = out.first {
            func n() -> Double { N() * 0.035 }
            if isHead, let w = F.headEnd, w > 0 {
                switch Y.head {
                case .none: break
                case .under: out[0].box.items.append(line([-0.05, 0.2 + n(), w * 0.5, 0.23 + n(), w + 0.12, 0.17 + n()], 0.8))
                case .box:
                    let a = -0.14, b = w + 0.14, t = -0.92, d = 0.2
                    out[0].box.items += [line([a + n(), t + n(), b + n(), t + n()], 0.8), line([b + n(), t + n(), b + n(), d + n()], 0.8), line([b + n(), d + n(), a + n(), d + n()], 0.8), line([a + n(), d + n(), a + n(), t + n()], 0.8)]
                    out[0].box.a = max(out[0].box.a, 0.95)
                case .circle:
                    let cx = w / 2, rx = w / 2 + 0.26, q = R() * 0.5 - 2.2
                    out[0].box.items.append(line((0...26).flatMap { i -> [Double] in let a = q + Double(i) / 26 * 6.7, k = 1 + Double(i) * 0.0025; return [cx + cos(a) * rx * k, -0.36 + sin(a) * 0.66 * k] }, 0.8))
                    out[0].box.a = max(out[0].box.a, 1.02)
                }
            }
            if title, Y.title == .under { out[0].box.items.append(line([F.indent - 0.1, 0.24 + n(), F.box.w * 0.5, 0.28, F.box.w + 0.2, 0.22 + n()], 0.9)) }
        }
        return RowResult(lines: out, missing: missing, taken: taken, narrow: left)
    }

    /// 文本框：到了宽度自己换行
    func note(_ text: String, wide: Double, seed: Int, tint: String) -> (Box, [String]) {
        let keep = missing; defer { missing = keep }
        rs = max(1, seed % 2147483646); missing = []; drift = 0; tempo = 1; easy = 0; rise = 0; swell = 0
        var B = Box(w: 0.4), y = 0.0, below = 0.0, first = true
        for ln in text.components(separatedBy: "\n") {
            var C = Box()
            func put() {
                let a = max(C.a, 0.7)
                if first { B.a = a; first = false } else { y += max(style.lead * (1 + N() * 0.05 * style.mess), below + a + 0.28) }
                B.items += C.shifted(N() * 0.06 * style.mess, y); below = max(C.d, 0.1); B.w = max(B.w, C.w); C = Box()
            }
            for t in parse(ln) {
                guard let b = t.b else { if !C.items.isEmpty { C.w += t.space }; continue }
                let g = C.items.isEmpty ? 0 : max(t.han ? -0.02 : 0.04, t.g + N() * 0.05 * style.mess)
                if C.w + g + b.w > wide, !C.items.isEmpty { put(); C.add(b) } else { C.add(b, gap: g) }
            }
            put()
        }
        B.d = y + below
        if !tint.isEmpty { for i in B.items.indices { B.items[i].tint = tint } }
        return (B, missing)
    }

    /// 手画的线，thin 是粗细
    private func line(_ p: [Double], _ thin: Double) -> Item {
        let i = curve(p)
        guard case .pen(let P, let dx) = i.mark else { return i }
        return Item(mark: .pen(P.map { Poly(width: $0.width * thin, lines: $0.lines) }, dx: dx))
    }

    /// 写一小段，用于字库、按钮等处
    func snippet(_ text: String, seed: Int, hand: Hand?) -> Box {
        let was = style.hand; style.hand = hand; defer { style.hand = was }
        return snippet(text, seed: seed)
    }
    func snippet(_ text: String, seed: Int) -> Box {
        rs = max(1, seed % 2147483646); missing = []; drift = 0; tempo = 1; easy = 0; rise = 0; swell = 0
        var B = Box()
        for t in parse(text) { if let b = t.b { B.add(b, gap: B.items.isEmpty ? 0 : max(t.han ? -0.02 : 0.04, t.g)) } else if !B.items.isEmpty { B.w += t.space } }
        return B
    }

    // MARK: 整篇
    /// edits 里只看拿走了哪些块、哪些行要另起一页
    func compose(_ text: String, _ edits: Edits? = nil) -> Manuscript {
        let W = Page.width, H = Page.height, Y = style.layout, snap = style.paper != .blank, cols = max(1, Y.columns)
        let z = cols > 1 ? 0.8 : 1, em = style.size * z, lh = style.size * style.lead * (snap ? 1 : z), M = style.margin, m = style.mess
        let ML = M + Y.left, gutter = 30.0, cw = (W - ML - M - Y.right - gutter * Double(cols - 1)) / Double(cols), wide = cw / em - (cols > 1 || Y.right > 0 ? 1.1 : 0)
        let rows = Self.rows(text)
        var lifted: [Int: Set<String>] = [:], taken: [Taken] = []
        for k in edits?.lift ?? [] { if let i = k.firstIndex(of: ":"), let r = Int(k[..<i]) { lifted[r, default: []].insert(String(k[k.index(after: i)...])) } }
        // ate：刚有一整行被拿走，跟着它的空行也不要了；beside：图旁边还要窄几行，room 是还剩多宽，floor 是图的下沿
        var ate = false, beside = 0.0, room = wide, floor: Double?, held = -1, figures = 0
        let pitch = snap ? style.lead : style.lead * 1.03
        var pages = [Page()], lost: [String] = [], fresh: [RowKey: RowResult] = [:], seen: [String: Int] = [:]
        var y = M, below = 0.0, first = true, wander = 0.0, tilt = 0.0
        // 一道题里行距差不多，换一题就变；字的大小也慢慢地变
        var airy = 1.0, girth = 0.0
        let loose = min(m, 1.6)
        let y0 = M + lh * 0.2
        var col = 0, nth = 0.0, inside = false, opening1 = true, any = false

        func turn() {
            rs = Self.hash("page\(pages.count)", style.seed)
            wander = N() * 0.2 * m; tilt = -R() * 0.008 * m + 0.001
            y = M; first = true; below = 0; nth = 0; floor = nil
        }
        func nextColumn() { if col < cols - 1, !pages[pages.count - 1].lines.isEmpty { col += 1 } else { pages.append(Page()); col = 0 }; turn() }
        turn()

        for (ri, row) in rows.enumerated() {
            let ln = row.text, trimmed = ln.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if ate { ate = false; continue }
                if beside > 0 { beside -= 1 }
                if ri == rows.count - 1 { continue }
                let nextDisplay = rows[ri + 1].display, prev = ri > 0 ? rows[ri - 1] : nil
                if (nextDisplay || prev?.display == true), prev?.text != "" { continue }
                if pages[pages.count - 1].lines.isEmpty { continue }
                rs = Self.hash("blank\(ri)", style.seed)
                // 上面的公式可能垂得很低，空行只是抵掉一部分
                let gap = lh * (snap ? 1 : max(0.3, 0.75 + N() * 0.3 * m))
                y += gap; below = max(0, below - gap * 0.5)
                continue
            }
            if trimmed == "@page" {
                if !pages[pages.count - 1].lines.isEmpty { pages.append(Page()) }
                col = 0; turn(); beside = 0; ate = false; continue
            }
            // 种子只看开头几个字，改后面不会让整行重写
            let isHead = isQuestionHead(ln), title = opening1 && !isHead && !row.display && trimmed.count <= 16 && trimmed.rangeOfCharacter(from: CharacterSet(charactersIn: "$。，,；;：:")) == nil
            opening1 = false; if isHead { inside = true }
            let opening = String(trimmed.prefix(6)), n = seen[opening, default: 0]
            seen[opening] = n + 1
            let seed = Self.hash(opening, style.seed &* 31 &+ n)
            let gone = lifted[ri] ?? [], draw = ln.hasPrefix("@draw")
            var side = room, narrow = 0
            if draw {
                figures += 1
                let h = ln.prefix { $0 != Self.mark }
                side = cols < 2 && !h.contains("单独") && !h.contains("block") && (style.figureSide || h.contains("嵌") || h.contains("side")) ? wide * 0.44 - 0.5 : 0
            } else {
                if beside > 0, isHead { beside -= Y.gap }
                narrow = max(0, Int(beside.rounded(.up)))
            }
            let key = RowKey(text: ln, seed: seed, version: library.version, wide: wide, gap: style.gap, mess: m, tip: style.tip, link: style.link, inside: inside, title: title, layout: Y, hand: style.hand, gone: gone.sorted().joined(separator: ","), narrow: narrow, side: draw || narrow > 0 ? side : 0, caption: draw ? style.caption : 1, number: draw ? figures : 0)
            let res: RowResult
            if let c = cache[key] { res = c } else { rs = seed; res = write(row, wide: wide, gapSeed: Self.hash(opening, seed), inside: inside, title: title, gone: gone, narrow: narrow, side: draw || narrow > 0 ? side : 0, number: figures, pitch: pitch) }
            fresh[key] = res
            for c in res.missing where !lost.contains(c) { lost.append(c) }

            for t in res.taken { taken.append(Taken(row: ri, chunk: t.chunk, box: t.box)) }
            ate = !res.taken.isEmpty && res.lines.isEmpty
            if draw { if let f = res.lines.first { beside = f.side ? ((f.box.a + 0.9) / pitch).rounded(.up) : 0; room = wide - f.box.w - 1 } } else if narrow > 0, !res.lines.isEmpty { beside = res.narrow }
            if edits?.hold.contains(ri) == true, held != ri, !res.lines.isEmpty { held = ri; if !pages[pages.count - 1].lines.isEmpty { pages.append(Page()); col = 0; turn() } }

            for (li, L) in res.lines.enumerated() {
                rs = Self.hash("line\(li)", seed)
                if L.head || !any { airy = 1 + G() * 0.1 * loose }
                let step = snap ? lh : lh * airy * (1 + N() * 0.12 * m)
                if L.head, any, !first {
                    if Y.rule {
                        let w = wide * (0.9 + R() * 0.08)
                        pages[pages.count - 1].lines.append(PlacedLine(box: Box(items: [line([0, 0, w * 0.3, N() * 0.05, w * 0.7, N() * 0.05, w, N() * 0.06], 0.6)]), x: ML + Double(col) * (cw + gutter), y: y + below + lh * (snap ? 0.12 : 0.34), slope: 0, scale: z, phase: 0, row: -1, sign: Self.hash("rule\(li)", seed), still: true))
                    }
                    y += snap ? Y.gap.rounded() * lh : Y.gap * lh * (0.85 + R() * 0.3) + (Y.rule ? lh * 0.3 : 0)
                }
                any = true
                if L.side {
                    if let f = floor, y + below < f { y = f; below = 0 }
                    let h = (L.box.a + L.box.d) * em
                    var t = first ? y + lh * 0.15 : y + below + em * 0.35
                    if t + h > H - M * 0.7, !pages[pages.count - 1].lines.isEmpty { nextColumn(); t = y + lh * 0.15 }
                    var s = Hasher(); s.combine(key); s.combine(li)
                    pages[pages.count - 1].lines.append(PlacedLine(box: L.box, x: ML + (wide - L.box.w) * em + N() * em * 0.1 * m, y: t + L.box.a * em, slope: 0, scale: z, phase: 0, row: row.line, sign: s.finalize(), still: true, index: ri, chunks: L.chunks))
                    floor = t + h
                    continue
                }
                let g0 = N()
                girth = girth * 0.7 + N() * 0.07 * loose
                // 大一点也不能写出纸边
                let k = L.flat ? 1 : min(1 + g0 * 0.045 * m + girth, max(1, (cw + M * 0.45) / em / max(L.box.w, 1)))
                let a = L.box.a * em * k, d = L.box.d * em * k, need = below + a + em * 0.34
                var ny = first ? max(y + lh * 0.8, y + a) : y + max(step, need)
                if let f = floor, L.narrow == nil { if ny - a < f + em * 0.3 { ny = f + em * 0.3 + a }; floor = nil }
                func snapUp(_ v: Double) -> Double { y0 + ((v - y0) / lh - 0.02).rounded(.up) * lh }
                if snap { ny = snapUp(ny) }
                if ny + d > H - M * 0.8 || (L.head && ny > H - M - lh * 3.3), !first {
                    let keep = rs; nextColumn(); rs = keep
                    ny = max(M + lh * 0.8, M + a)
                    if snap { ny = snapUp(ny) }
                }
                wander = max(-0.6, min(0.9, wander + N() * 0.3 * m))
                let py = ny - (snap ? em * 0.09 : 0) + (snap ? 0 : N() * em * 0.06 * m)
                nth += 1
                let center = L.mid ? max(0, ((L.narrow ?? wide) - L.box.w - L.indent) / 2) * em : 0
                let px = ML + Double(col) * (cw + gutter) + center + Y.drift * nth * em * 0.055 + (wander + N() * 0.22 * m + (L.indent > 0 ? N() * 0.5 * m : 0)) * em
                let sl = L.flat ? 0 : (snap ? 0.4 : 1) * (tilt + N() * 0.009 * m)
                var h = Hasher(); h.combine(key); h.combine(li)
                pages[pages.count - 1].lines.append(PlacedLine(box: L.box, x: px, y: py, slope: sl, scale: k * z, phase: R() * 6, row: row.line, sign: h.finalize(), still: L.still, index: ri, chunks: L.chunks))
                y = ny; below = d; first = false
            }
        }
        cache = fresh
        // 内容被拿光的最后一页不留着
        if edits?.lift.isEmpty == false { while pages.count > 1, pages.last!.lines.isEmpty { pages.removeLast() } }
        // 竖线：分栏、左边线、右边线
        if Y.rail != .none || cols > 1 {
            let x = cols > 1 ? ML + cw + gutter / 2 - 4 : Y.rail == .left ? ML - 30 : W - M - Y.right + 16, h = (H - M * 1.1) / style.size
            for i in pages.indices {
                rs = Self.hash("rail\(i)", style.seed)
                func j() -> Double { N() * 0.05 }
                pages[i].lines.insert(PlacedLine(box: Box(items: [line([j(), 0, j(), h * 0.35, j(), h * 0.7, j(), h], 0.6)]), x: x, y: M * 0.55, slope: 0, scale: 1, phase: 0, row: -1, sign: Self.hash("rail\(x)", style.seed), still: true), at: 0)
            }
        }
        return Manuscript(pages: pages, missing: lost, taken: taken)
    }
}
