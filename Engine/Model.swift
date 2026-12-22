import Foundation

/// 墨迹粗细（em）与公式中轴
let penWidth = 0.052
let mathAxis = -0.24

struct V2 { var x: Float; var y: Float }

/// 笔画上的一点：位置（em，y 向下，基线为 0）和轻重
struct InkPoint: Sendable { var x: Double; var y: Double; var w: Double }

struct GlyphStroke: Sendable {
    var points: [InkPoint]
    var freeStart: Bool
    var freeEnd: Bool
    /// 所属部件，同一部件整体移动
    var part: Int
    /// 轻重来自手写板的真实记录
    var real = false
    /// 能出锋的端点：靠在别的笔画上的不算，免得接头断开
    var sharpStart = false, sharpEnd = false
}

final class Glyph: Identifiable, Sendable {
    let id: String
    let char: String
    let w, t, b: Double
    let strokes: [GlyphStroke]
    let isUser: Bool
    /// 字母、数字的笔锋轻一些
    let strength: Double
    /// 连成整笔、按笔顺排好的笔画
    let staged: [StagedStroke]
    /// 有可靠的笔顺，可以连笔
    let linkable: Bool
    let isReal: Bool
    init(id: String, char: String, w: Double, t: Double, b: Double, strokes: [GlyphStroke], whole: [[InkPoint]]? = nil, spread: [[Double]]? = nil, linkable: Bool = false, isUser: Bool = false) {
        self.id = id; self.char = char; self.w = w; self.t = t; self.b = b
        self.isUser = isUser
        let real = strokes.first?.real ?? false
        isReal = real
        self.linkable = linkable || isUser || real
        let lines = (whole ?? strokes.map(\.points)).filter { $0.count > 1 }
        staged = lines.enumerated().map { i, p in
            Motor.stage(p, real: real, spread: spread.flatMap { $0.count == lines.count && $0[i].count == 2 ? ($0[i][0], $0[i][1]) : nil })
        }
        let u = char.unicodeScalars.first?.value ?? 0
        strength = (48...57).contains(u) || (65...90).contains(u) || (97...122).contains(u) || (0x370...0x3ff).contains(u) ? 0.5 : 1
        func touches(_ i: Int, _ p: InkPoint?) -> Bool {
            guard let p else { return true }
            return strokes.indices.contains { j in
                let o = strokes[j].points
                guard j != i, o.count > 1 else { return false }
                return (1..<o.count).contains { m in
                    let a = o[m - 1], dx = o[m].x - a.x, dy = o[m].y - a.y, q = dx * dx + dy * dy
                    let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / (q == 0 ? 1 : q)))
                    return hypot(a.x + dx * t - p.x, a.y + dy * t - p.y) < 0.05
                }
            }
        }
        self.strokes = strokes.enumerated().map { i, s in
            var s = s
            s.sharpStart = s.freeStart && !touches(i, s.points.first)
            s.sharpEnd = s.freeEnd && !touches(i, s.points.last)
            return s
        }
    }
}

struct Poly { var width: Double; var lines: [[V2]] }

enum Mark {
    /// 一组等粗折线（变宽笔画拆成几档粗细）
    case pen([Poly], dx: Double)
    /// 字库里没有的字，用接近的手写字体
    case text(String, han: Bool, dx: Double)
}

struct Item {
    var x = 0.0, y = 0.0, s = 1.0
    var r = 0.0, z = 1.0, shear = 0.0, aspect = 1.0
    /// 自己的颜色，空的就跟正文一样
    var tint = ""
    /// 同一个字、同一个括号的笔画 tag 相同；piece 是这一块里的第几个字
    var tag = 0, piece = -1
    var mark: Mark
}

/// 一块排好的内容：w 宽，a 基线以上，d 基线以下
struct Box {
    var w = 0.0, a = 0.0, d = 0.0
    var items: [Item] = []

    func shifted(_ dx: Double, _ dy: Double, _ k: Double = 1) -> [Item] {
        items.map { i in var q = i; q.x = i.x * k + dx; q.y = i.y * k + dy; q.s = i.s * k; return q }
    }
    /// 整块歪一点，k 是斜率
    func leaned(_ k: Double) -> Box { var b = self; for i in b.items.indices { b.items[i].y += b.items[i].x * k; b.items[i].r += k }; return b }
    mutating func add(_ b: Box, gap: Double = 0, y: Double = 0, k: Double = 1) {
        let x = w + (items.isEmpty ? 0 : gap)
        items += b.shifted(x, y, k)
        w = x + b.w * k
        a = max(a, b.a * k - y)
        d = max(d, b.d * k + y)
    }
}

