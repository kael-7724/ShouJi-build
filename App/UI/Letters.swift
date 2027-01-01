import SwiftUI
import CoreText

/// Turns a text into single characters that can be moved on their own.
enum Letters {
    /// `poster`: the tall face that goes with our own letters; the others are those of the rest of the app.
    enum Style { case poster, serif, song
        fileprivate var face: CTFont { switch self { case .poster: Letters.poster; case .serif: Letters.serif; case .song: Letters.song } }
        fileprivate var rise: Double { self == .serif ? 25 : 37 }
        fileprivate var leading: Double { switch self { case .poster: 1.14; case .serif: 0.98; case .song: 1.3 } }
    }
    private static let poster: CTFont = UIFont(descriptor: UIFontDescriptor(fontAttributes: [.name: "ZCOOLQingKeHuangYou-Regular", .cascadeList: [UIFontDescriptor(fontAttributes: [.name: "HelveticaNeue-CondensedBold"]), UIFontDescriptor(fontAttributes: [.name: "NotoSerifSC-Bold"])]]), size: 100) as CTFont
    private static let serif = Face.serif(100, weight: 600) as CTFont, song = Face.song(100) as CTFont
    private static func line(_ text: String, _ face: CTFont) -> CTLine { CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): face, .init(kCTLigatureAttributeName as String): 0])) }
    /// As large as it can be, and pulled up to fill what room is left above it, but by no more than `most`. All outlines are kept at size 100.
    static func set(_ text: String, wide: Double, high: Double, from: Double, least: Double = 16, style: Style = .poster, most: Double = 1.4) -> Lettering<Path> {
        let leading = style.leading, face = style.face, (size, lines) = Lines.fit(text, wide: wide, high: high, sizes: (from, least), leading: leading) { CTLineGetTypographicBounds(line($0, face), nil, nil, nil) / 100 }
        let tall = min(most, max(1, high / (Double(lines.count) * leading * size))), k = size / 100; var out: [Glyph<Path>] = []
        for (n, text) in lines.enumerated() {
            let line = line(text, face), half = CTLineGetTypographicBounds(line, nil, nil, nil) / 2, y = (Double(n) - Double(lines.count - 1) / 2) * leading * size * tall
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let count = CTRunGetGlyphCount(run); var ids = [CGGlyph](repeating: 0, count: count), spots = [CGPoint](repeating: .zero, count: count), steps = [CGSize](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(), &ids); CTRunGetPositions(run, CFRange(), &spots); CTRunGetAdvances(run, CFRange(), &steps)
                let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
                for i in 0..<count {
                    // Turned upright: characters are drawn from the bottom up.
                    var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -steps[i].width / 2, ty: style.rise)
                    guard let path = CTFontCreatePathForGlyph(font, ids[i], &flip), !path.isEmpty else { continue }
                    out.append(Glyph(x: (spots[i].x + steps[i].width / 2 - half) * k, y: y, outline: Path(path)))
                }
            }
        }
        return Lettering(glyphs: out, em: size, height: Double(lines.count) * leading * size * tall, tall: tall)
    }
}

/// A text as large as its room allows, standing still.
struct Plain: View {
    let text: Lettering<Path>
    var body: some View {
        Canvas { context, size in let painter = Painter(context: context); for g in text.glyphs { painter.letter(g.outline, em: text.em, x: size.width / 2 + g.x, y: text.height / 2 + g.y, r: 0, sx: 1, sy: text.tall, a: 1) } }.frame(height: text.height)
    }
}

