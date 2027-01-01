import Foundation

/// Our own letters: bare strokes in a box that can be pulled to any width and height while the pen stays as thick as it is.
/// Heights are told in four lines: 0 the top of b, 1 the top of x, 2 the foot of x, 3 the foot of p. A star rounds the corner.
/// The same table serves the Android app (core/Script.kt).
enum Script {
    static let table = """
    a 1 0.02,1.27 0.02,1* 1,1* 1,2|1,1.47 0,1.47* 0,2* 1,2
    b 1 0,0 0,2|0,1 1,1* 1,2* 0,2
    c 1 1,1.29 1,1* 0,1* 0,2* 1,2* 1,1.71
    d 1 1,0 1,2|1,1 0,1* 0,2* 1,2
    e 1 0,1.5 1,1.5 1,1* 0,1* 0,2* 1,2* 1,1.77
    f 0.7 1,0 0.42,0* 0.42,2|0,1 1,1
    g 1 1,1 0,1* 0,2* 1,2|1,1 1,3* 0,3
    h 1 0,0 0,2|0,1 1,1* 1,2
    i 0 0,1 0,2|0,0.38 0,0.4
    j 0.5 1,1 1,3* 0,3|1,0.38 1,0.4
    k 0.95 0,0 0,2|1,1 0,1.56|0.34,1.37 1,2
    l 0 0,0 0,2
    m 1.7 0,1 0,2|0,1 0.5,1* 0.5,2|0.3,1 1,1* 1,2
    n 1 0,1 0,2|0,1 1,1* 1,2
    o 1 @0,1* 1,1* 1,2* 0,2*
    p 1 0,1 0,3|0,1 1,1* 1,2* 0,2
    q 1 1,1 1,3|1,1 0,1* 0,2* 1,2
    r 0.7 0,1 0,2|0,1 1,1* 1,1.3
    s 1 1,1.27 1,1* 0,1* 0,1.5* 1,1.5* 1,2* 0,2* 0,1.73
    t 0.72 0.4,0.3 0.4,2* 1,2|0,1 1,1
    u 1 0,1 0,2* 1,2|1,1 1,2
    v 1 0,1 0.5,2 1,1
    w 1.95 0,1 0.25,2 0.5,1.25 0.75,2 1,1
    x 1 0,1 1,2|1,1 0,2
    y 1 0,1 0,2* 1,2|1,1 1,3* 0,3
    z 0.95 0,1 1,1 0,2 1,2
    A 1 0,2 0,0* 1,0* 1,2|0,1.15 1,1.15
    B 1 0,2 0,0 1,0* 1,0.95* 0,0.95|0,0.95 1,0.95* 1,2* 0,2
    C 1 1,0.5 1,0* 0,0* 0,2* 1,2* 1,1.5
    D 1 @0,0 1,0* 1,2* 0,2
    E 0.85 1,0 0,0 0,2 1,2|0,1 0.85,1
    F 0.85 1,0 0,0 0,2|0,1 0.85,1
    G 1 1,0.5 1,0* 0,0* 0,2* 1,2* 1,1.1 0.5,1.1
    H 1 0,0 0,2|1,0 1,2|0,1 1,1
    I 0 0,0 0,2
    J 0.8 1,0 1,2* 0,2* 0,1.5
    K 1 0,0 0,2|1,0 0,1.1|0.3,0.8 1,2
    L 0.8 0,0 0,2 1,2
    M 1.5 0,2 0,0 0.5,1.2 1,0 1,2
    N 1 0,2 0,0 1,2 1,0
    O 1 @0,0* 1,0* 1,2* 0,2*
    P 1 0,2 0,0 1,0* 1,1.1* 0,1.1
    Q 1 @0,0* 1,0* 1,2* 0,2*|0.6,1.6 1.05,2.1
    R 1 0,2 0,0 1,0* 1,1.1* 0,1.1|0.5,1.1 1,2
    S 1 1,0.45 1,0* 0,0* 0,1* 1,1* 1,2* 0,2* 0,1.55
    T 1 0,0 1,0|0.5,0 0.5,2
    U 1 0,0 0,2* 1,2* 1,0
    V 1 0,0 0.5,2 1,0
    W 1.95 0,0 0.25,2 0.5,0.6 0.75,2 1,0
    X 1 0,0 1,2|1,0 0,2
    Y 1 0,0 0.5,1 1,0|0.5,1 0.5,2
    Z 1 0,0 1,0 0,2 1,2
    ' 0 0,0 0,0.45
    - 0.6 0,1.5 1,1.5
    / 0.8 1,0 0,2
    ( 0.4 1,0 0,0* 0,2* 1,2
    ) 0.4 0,0 1,0* 1,2* 0,2
    . 0 0,1.99 0,2
    , 0.2 1,1.9 0,2.3
    0 1 @0,0* 1,0* 1,2* 0,2*
    1 0.5 0,0.4 1,0 1,2
    2 1 0,0.5 0,0* 1,0* 1,0.9* 0,2 1,2
    3 1 0,0.45 0,0* 1,0* 1,0.95* 0.4,0.95|0.4,0.95 1,0.95* 1,2* 0,2* 0,1.55
    4 1 0.72,2 0.72,0 0,1.4 1,1.4
    5 1 1,0 0,0 0,0.85 1,0.85* 1,2* 0,2* 0,1.55
    6 1 1,0.45 1,0* 0,0* 0,2* 1,2* 1,0.9* 0,0.9
    7 1 0,0 1,0 0.35,2
    8 1 @0,0* 1,0* 1,2* 0,2*|0,0.95 1,0.95
    9 1 1,1.1 0,1.1* 0,0* 1,0* 1,2* 0,2* 0,1.55
    … 1.4 0,1.99 0,2|0.5,1.99 0.5,2|1,1.99 1,2
    """
    struct Node: Sendable { var x: Double, y: Double, round: Bool }
    struct Sign: Sendable { var wide: Double, strokes: [(closed: Bool, nodes: [Node])] }
    static let signs: [Character: Sign] = {
        var out: [Character: Sign] = [" ": Sign(wide: 0.5, strokes: [])]
        for row in table.split(separator: "\n") {
            let row = row.trimmingCharacters(in: .whitespaces), parts = row.split(separator: " ", maxSplits: 2); guard parts.count == 3 else { continue }
            out[parts[0].first!] = Sign(wide: Double(parts[1])!, strokes: parts[2].split(separator: "|").map { stroke in
                (stroke.hasPrefix("@"), stroke.drop { $0 == "@" }.split(separator: " ").map { node in let round = node.hasSuffix("*"), at = node.prefix(node.count - (round ? 1 : 0)).split(separator: ","); return Node(x: Double(at[0])!, y: Double(at[1])!, round: round) })
            })
        }
        return out
    }()
    /// How much of the height the tops and the tails of a line need.
    static func zones(_ text: String) -> (top: Double, tail: Double, dots: Bool) {
        let tall = text.contains { "bdfhkl'/()".contains($0) || $0.isUppercase || $0.isNumber }, dotted = text.contains { "ijt".contains($0) }
        return (tall ? 0.25 : dotted ? 0.16 : 0, text.contains { "gjpqy".contains($0) } ? 0.2 : text.contains(",") ? 0.1 : 0, text.contains { "ij".contains($0) })
    }

