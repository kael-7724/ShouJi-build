import SwiftUI
import CoreText

/// 备用手写字体（字库里没有真迹时才用）
enum FallbackFont {
    private static func load(_ file: String) -> CTFont {
        if let url = Bundle.main.url(forResource: file, withExtension: "ttf"), let p = CGDataProvider(url: url as CFURL), let f = CGFont(p) {
            return CTFontCreateWithGraphicsFont(f, 100, nil, nil)
        }
        return CTFontCreateUIFontForLanguage(.system, 100, nil)!
    }
    private static let han = load("LongCang-Regular")
    private static let latin = load("PatrickHand-Regular")

    /// 字号 100 的轮廓，y 向上
    static func path(_ c: String, han wide: Bool) -> CGPath? {
        let base = wide ? han : latin
        var chars = Array(c.utf16), glyphs = [CGGlyph](repeating: 0, count: chars.count)
        if CTFontGetGlyphsForCharacters(base, &chars, &glyphs, chars.count) { return CTFontCreatePathForGlyph(base, glyphs[0], nil) }
        let f = CTFontCreateForString(base, c as CFString, CFRange(location: 0, length: chars.count))
        guard CTFontGetGlyphsForCharacters(f, &chars, &glyphs, chars.count) else { return nil }
        return CTFontCreatePathForGlyph(f, glyphs[0], nil)
    }
    static func metrics(_ c: String, _ wide: Bool) -> FallbackMetrics {
        guard let b = path(c, han: wide)?.boundingBoxOfPath, !b.isNull, b.width > 0 else { return FallbackMetrics(left: 0, right: 0.5, ascent: 0.7, descent: 0) }
        return FallbackMetrics(left: b.minX / 100, right: b.maxX / 100, ascent: b.maxY / 100, descent: -b.minY / 100)
    }
}

/// CoreGraphics 画布，坐标 y 向下
struct CGSurface: Surface {
    let c: CGContext
    let ink: CGColor
    let faint: CGColor

    init(_ c: CGContext, ink: CGColor) {
        self.c = c; self.ink = ink
        faint = ink.copy(alpha: 0.38) ?? ink
        c.setLineCap(.round); c.setLineJoin(.round)
        c.setStrokeColor(ink); c.setFillColor(ink)
    }
    mutating func save() { c.saveGState() }
    mutating func restore() { c.restoreGState() }
    mutating func translate(_ x: Double, _ y: Double) { c.translateBy(x: x, y: y) }
    mutating func scale(_ x: Double, _ y: Double) { c.scaleBy(x: x, y: y) }
    mutating func rotate(_ a: Double) { c.rotate(by: a) }
    mutating func shear(_ s: Double, aspect: Double) { c.concatenate(CGAffineTransform(a: aspect, b: 0, c: -s, d: 1, tx: 0, ty: 0)) }
    mutating func stroke(_ lines: [[V2]], dx: Double, width: Double) {
        c.beginPath(); c.setLineWidth(width)
        for l in lines where l.count > 1 { c.addLines(between: l.map { CGPoint(x: Double($0.x) + dx, y: Double($0.y)) }) }
        c.strokePath()
    }
    mutating func glyph(_ s: String, han: Bool, x: Double, width: Double) {
        guard let p = FallbackFont.path(s, han: han) else { return }
        c.saveGState()
        c.translateBy(x: x, y: 0); c.scaleBy(x: 0.01, y: -0.01)
        c.setLineWidth(width * 100); c.addPath(p); c.drawPath(using: .fillStroke)
        c.restoreGState()
    }
    mutating func rule(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, width: Double) {
        c.saveGState()
        c.setStrokeColor(CGColor(gray: 0.82, alpha: 1)); c.setLineWidth(width)
        c.beginPath(); c.move(to: CGPoint(x: x0, y: y0)); c.addLine(to: CGPoint(x: x1, y: y1)); c.strokePath()
        c.restoreGState()
    }
    mutating func tint(_ hex: String) { let k = UIColor(hex: hex).cgColor; c.setStrokeColor(k); c.setFillColor(k) }
    mutating func mark(_ on: Bool) { c.setStrokeColor(on ? faint : ink); c.setFillColor(on ? faint : ink) }
}

