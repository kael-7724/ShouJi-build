import Foundation

/// 画布。iOS 上是 CoreGraphics，测试时是 SVG
protocol Surface {
    mutating func save()
    mutating func restore()
    mutating func translate(_ x: Double, _ y: Double)
    mutating func scale(_ x: Double, _ y: Double)
    mutating func rotate(_ a: Double)
    mutating func shear(_ s: Double, aspect: Double)
    mutating func stroke(_ lines: [[V2]], dx: Double, width: Double)
    mutating func glyph(_ c: String, han: Bool, x: Double, width: Double)
    mutating func rule(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, width: Double)
    /// 把下一段的颜色换成“备用字”灰，用来标出没有真迹的字
    mutating func mark(_ on: Bool)
    /// 换颜色，空的是正文的颜色
    mutating func tint(_ hex: String)
}

enum Ink {
    static func draw<S: Surface>(_ i: Item, on c: inout S, bold: Double) {
        c.save()
        if !i.tint.isEmpty { c.tint(i.tint) }
        c.translate(i.x, i.y); c.scale(i.s, i.s)
        let ex = penWidth * (1 / (i.s * i.z) - 1) * 0.9 + bold * 0.028 / i.s
        switch i.mark {
        case .pen(let P, let dx):
            c.rotate(i.r); c.scale(i.z, i.z); c.shear(i.shear, aspect: i.aspect)
            for p in P { c.stroke(p.lines, dx: dx, width: p.width * max(0.3, 1 + ex / penWidth)) }
        case .text(let t, let han, let dx):
            c.rotate(i.r); c.scale(i.z, i.z)
            c.glyph(t, han: han, x: dx, width: max(0, han ? ex * 0.35 : 0.004 + ex))
        }
        c.restore()
    }

    /// 只描轮廓：在原来的笔画外面再宽出 w（单位是这一行的字宽）。颜色由画布先定好
    static func halo<S: Surface>(_ i: Item, on c: inout S, width w: Double) {
        c.save(); c.translate(i.x, i.y); c.scale(i.s, i.s); c.rotate(i.r); c.scale(i.z, i.z)
        let e = w / (i.s * i.z)
        switch i.mark {
        case .pen(let P, let dx): c.shear(i.shear, aspect: i.aspect); for p in P { c.stroke(p.lines, dx: dx, width: penWidth + e) }
        case .text(let t, let han, let dx): c.glyph(t, han: han, x: dx, width: e)
        }
        c.restore()
    }

    static func draw<S: Surface>(_ b: Box, on c: inout S, bold: Double) { for i in b.items { draw(i, on: &c, bold: bold) } }

    static func paper<S: Surface>(_ st: Style, on c: inout S) {
        guard st.paper != .blank else { return }
        let W = Page.width, H = Page.height, lh = st.size * st.lead, M = st.margin, y0 = M + lh * 0.2
        if st.paper == .grid {
            let g = lh / max(1, (lh / 28).rounded())
            var y = y0 - (y0 / g).rounded(.down) * g
            while y < H { c.rule(0, y, W, y, width: 0.7); y += g }
            var x = W.truncatingRemainder(dividingBy: g) / 2
            while x < W { c.rule(x, 0, x, H, width: 0.7); x += g }
        } else {
            var y = y0 + lh
            while y < H - M * 0.5 { c.rule(M * 0.6, y, W - M * 0.6, y, width: 0.7); y += lh }
        }
    }

    /// band：只画碰到这一条的行 [上,下]
    static func draw<S: Surface>(_ p: Page, style st: Style, number: Box?, flagMissing: Bool, band: ClosedRange<Double>? = nil, on c: inout S) {
        for l in p.lines {
            if let z = band {
                let e = st.size * l.scale, lo = l.ink != nil ? l.y + l.bounds[1] - 20 : l.y - (l.box.a + 1) * e, hi = l.ink != nil ? l.y + l.bounds[3] + 20 : l.y + (l.box.d + 1) * e + abs(l.slope) * Page.width
                if hi < z.lowerBound || lo - abs(l.slope) * Page.width > z.upperBound { continue }
            }
            c.save()
            c.translate(l.x, l.y); c.rotate(l.slope); c.scale(st.size * l.scale, st.size * l.scale)
            for var i in l.box.items {
                if !l.still { i.y += (sin(i.x * 0.33 + l.phase) * 0.05 + sin(i.x * 0.13 + l.phase * 2) * 0.07) * st.mess }
                var fallback = false
                if flagMissing, case .text = i.mark { fallback = true }
                if fallback { c.mark(true) }
                draw(i, on: &c, bold: st.bold)
                if fallback { c.mark(false) }
            }
            c.restore()
        }
        if let b = number {
            c.save(); c.translate(Page.width - 40 - b.w * 24, Page.height - 34); c.scale(24, 24)
            draw(b, on: &c, bold: st.bold)
            c.restore()
        }
    }
}