    /// A drawn letter: moves, lines and curves around its own middle. 0 x y, 1 x y, 2 x1 y1 x2 y2 x y.
    typealias Trace = [Double]
    /// `lines`: where the four heights lie, from the middle of the box; `w`: between the middles of the outer strokes.
    static func trace(_ sign: Sign, w: Double, lines: (Double, Double, Double, Double)) -> Trace {
        var out: Trace = []; let most = 0.62 * min(w, lines.2 - lines.1)
        func y(_ v: Double) -> Double { v <= 1 ? lines.0 + (lines.1 - lines.0) * v : v <= 2 ? lines.1 + (lines.2 - lines.1) * (v - 1) : lines.2 + (lines.3 - lines.2) * (v - 2) }
        for stroke in sign.strokes {
            let p = stroke.nodes.map { (x: ($0.x - 0.5) * w, y: y($0.y), round: $0.round) }, n = p.count
            // How much of the way from corner a towards corner b its curve may take.
            func cut(_ a: Int, _ b: Int) -> (Double, Double) {
                let dx = p[b].x - p[a].x, dy = p[b].y - p[a].y, far = (dx * dx + dy * dy).squareRoot(); guard far > 0.001 else { return (0, 0) }
                let d = min(far * (p[b].round ? 0.5 : 0.85), most) / far; return (dx * d, dy * d)
            }
            for i in 0..<(stroke.closed ? n + 1 : n) {
                let k = i % n, a = p[k], isEnd = !stroke.closed && (i == 0 || i == n - 1)
                if !a.round || isEnd { out += [i == 0 ? 0 : 1, a.x, a.y]; continue }
                let back = cut(k, (k + n - 1) % n), on = cut(k, (k + 1) % n)
                if i == 0 { out += [0, a.x + on.0, a.y + on.1]; continue }
                out += [1, a.x + back.0, a.y + back.1, 2, a.x + back.0 * 0.44, a.y + back.1 * 0.44, a.x + on.0 * 0.44, a.y + on.1 * 0.44, a.x + on.0, a.y + on.1]
            }
        }
        return out
    }
}

