import Foundation

/// 用户在 App 里补写的字；s 为每一笔的 x,y,轻重（em）
struct UserGlyph: Codable, Identifiable { var id: String; var c: String; var s: [[Double]] }

struct GlyphLibrary {
    private(set) var glyphs: [String: [Glyph]] = [:]
    var disabled: Set<String> = []
    /// 朋友的账号：没有“自己的笔迹”这一套，写过的字直接混进造出来的字迹里。和网页版一样
    var mixed = false
    /// 内容变化时加一，排版缓存据此失效
    var version = 0

    private struct Raw: Decodable { let c: String; let w, t, b: Double; let s: [[Double]]?; let f: [[Int]]?; let i: String?; let r: Int?; let o: [[Double]]?; let m: Int?; let v: [[Double]]? }
    private static func points(_ q: [Double]) -> [InkPoint] { stride(from: 0, to: q.count - 2, by: 3).map { InkPoint(x: q[$0] / 1000, y: q[$0 + 1] / 1000, w: q[$0 + 2] / 100) } }
    /// 没写过的字，按你的笔画习惯推算
    var shelf: InferredShelf?
    /// 造字迹用的开源骨架
    var bones: BoneShelf?
    /// 补写清单：以前从照片提取过、现在要亲手重写的字
    private(set) var todo: [String] = []
    private var standIns: [String: Glyph] = [:]
    /// 字母和符号没写时用它顶着
    static let pad: Hand = { var h = Hand(); h.p["slant"] = 0.25; return h }()

    init() {}
    /// 清单文件：all 是全部的字，han 是其中汉字的推算字形
    init(todo json: Data) throws {
        struct List: Decodable { let all: [String]; let han: [Raw] }
        let l = try JSONDecoder().decode(List.self, from: json)
        todo = l.all
        standIns = Self.prepare(l.han)
    }
    /// 有没有亲手写过
    func written(_ c: String) -> Bool { glyphs[c]?.isEmpty == false }
    init(json: Data) throws {
        for g in try JSONDecoder().decode([Raw].self, from: json) {
            guard let s = g.s, let f = g.f else { continue }
            let strokes = zip(s, f).map { q, e in
                GlyphStroke(points: Self.points(q),
                            freeStart: e[0] != 0, freeEnd: e[1] != 0, part: e[2], real: g.r == 1)
            }
            let dup = glyphs[g.c]?.count ?? 0
            glyphs[g.c, default: []].append(Glyph(id: g.i ?? "b\(g.c)-\(dup)", char: g.c, w: g.w / 1000, t: g.t / 1000, b: g.b / 1000, strokes: strokes, whole: g.o?.map(Self.points), linkable: g.m != nil))
        }
    }

    mutating func insert(_ u: UserGlyph) {
        let g = Self.glyph(from: u)
        glyphs[u.c]?.removeAll { $0.id == u.id }
        glyphs[u.c, default: []].insert(g, at: 0)
        version += 1
    }
    mutating func remove(id: String, char: String) {
        glyphs[char]?.removeAll { $0.id == id }
        if glyphs[char]?.isEmpty == true { glyphs[char] = nil }
        version += 1
    }
    mutating func setDisabled(_ id: String, _ off: Bool) {
        if off { disabled.insert(id) } else { disabled.remove(id) }
        version += 1
    }
    func usable(_ c: String) -> [Glyph] { (glyphs[c] ?? []).filter { !disabled.contains($0.id) } }

    func inferred(_ c: String) -> Glyph? { isHan(c) ? standIns[c] ?? shelf?.glyph(c) : bones?.glyph(Self.pad, c) }

    /// 推算字的数据文件
    static func inferred(json: Data) throws -> [String: Glyph] { prepare(try JSONDecoder().decode([Raw].self, from: json)) }
    private static func prepare(_ list: [Raw]) -> [String: Glyph] {
        var out: [String: Glyph] = [:]
        for g in list {
            guard let o = g.o else { continue }
            let P = o.map(points)
            out[g.c] = Glyph(id: "y" + g.c, char: g.c, w: g.w / 1000, t: g.t / 1000, b: g.b / 1000,
                             strokes: P.enumerated().map { GlyphStroke(points: $1, freeStart: true, freeEnd: true, part: $0) }, whole: P, spread: g.v, linkable: true)
        }
        return out
    }

    static func glyph(from u: UserGlyph) -> Glyph {
        let h = penWidth / 2
        let P = u.s.map { p in stride(from: 0, to: p.count - 2, by: 3).map { InkPoint(x: p[$0], y: p[$0 + 1], w: p[$0 + 2]) } }
        let all = P.joined(), xs = all.map(\.x), ys = all.map(\.y)
        let x0 = xs.min() ?? 0, x1 = xs.max() ?? 0, t = ys.min() ?? 0, b = ys.max() ?? 0
        let strokes = P.enumerated().map { k, p in
            GlyphStroke(points: p.map { InkPoint(x: $0.x - x0 + h, y: $0.y, w: $0.w) }, freeStart: p.count > 3, freeEnd: p.count > 3, part: k, real: true)
        }
        return Glyph(id: u.id, char: u.c, w: x1 - x0 + penWidth, t: t - h, b: b + h, strokes: strokes, isUser: true)
    }
}

/// 推算字分成 64 个小文件，用到才读
final class InferredShelf: @unchecked Sendable {
    private let load: (Int) -> Data?
    private let lock = NSLock()
    private var boxes: [Int: [String: Glyph]] = [:]
    init(_ load: @escaping (Int) -> Data?) { self.load = load }

    func glyph(_ c: String) -> Glyph? {
        guard isHan(c), let u = c.unicodeScalars.first?.value else { return nil }
        let k = Int(u % 64)
        lock.lock(); defer { lock.unlock() }
        if boxes[k] == nil { boxes[k] = load(k).flatMap { try? GlyphLibrary.inferred(json: $0) } ?? [:] }
        return boxes[k]?[c]
    }
}
