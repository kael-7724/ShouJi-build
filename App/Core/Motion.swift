import Foundation

/// What one letter does at a moment, against its place in the row. Lengths in letter heights of the text, turns in radians.
struct Pose: Equatable, Sendable {
    var x = 0.0, y = 0.0, sx = 1.0, sy = 1.0, r = 0.0, a = 1.0
    /// Its share of the row's width; how far its top and its foot are pulled in, in heights of the row; the thickness of the pen; where its waist sits; how much of it is written.
    var m = 1.0, top = 0.0, foot = 0.0, fat = 1.0, mid = 0.0, trim = 1.0
    /// One movement on top of another.
    static func + (p: Pose, q: Pose) -> Pose { Pose(x: p.x + q.x, y: p.y + q.y, sx: p.sx * q.sx, sy: p.sy * q.sy, r: p.r + q.r, a: p.a * q.a, m: p.m * q.m, top: p.top + q.top, foot: p.foot + q.foot, fat: p.fat * q.fat, mid: p.mid + q.mid, trim: min(p.trim, q.trim)) }
    var all: [Double] { [x, y, sx, sy, r, a, m, top, foot, fat, mid, trim] }
}

/// All the ways a word moves on its card, as plain functions of time in seconds.
/// The Android app has the same ones (core/Motion.kt); a test holds the two against each other.
enum Motion {
    enum Enter: Int, CaseIterable, Sendable { case grow, hang, focus, rain, stamp, flag, write, fatten, rows, tunnel, slats, flip, gather, collide, jelly, domino, swing }
    enum Idle: Int, CaseIterable, Sendable { case flux, skyline, roots, waist, ink, flag, focus, teeter, hop }
    enum Turn: Int, CaseIterable, Sendable { case hop, flip, surge, pulse, wave }
    enum Gloss: Int, CaseIterable, Sendable { case pop, drop, stamp, rise, flip, fan }
    enum Pass: Int, CaseIterable, Sendable { case rocket, crush, blast, collect, sweep, unwrite, thin, vortex, balloon }
    enum Lose: Int, CaseIterable, Sendable { case crumble, wind, melt, deflate, roll }

    /// A letter: its place in the word, how far it stands from the middle, half its height, and a number that makes this card unlike the last.
    struct Letter: Sendable { var i: Int, n: Int, c: Double, h = 0.5, seed: Int }

    // MARK: curves
    static func unit(_ t: Double) -> Double { max(0, min(1, t)) }
    static func out(_ t: Double) -> Double { let u = 1 - unit(t); return 1 - u * u * u }
    static func back(_ t: Double) -> Double { let u = unit(t) - 1; return 1 + 2.9 * u * u * u + 1.9 * u * u }
    static func bounce(_ t: Double) -> Double {
        var u = unit(t); let k = 7.5625, d = 2.75
        if u < 1 / d { return k * u * u }
        if u < 2 / d { u -= 1.5 / d; return k * u * u + 0.75 }
        if u < 2.5 / d { u -= 2.25 / d; return k * u * u + 0.9375 }
        u -= 2.625 / d; return k * u * u + 0.984375
    }
    static func elastic(_ t: Double) -> Double { let u = unit(t); return u == 0 || u == 1 ? u : pow(2, -9 * u) * sin((u * 9 - 0.75) * 2 * .pi / 3) + 1 }
    /// A swing that dies away.
    static func ring(_ t: Double, _ turns: Double, _ loss: Double) -> Double { t < 0 ? 0 : exp(-loss * t) * cos(2 * .pi * turns * t) }
    private static func bump(_ u: Double, _ at: Double, _ width: Double) -> Double { let d = (u - at) / width; return exp(-d * d) }
    /// Chance that can be played again: always the same for the same numbers, between -1 and 1.
    static func luck(_ i: Int, _ seed: Int, _ k: Int) -> Double {
        var x = UInt32(truncatingIfNeeded: i &* 374_761_393 &+ seed &* 668_265_263 &+ k &* 1_274_126_177)
        x = (x ^ (x >> 13)) &* 1_274_126_177; x ^= x >> 16
        return Double(x % 20001) / 10000 - 1
    }