enum Paper: String, Codable, CaseIterable { case blank, ruled, grid }

/// 版式：怎么缩进、公式放哪、题号和标题怎么标、左右留白、分栏
struct PageLayout: Codable, Hashable {
    enum Formula: String, Codable, CaseIterable { case left, mid, flush, far }
    enum Mark: String, Codable, CaseIterable { case none, under, box, circle }
    enum Title: String, Codable, CaseIterable { case none, mid, under }
    /// 竖线：左边、右边
    enum Rail: String, Codable, CaseIterable { case none, left, right }
    var id = "std"
    var indent = 0.0, hang = 0.0, gap = 0.0
    var formula = Formula.left, head = Mark.none, title = Title.none, rail = Rail.none
    var left = 0.0, right = 0.0, drift = 0.0
    var columns = 1
    var rule = false

    static let presets: [(name: String, layout: PageLayout)] = [
        ("平铺", .init()),
        ("段落", .init(id: "para", indent: 2, gap: 0.3, formula: .mid, title: .mid)),
        ("悬挂", .init(id: "hang", hang: 1.6, gap: 0.5)),
        ("笔记", .init(id: "note", hang: 0.4, gap: 0.4, head: .under, title: .under, rail: .left, left: 74)),
        ("题框", .init(id: "box", hang: 0.8, gap: 0.7, formula: .mid, head: .box)),
        ("批注", .init(id: "corr", gap: 0.4, head: .under, rail: .right, right: 150)),
        ("分隔", .init(id: "line", gap: 0.6, formula: .mid, title: .mid, rule: true)),
        ("两栏", .init(id: "two", gap: 0.3, formula: .flush, columns: 2)),
        ("随性", .init(id: "slant", hang: 0.5, gap: 0.2, formula: .far, head: .circle, drift: 1)),
    ]
    static func random() -> PageLayout {
        func t(_ r: ClosedRange<Double>) -> Double { (Double.random(in: r) * 100).rounded() / 100 }
        let rail = [Rail.none, .none, .none, .left, .right].randomElement()!
        return PageLayout(id: "", indent: [0, 0, 1, 2].randomElement()!, hang: [0, 0, t(0.4...2)].randomElement()!, gap: t(0...0.9),
                          formula: Formula.allCases.randomElement()!, head: [.none, .none, .under, .box, .circle].randomElement()!, title: Title.allCases.randomElement()!, rail: rail,
                          left: rail == .left ? t(50...84) : 0, right: rail == .right ? t(90...160) : 0, drift: [0, 0, t(0.3...1)].randomElement()!, rule: [false, false, false, true].randomElement()!)
    }
}

/// 一种字迹配套的笔触
struct Touch: Codable, Hashable { var mess, tip, link, bold: Double }

struct Style: Codable, Equatable {
    var paper: Paper = .blank
    var ink = "1c1d22"
    var size = 29.0
    var lead = 1.55
    var gap = 0.0
    var mess = 1.4
    var bold = 0.4
    /// 笔锋
    var tip = 1.2
    /// 连笔
    var link = 1.0
    var margin = 56.0
    var pageNumber = false
    var seed = 7
    var layout = PageLayout()
    /// 图题：0 不要，1 写了才有，2 没写的也编号；figureSide：图嵌在右边
    var caption = 1, figureSide = false
    /// 造出来的字迹；没有就是自己的笔迹
    var hand: Hand?
    /// 存过的字迹的编号和名字
    var handID = "", handName = ""
    /// 换成别的字迹前，自己笔迹用的笔触
    var own: Touch?

    var touch: Touch {
        get { Touch(mess: mess, tip: tip, link: link, bold: bold) }
        set { mess = newValue.mess; tip = newValue.tip; link = newValue.link; bold = newValue.bold }
    }
    /// 换字迹。nil 是回到自己的笔迹
    mutating func wear(_ h: Hand?, touch t: Touch? = nil, id: String = "", name: String = "") {
        if h != nil, hand == nil { own = touch }
        if h == nil, let o = own { touch = o }
        hand = h; handID = id; handName = name
        if h != nil, let t { touch = t }
    }