/// One letter as it stands in its row at this moment, told from the middle of the row's box.
struct Block { var i: Int, x: Double, y: Double, w: Double, h: Double, pen: Double, trace: Script.Trace }

/// A row of letters that always fills its box, however the letters share it among themselves.
struct Row: Sendable {
    let text: String, signs: [Script.Sign], zones: (top: Double, tail: Double, dots: Bool)
    init(_ text: String) { let known = text.filter { Script.signs[$0] != nil }; self.text = known; signs = known.map { Script.signs[$0]! }; zones = Script.zones(known) }

    /// The thickness of the pen for a box of this size, when the letters stand still.
    func pen(_ w: Double, _ h: Double) -> Double {
        min(0.3 * pitch(w), h * 0.115, w * 0.16)
    }
    /// The room of an ordinary letter when the row is this wide.
    func pitch(_ w: Double) -> Double { let n = Double(signs.count), wide = signs.reduce(0) { $0 + $1.wide }; return w / (0.59 * wide + 0.3 * n + 0.11 * (n - 1)) }
    func lay(_ w: Double, _ h: Double, _ poses: [Pose], pen most: Double = .infinity) -> [Block] {
        guard !signs.isEmpty else { return [] }
        let pen = min(pen(w, h), most), share = poses.map { min(1, $0.m * 1.4) }, all = share.reduce(0, +)
        var wide = 0.0; for (s, p) in zip(signs, poses) { wide += s.wide * p.m }
        var gap = 0.37 * pen; let rest = w - pen * all - gap * max(0, all - 1); var unit = wide > 0.05 ? max(0, rest) / wide : 0
        // Only bars, as in "ill": they move apart a little and stand in the middle.
        if wide <= 0.05 { gap = min(pen * 1.1, all > 1 ? (w - pen * all) / (all - 1) : 0); unit = 0 }
        var x = -(unit * wide + pen * all + gap * max(0, all - 1)) / 2; if unit > 0 { x = -w / 2 }
        var out: [Block] = []
        for (i, sign) in signs.enumerated() {
            let p = poses[i], s = share[i], width = sign.wide * p.m * unit, room = pen * s + width
            defer { x += room + gap * s }
            let top = -h / 2 + h * p.top, foot = h / 2 - h * p.foot, tall = foot - top; guard tall > 1, s > 0.02, p.a > 0.01 else { continue }
            let thick = max(0.6, min(pen * s * p.fat, tall * 0.2)), half = thick / 2, upper = zones.top > 0 ? max(zones.top * tall, zones.dots ? min(2.3 * thick, tall * 0.3) : 0) : 0, mid = (top + foot) / 2
            let l0 = top + half - mid, l3 = foot - half - mid, l1 = l0 + upper, l2 = l3 - zones.tail * tall, shift = max(-upper * 0.7, min(p.mid * (l2 - l1), (l2 - l1) * 0.45))
            out.append(Block(i: i, x: x + room / 2, y: mid, w: width, h: tall, pen: thick, trace: Script.trace(sign, w: width, lines: (l0, l1 + shift, l2, l3))))
        }
        return out
    }
}