    // MARK: a word comes in
    static func enter(_ kind: Enter, _ l: Letter, _ t: Double) -> Pose {
        var p = Pose(); guard t > 0 else { p.a = 0; return p }; let n = Double(l.n), i = Double(l.i), gap = min(0.05, 0.36 / n), late = t - i * gap
        func a(_ s: Int) -> Double { luck(l.i, l.seed, s) }
        switch kind {
        case .grow: let u = late / 0.75; p.top = 1 - elastic(u); p.a = u > 0 ? 1 : 0
        case .hang: let u = late / 0.75; p.foot = 1 - elastic(u); p.a = u > 0 ? 1 : 0
        case .focus:
            // A glass runs along the word: whoever is under it takes the whole width.
            let s = t / 0.62 * (n + 0.6) - 0.8, g = 1 - out((t - 0.5) / 0.35), d = i - s; p.m = 1 + 9 * exp(-d * d * 1.3) * g; if d > 0.9 { p.m = max(0.001, p.m - g) }; p.a = d < 1.2 ? 1 : 0
        case .rain:
            let u = late / 0.62; p.y = -9 * (1 - bounce(u)); p.a = u > 0 ? 1 : 0; let hit = 0.3 * bump(u, 0.364, 0.07) + 0.16 * bump(u, 0.727, 0.05); p.top = hit; p.r = a(1) * 0.35 * (1 - unit(u / 0.36))
        case .stamp:
            let step = min(0.08, 0.55 / n), u = (t - i * step) / 0.16; p.sx = 1 + 2.6 * (1 - out(u)); p.sy = p.sx; p.a = unit(u * 2.5); p.r = a(1) * 0.7 * (1 - out(u))
            // Every letter that lands makes the others jump.
            for j in 0..<l.n where j != l.i { let since = t - Double(j) * step - 0.13; if since > 0, since < 0.3 { p.y += 0.16 * ring(since, 9, 14) * (abs(j - l.i) < 3 ? 1 : 0.5) } }
        case .flag: let k = exp(-3.2 * t); p.x = -9 * (1 - out(t / 0.45)); p.y = 2.4 * k * sin(10 * t - i * 0.8); p.r = 0.5 * k * cos(10 * t - i * 0.8); p.a = unit(t * 9)
        case .write: p.trim = out((t - i * min(0.07, 0.5 / n)) / 0.5); p.fat = 0.35 + 0.65 * back((t - 0.5) / 0.4); p.a = p.trim > 0 ? 1 : 0
        case .fatten: let u = (t - 0.12 - i * gap) / 0.45; p.fat = 0.05 + 0.95 * back(u); p.a = unit(t * 10)
        case .rows, .tunnel, .slats: break // the stage plays these with several copies of the word
        case .flip: let u = late / 0.5; p.sx = cos((1 - out(u)) * .pi * 1.5); p.a = u > 0 ? 1 : 0
        case .gather: let u = (t - 0.12 * (a(4) + 1) / 2) / 0.6, k = 1 - back(u); p.x = a(1) * 6 * k; p.y = a(2) * 8 * k; p.r = a(3) * 4 * (1 - out(u)); p.sx = 0.4 + 0.6 * out(u); p.sy = p.sx; p.a = unit(u * 4)
        case .collide:
            let side: Double = l.c < 0 ? -1 : 1, hit = 0.24
            if t < hit { let u = t / hit; p.x = side * 9 * (1 - u * u) } else { let s = t - hit, q = exp(-6 * s) * sin(2 * .pi * 2.2 * s); p.m = 1 + 0.9 * q * side * (l.i % 2 == 0 ? 1 : -1); p.top = 0.22 * abs(a(1)) * exp(-5 * s) * abs(sin(9 * s)); p.foot = 0.16 * abs(a(2)) * exp(-5 * s) * abs(sin(8 * s)) }
        case .jelly: let s = 0.7 * ring(t - 0.02 * abs(l.c), 2.4, 5.5) * unit(t * 12); p.sx = max(0.1, 1 + s * 0.6); p.sy = max(0.1, 1 - 0.7 * s); p.x = l.c * s * 0.6; p.a = unit(t * 10)
        case .domino: let u = late / 0.6, v = .pi / 2 * (1 - bounce(u)); p.r = v; p.x = l.h * sin(v); p.y = l.h * (1 - cos(v)); p.a = unit(u * 7)
        case .swing:
            // The whole word hangs from a nail above it.
            let arm = l.h + 1, drop = -9 * (1 - out(t / 0.3)), v = 0.5 * ring(t, 1.15, 2.7); p.x = l.c * cos(v) - arm * sin(v) - l.c; p.y = l.c * sin(v) + arm * cos(v) - arm + drop; p.r = v; p.a = unit(t * 8)
        }
        return p
    }