/// Draws the stage.
struct Painter: Brush {
    var context: GraphicsContext
    private var open: GraphicsContext?
    init(context: GraphicsContext) { self.context = context }
    private static let star = Path { path in for k in 0..<28 { let far = k % 2 == 0 ? 1 : 0.82, a = Double(k) * .pi / 14, at = CGPoint(x: cos(a) * far, y: sin(a) * far); k == 0 ? path.move(to: at) : path.addLine(to: at) }; path.closeSubpath() }
    private func at(_ x: Double, _ y: Double, _ r: Double, _ a: Double) -> GraphicsContext { var c = context; c.translateBy(x: x, y: y); if r != 0 { c.rotate(by: .radians(r)) }; c.opacity = a; return c }
    func slab(_ depth: Int, x: Double, y: Double, w: Double, h: Double, r: Double, a: Double) {
        let c = at(x, y, r, a), shape = Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 34, style: .continuous)
        c.fill(shape, with: .color(depth == 0 ? .tile : .tile.opacity(0.6))); c.stroke(shape, with: .color(.line.opacity(depth == 0 ? 0.9 : 0.5)), lineWidth: 1)
    }
    func trace(_ t: Script.Trace, pen: Double, trim: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double, light: Bool) {
        var path = Path(), i = 0
        while i < t.count {
            switch t[i] {
            case 0: path.move(to: CGPoint(x: t[i + 1], y: t[i + 2])); i += 3
            case 1: path.addLine(to: CGPoint(x: t[i + 1], y: t[i + 2])); i += 3
            default: path.addCurve(to: CGPoint(x: t[i + 5], y: t[i + 6]), control1: CGPoint(x: t[i + 1], y: t[i + 2]), control2: CGPoint(x: t[i + 3], y: t[i + 4])); i += 7
            }
        }
        var c = at(x, y, r, a); c.scaleBy(x: sx, y: sy); c.stroke(trim < 0.999 ? path.trimmedPath(from: 0, to: max(0, trim)) : path, with: .color(light ? .paper : .ink), style: StrokeStyle(lineWidth: pen, lineCap: .round, lineJoin: .round))
    }
    func letter(_ outline: Path, em: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double) { var c = at(x, y, r, a); c.scaleBy(x: sx * em / 100, y: sy * em / 100); c.fill(outline, with: .color(.ink)) }
    func bit(_ shape: Int, x: Double, y: Double, size s: Double, r: Double, a: Double) {
        let c = at(x, y, r, a), box = CGRect(x: -s / 2, y: -s / 2, width: s, height: s), pen = StrokeStyle(lineWidth: 4, lineCap: .round)
        switch shape {
        case 0: c.fill(Path(ellipseIn: box), with: .color(.ink))
        case 1: c.stroke(Path(ellipseIn: box), with: .color(.ink), lineWidth: 3.4)
        case 2: c.fill(Path(roundedRect: CGRect(x: -s * 0.8, y: -s * 0.18, width: s * 1.6, height: s * 0.36), cornerRadius: s * 0.18), with: .color(.ink))
        case 3: c.fill(Path { $0.move(to: CGPoint(x: 0, y: -s * 0.6)); $0.addLine(to: CGPoint(x: s * 0.55, y: s * 0.4)); $0.addLine(to: CGPoint(x: -s * 0.55, y: s * 0.4)); $0.closeSubpath() }, with: .color(.ink))
        case 5: c.stroke(Path { $0.move(to: CGPoint(x: -s / 2, y: 0)); $0.addLine(to: CGPoint(x: s / 2, y: 0)) }, with: .color(.ink), style: pen)
        default: c.stroke(Path { $0.move(to: CGPoint(x: 0, y: -s / 2)); $0.addLine(to: CGPoint(x: 0, y: s / 2)); $0.move(to: CGPoint(x: -s / 2, y: 0)); $0.addLine(to: CGPoint(x: s / 2, y: 0)) }, with: .color(.ink), style: pen)
        }
    }
    func ring(x: Double, y: Double, radius: Double, width: Double, a: Double) { at(x, y, 0, a).stroke(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)), with: .color(.ink), lineWidth: width) }
    func star(x: Double, y: Double, radius: Double, r: Double) { var c = at(x, y, r, 1); c.scaleBy(x: radius, y: radius); c.fill(Self.star, with: .color(.ink)) }
    func block(x: Double, y: Double, w: Double, h: Double) { context.fill(Path(CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)), with: .color(.ink)) }
    mutating func window(_ box: (x: Double, y: Double, w: Double, h: Double)?) {
        if let open { context = open }; open = nil
        if let box { open = context; context.clip(to: Path(CGRect(x: box.x - box.w / 2, y: box.y - box.h / 2, width: box.w, height: box.h))) }
    }
    func bar(track: Bool, x: Double, y: Double, w: Double, h: Double) { context.fill(Path(roundedRect: CGRect(x: x, y: y - h / 2, width: w, height: h), cornerRadius: h / 2), with: .color(track ? .line : .ink)) }
}