extension UIColor {
    convenience init(hex: String) {
        let v = UInt32(hex, radix: 16) ?? 0
        self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1)
    }
}

/// 后台排版和出图
actor Press {
    private let writer: Writer
    private let dresser: Dresser

    init(library: GlyphLibrary) {
        writer = Writer(library: library)
        dresser = Dresser(writer)
        writer.measure = FallbackFont.metrics
        writer.sketch = { SketchPad.shared.draw($0, measure: $1) }
    }
    func update(_ library: GlyphLibrary) { writer.library = library }

    /// 排好版，再套上挪动、擦掉、手写的改动
    func compose(_ text: String, _ style: Style, _ edits: Edits? = nil) -> Manuscript {
        writer.style = style
        guard var e = edits, !e.isEmpty else { return writer.compose(text) }
        e.follow(text)
        var m = writer.compose(text, e)
        m.pages = dresser.dress(m.pages, e, style, taken: m.taken)
        for c in dresser.missing where !m.missing.contains(c) { m.missing.append(c) }
        return m
    }
    /// 只排版，还不套改动。改版面时用
    func plain(_ text: String, _ style: Style, _ edits: Edits) -> Manuscript { writer.style = style; return writer.compose(text, edits) }
    /// 单独画一张图，给画图面板预览
    func figure(_ code: String, _ head: String, _ style: Style) -> (box: Box, faults: [Sketch.Fault]) {
        writer.style = style
        let f = writer.figure(code, head: head, wide: 60, seed: Writer.hash(code, 5))
        return (f.box, f.faults)
    }

    private func number(_ n: Int, _ style: Style) -> Box? {
        guard style.pageNumber else { return nil }
        writer.style = style
        return writer.snippet(String(n), seed: n * 7919 + 3)
    }

    /// scale：每个页面单位几像素
    func image(_ page: Page, _ style: Style, number n: Int, scale: Double, flagMissing: Bool) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = scale; f.opaque = true; f.preferredRange = .standard
        let b = number(n, style), size = CGSize(width: Page.width, height: Page.height)
        return UIGraphicsImageRenderer(size: size, format: f).image { r in
            r.cgContext.setFillColor(CGColor(gray: 1, alpha: 1)); r.cgContext.fill(CGRect(origin: .zero, size: size))
            var s = CGSurface(r.cgContext, ink: UIColor(hex: style.ink).cgColor)
            Ink.paper(style, on: &s)
            Ink.draw(page, style: style, number: b, flagMissing: flagMissing, on: &s)
        }
    }

    /// 矢量 PDF，A4
    func pdf(_ text: String, _ style: Style, _ edits: Edits?, to url: URL) throws {
        let pages = compose(text, style, edits).pages
        let numbers = pages.indices.map { number($0 + 1, style) }
        let A4 = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        try UIGraphicsPDFRenderer(bounds: A4).writePDF(to: url) { r in
            for (i, p) in pages.enumerated() {
                r.beginPage()
                r.cgContext.scaleBy(x: A4.width / Page.width, y: A4.height / Page.height)
                var s = CGSurface(r.cgContext, ink: UIColor(hex: style.ink).cgColor)
                Ink.paper(style, on: &s)
                Ink.draw(p, style: style, number: numbers[i], flagMissing: false, on: &s)
            }
        }
    }

    func pngs(_ text: String, _ style: Style, _ edits: Edits?, in dir: URL, name: String) throws -> [URL] {
        try compose(text, style, edits).pages.enumerated().map { i, p in
            let url = dir.appendingPathComponent("\(name)-\(i + 1).png")
            try autoreleasepool { try image(p, style, number: i + 1, scale: 4.15, flagMissing: false).pngData()?.write(to: url) }
            return url
        }
    }
}