    // MARK: it waits
    /// How much the waiting has set in.
    static func calmed(_ t: Double) -> Double { let u = unit((t - 0.9) / 0.9); return u * u * (3 - 2 * u) }
    static func idle(_ kind: Idle, _ l: Letter, _ t: Double) -> Pose {
        var p = Pose(); let g = calmed(t); guard g > 0 else { return p }; let i = Double(l.i), n = Double(l.n), t = t - 0.9
        switch kind {
        case .flux: p.m = 1 + 0.62 * g * sin(1.9 * t - i * 0.8)
        case .skyline: p.top = 0.13 * g * (1 - cos(1.8 * t - i * 0.75))
        case .roots: p.foot = 0.13 * g * (1 - cos(1.8 * t - i * 0.75))
        case .waist: p.mid = 0.27 * g * sin(1.9 * t - i * 0.65)
        case .ink: p.fat = 1 + 0.34 * g * sin(2.1 * t - i * 0.6); p.m = 1 + 0.2 * g * sin(2.1 * t - i * 0.6)
        case .flag: p.y = 0.3 * g * sin(2.2 * t - i * 0.55); p.r = 0.06 * g * cos(2.2 * t - i * 0.55)
        case .focus: let s = (n - 1) / 2 * (1 - cos(0.85 * t)), d = i - s; p.m = 1 + 1.9 * g * exp(-d * d / 1.3)
        case .teeter: let v = 0.12 * g * (1 - cos(2.3 * t)); if l.i % 2 == 0 { p.top = v } else { p.foot = v }
        case .hop: let k = t / 0.24, turn = Int(k) % (l.n + 5); if turn == l.i { let u = k - Double(Int(k)), v = sin(.pi * u) * g; p.y = -0.42 * v; p.top = 0.1 * cos(2 * .pi * u) * g; p.m = 1 + 0.3 * v }
        }
        return p
    }

    // MARK: it is turned over
    static func turn(_ kind: Turn, _ l: Letter, _ t: Double) -> Pose {
        var p = Pose(); let i = Double(l.i), u = (t - i * min(0.035, 0.25 / Double(l.n))) / 0.45; guard u > 0 else { return p }; let v = sin(.pi * unit(u))
        switch kind {
        case .hop: p.y = -0.7 * v; p.top = 0.12 * v
        case .flip: p.sx = cos(2 * .pi * out(u))
        case .surge: p.m = 1 + 2.4 * v
        case .pulse: p.fat = 1 + 0.5 * v
        case .wave: p.top = 0.3 * v; p.foot = 0.1 * v
        }
        return p
    }
    /// Its meaning, character by character.
    static func gloss(_ kind: Gloss, _ l: Letter, _ t: Double) -> Pose {
        var p = Pose(); let late = t - 0.06 - Double(l.i) * min(0.03, 0.4 / Double(l.n)); guard late > 0 else { p.a = 0; return p }
        switch kind {
        case .pop: p.sx = max(0, elastic(late / 0.6)); p.sy = p.sx
        case .drop: let u = late / 0.5; p.y = -2.4 * (1 - bounce(u)); p.a = unit(u * 5)
        case .stamp: let u = late / 0.15; p.sx = 1 + 1.8 * (1 - out(u)); p.sy = p.sx; p.a = unit(u * 2)
        case .rise: let u = late / 0.42; p.y = 1.5 * (1 - back(u)); p.a = unit(u * 3)
        case .flip: let u = late / 0.38; p.sy = max(0.02, back(u)); p.y = 0.5 * (1 - back(u)); p.a = unit(u * 4)
        case .fan: let u = late / 0.45; p.r = -1.5 * (1 - back(u)); p.x = -0.8 * (1 - back(u)); p.sx = 0.3 + 0.7 * out(u); p.sy = p.sx; p.a = unit(u * 4)
        }
        return p
    }