    init() {}
    // 以后加字段时旧文稿也能读
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = Style()
        paper = try c.decodeIfPresent(Paper.self, forKey: .paper) ?? d.paper
        ink = try c.decodeIfPresent(String.self, forKey: .ink) ?? d.ink
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? d.size
        lead = try c.decodeIfPresent(Double.self, forKey: .lead) ?? d.lead
        gap = try c.decodeIfPresent(Double.self, forKey: .gap) ?? d.gap
        mess = try c.decodeIfPresent(Double.self, forKey: .mess) ?? d.mess
        bold = try c.decodeIfPresent(Double.self, forKey: .bold) ?? d.bold
        tip = try c.decodeIfPresent(Double.self, forKey: .tip) ?? d.tip
        link = try c.decodeIfPresent(Double.self, forKey: .link) ?? d.link
        margin = try c.decodeIfPresent(Double.self, forKey: .margin) ?? d.margin
        pageNumber = try c.decodeIfPresent(Bool.self, forKey: .pageNumber) ?? d.pageNumber
        seed = try c.decodeIfPresent(Int.self, forKey: .seed) ?? d.seed
        layout = (try? c.decodeIfPresent(PageLayout.self, forKey: .layout)) ?? d.layout
        caption = try c.decodeIfPresent(Int.self, forKey: .caption) ?? d.caption
        figureSide = try c.decodeIfPresent(Bool.self, forKey: .figureSide) ?? d.figureSide
        hand = try? c.decodeIfPresent(Hand.self, forKey: .hand)
        handID = try c.decodeIfPresent(String.self, forKey: .handID) ?? ""
        handName = try c.decodeIfPresent(String.self, forKey: .handName) ?? ""
        own = try? c.decodeIfPresent(Touch.self, forKey: .own)
    }
}

/// 页面上的一行
struct PlacedLine {
    var box: Box
    var x, y, slope, scale, phase: Double
    /// 对应原文第几行
    var row: Int
    var sign: Int
    /// 尺子画的线，不跟着行起伏
    var still = false
    /// 是第几段内容；这一行由哪几块拼成
    var index = -1
    var chunks: [Chunk] = []
    /// 单独拿出来的一块、直接写在纸上的一笔，见 Marks.swift
    var id: String? = nil
    var f = ""
    var ink: Int? = nil
    var note: Int? = nil
    var bounds: [Double] = []
}
/// 行里能单独挪动的一块：一个字、一个词、公式的一节、一张图
struct Chunk { var key: String; var f = ""; var start, count: Int; var x, w, a, d: Double }
/// 从正文里拿走、只按改动摆放的一块
struct Taken { var row: Int; var chunk: Chunk; var box: Box }

struct Page {
    static let width = 794.0, height = 1123.0
    var lines: [PlacedLine] = []
    /// 内容没变时不用重画
    var signature: Int {
        var h = Hasher()
        for l in lines { h.combine(l.sign); h.combine(l.x); h.combine(l.y); h.combine(l.slope) }
        return h.finalize()
    }
}

struct Manuscript {
    var pages: [Page]
    var missing: [String]
    var taken: [Taken] = []
}

/// 备用字体里一个字的包围盒（字号为 1，y 向上为正）
struct FallbackMetrics { var left, right, ascent, descent: Double }

func isHan(_ c: String) -> Bool {
    guard let u = c.unicodeScalars.first?.value else { return false }
    return (0x3400...0x9fff).contains(u) || (0xf900...0xfaff).contains(u)
}
/// 分题号：1-1、1.、一、例1、第3题
func isQuestionHead(_ s: String) -> Bool {
    s.range(of: #"^(\d+-\d+[　 (]|\d{1,2}[.、．)）](?!\d)|[（(]?[一二三四五六七八九十]{1,3}[)）、]|例\s*\d|第.{1,3}题)"#, options: .regularExpression) != nil
}
func isCJKPunct(_ c: String) -> Bool {
    guard let u = c.unicodeScalars.first?.value else { return false }
    return (0x3000...0x30ff).contains(u)
}