    // MARK: it goes
    /// How long a letter may still be on its way.
    static let flight = 1.25
    /// How long the next word waits for the last one to get out of its way.
    static func pause(_ kind: Pass) -> Double { switch kind { case .blast: 0.16; case .rocket, .crush, .balloon: 0.26; case .collect, .sweep, .unwrite, .thin, .vortex: 0.34 } }
    /// (gx, gy): the way from this letter to the head of the progress bar.
    static func pass(_ kind: Pass, _ l: Letter, _ t: Double, _ gx: Double, _ gy: Double) -> Pose {
        var p = Pose(); let i = Double(l.i), gap = min(0.03, 0.2 / Double(l.n)), late = t - i * gap
        func a(_ s: Int) -> Double { luck(l.i, l.seed, s) }
        switch kind {
        case .rocket: let u = max(0, late); if u < 0.1 { p.top = 0.2 * sin(.pi / 2 * u / 0.1) } else { let v = u - 0.1; p.top = 0.2 * (1 - unit(v * 9)); p.y = -130 * v * v }
        case .crush: let u = unit(late / 0.28), e = u * u; p.foot = 0.97 * e; p.fat = 1 - 0.5 * e; p.a = u < 1 ? 1 : 0
        case .blast: let u = t / 0.6, way = atan2(a(1) * 1.4 - 0.2, l.c + a(2) * 0.8), far = (8 + 4 * a(3)) * out(u); p.x = cos(way) * far; p.y = sin(way) * far + 5 * unit(u) * unit(u); p.r = a(4) * 5 * out(u); p.sx = 1 - 0.45 * out(u); p.sy = p.sx; p.a = 1 - unit((u - 0.3) / 0.5)
        case .collect: let u = unit((late - 0.02) / 0.36), e = u * u * (2.2 * u - 1.2); p.x = gx * u * u; p.y = gy * e; p.r = a(1) * 3 * u * u; p.sx = 1 - 0.92 * u * u; p.sy = p.sx; p.a = u < 1 ? 1 : 0
        case .sweep: let u = t / 0.36 * (Double(l.n) + 0.5) - i; p.m = max(0.001, 1 - unit(u)); p.a = u < 1 ? 1 : 0
        case .unwrite: p.trim = 1 - out(late / 0.3); p.a = p.trim > 0.01 ? 1 : 0
        case .thin: let u = unit(late / 0.3); p.fat = max(0.03, 1 - u * 1.1); p.y = -2 * u * u; p.a = 1 - unit((u - 0.7) / 0.3)
        case .vortex: let u = unit(t / 0.46), v = 7.5 * u * u, far = l.c * (1 - u) * (1 + 0.5 * sin(.pi * u)); p.x = far * cos(v) - l.c; p.y = far * sin(v) * 0.9 - 0.5 * u; p.r = v; p.sx = 1 - u; p.sy = p.sx; p.a = u < 1 ? 1 : 0
        case .balloon: let u = (t - 0.14 * (a(1) + 1) / 2) / 0.18; p.fat = 1 + 1.5 * unit(u); p.sx = 1 + 0.15 * unit(u); p.sy = p.sx; p.a = u < 1 ? 1 : 0
        }
        return p
    }
    /// `side`: -1 swiped to the left, 1 to the right.
    static func lose(_ kind: Lose, _ l: Letter, _ t: Double, _ side: Double) -> Pose {
        var p = Pose(); func a(_ s: Int) -> Double { luck(l.i, l.seed, s) }; let wait = Double(side > 0 ? l.n - 1 - l.i : l.i)
        switch kind {
        case .crumble: let u = max(0, t - 0.08 * (a(1) + 1)); p.y = -2 * u + 34 * u * u; p.x = side * (3 + 3 * a(2)) * u; p.r = a(3) * 6 * u
        case .wind: let u = max(0, t - 0.018 * wait); p.x = side * (3 * u + 40 * u * u); p.y = -2 * sin(u * 5 + a(1)) * unit(u * 4); p.r = side * 5 * u; p.a = 1 - unit((u - 0.35) / 0.3)
        case .melt: let u = max(0, t - 0.05 * (a(1) + 1)); p.foot = -0.45 * out(u / 0.45); p.top = 0.9 * unit((u - 0.08) / 0.4) * unit((u - 0.08) / 0.4); p.fat = 1 - 0.4 * unit(u / 0.4); p.y = 30 * unit(u - 0.16) * unit(u - 0.16); p.a = 1 - unit((u - 0.34) / 0.2)
        case .deflate: let u = max(0, t - 0.04 * (a(1) + 1)); p.top = 0.86 * bounce(u / 0.42); p.fat = 1 - 0.55 * unit(u / 0.3); p.r = a(2) * 0.5 * unit(u / 0.3); p.y = 40 * unit(u - 0.34) * unit(u - 0.34)
        case .roll: let u = max(0, t - 0.03 * wait); p.x = side * 40 * u * u; p.r = side * 30 * u * u
        }
        return p
    }
}

/// Deals every kind once, in a new order, before any comes again.
struct Bag<Kind: CaseIterable & Equatable & Sendable>: Sendable {
    private var left: [Kind] = [], last: Kind?
    init() {}
    mutating func draw() -> Kind {
        if left.isEmpty { left = Array(Kind.allCases).shuffled(); if left.count > 1, left.last == last { left.swapAt(0, left.count - 1) } }
        last = left.removeLast(); return last!
    }
}
