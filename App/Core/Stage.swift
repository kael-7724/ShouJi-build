import Foundation

/// One character of a laid-out meaning: the middle of it against the middle of the text, and its outline.
struct Glyph<Outline> { var x: Double, y: Double, outline: Outline }
/// `tall`: how much the characters are pulled upwards to fill their room.
struct Lettering<Outline> { var glyphs: [Glyph<Outline>] = [], em = 1.0, height = 0.0, tall = 1.0 }

/// Whatever can put the picture on the screen. All places are the middle of the thing. `light`: in the colour of the paper.
protocol Brush {
    associatedtype Outline
    /// The card: 0 the one in front, 1 the one lying under it.
    mutating func slab(_ depth: Int, x: Double, y: Double, w: Double, h: Double, r: Double, a: Double)
    /// A letter of the word, drawn with the pen.
    mutating func trace(_ trace: Script.Trace, pen: Double, trim: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double, light: Bool)
    mutating func letter(_ outline: Outline, em: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double)
    mutating func bit(_ shape: Int, x: Double, y: Double, size: Double, r: Double, a: Double)
    mutating func ring(x: Double, y: Double, radius: Double, width: Double, a: Double)
    mutating func star(x: Double, y: Double, radius: Double, r: Double)
    mutating func block(x: Double, y: Double, w: Double, h: Double)
    /// Until the next call only this window is drawn in; nil opens it again.
    mutating func window(_ box: (x: Double, y: Double, w: Double, h: Double)?)
    /// A capsule from its left end: the track of the progress bar, or what is done of it.
    mutating func bar(track: Bool, x: Double, y: Double, w: Double, h: Double)
}

/// The card table as a small game: what lies on it, what is flying off it, and where everything is at any moment.
/// The word fills its card whatever its length. The Android app has the same one (core/Stage.kt).
final class Stage<Outline> {
    /// Where a word stands: the middle of its box against the middle of the card, and how the card itself lies.
    private struct Spot { var y = 0.0, w = 0.0, h = 0.0, ox = 0.0, oy = 0.0, r = 0.0, s = 1.0 }
    private struct Flying { var outline: Outline, x: Double, y: Double, r: Double, c: Double, em: Double, tall: Double }
    private struct Flight { var rows: [Row], home: [Double], poses: [Pose], off: [(Double, Double)], spot: Spot, letters: [Flying], pass: Motion.Pass?, lose: Motion.Lose?, side: Double, start: Double, seed: Int, slab: (x: Double, y: Double, r: Double)? }
    private struct Bit { var x: Double, y: Double, vx: Double, vy: Double, fall: Double, size: Double, shape: Int, r: Double, spin: Double, start: Double, life: Double }
    private struct Ripple { var x: Double, y: Double, start: Double, far: Double }

    // Where things are on the screen.
    var cx = 0.0, cy = 0.0, w = 0.0, h = 0.0, barX = 0.0, barY = 0.0, barW = 0.0
    /// For those who asked their phone to keep still: things only fade.
    var calm = false
    var hasMore = true
    private(set) var isOver = false
    /// How much of the run is done; the bar swings there by itself.
    var part = 0.0
    /// The room inside the card, and the most of it a meaning may take.
    static var edge: Double { 17 }
    static var air: Double { 20 }

    private var rows: [Row] = [], home: [Double] = [], gloss = Lettering<Outline>()
    private var born = -99.0, turned: Double?, risen = -99.0, thumped = -99.0, scored = -99.0, arrived = -99.0, now = 0.0, seed = 1
    private var enter = Motion.Enter.rain, idle = Motion.Idle.flux, turn = Motion.Turn.hop, glossy = Motion.Gloss.pop
    private var enters = Bag<Motion.Enter>(), idles = Bag<Motion.Idle>(), turns = Bag<Motion.Turn>(), glosses = Bag<Motion.Gloss>(), passes = Bag<Motion.Pass>(), loses = Bag<Motion.Lose>()
    private var flights: [Flight] = [], bits: [Bit] = [], ripples: [Ripple] = [], rain = -99.0, drops = 0
    private var px = 0.0, py = 0.0, pvx = 0.0, pvy = 0.0, held = false, press = 0.0, pressing = false, finger = 0.0, partNow = 0.0, partV = 0.0
    private var fx: [Double] = [], fy: [Double] = [], fvx: [Double] = [], fvy: [Double] = []
    private(set) var streak = 0
    /// The next word waits this long for the last one to get out of its way.
    private var pause = 0.0
    private var count: Int { home.count }
    /// Pulled any taller than this, a long word could no longer be read.
    private var most = 0.0
    private var em: Double { w * 0.17 }
    private var full: Double { h - 2 * Self.edge }

    // MARK: what happens

    /// A word comes in, every part of it on a line of its own. `isTurned`: its meaning was already showing when the screen was last left.
    func deal(_ words: [String], _ gloss: Lettering<Outline>, isTurned: Bool, at now: Double) {
        rows = words.map(Row.init); self.gloss = gloss; born = now + pause; pause = 0; turned = isTurned ? now - 99 : nil; seed += 1; isOver = false
        enter = enters.draw(); idle = idles.draw(); settle()
    }
    /// A new layout after the screen changed its size; nothing starts again.
    func refit(_ gloss: Lettering<Outline>) { self.gloss = gloss; settle() }
    func reveal(x: Double, y: Double, at now: Double) {
        turned = now; turn = turns.draw(); glossy = glosses.draw(); guard !calm else { return }
        ripples.append(Ripple(x: x, y: y, start: now, far: 170)); spray(10, x, y, 260, now)
    }
    /// The word is known: it leaves in one of many ways. Every tenth in a row goes up with a bang.
    func pass(at now: Double) {
        streak += 1; let round = streak % 10 == 0, kind = round ? .blast : passes.draw(); launch(pass: kind, lose: nil, side: 0, slab: false, now); thumped = now; arrived = now + 0.45; scored = now
        guard !calm else { return }
        if kind == .blast || kind == .balloon { spray(round ? 90 : 34, cx, cy - h * 0.15, round ? 760 : 520, now + (kind == .balloon ? 0.12 : 0), wide: w * 0.4); rays(round ? 26 : 14, now) } else { spray(8 + min(streak, 10), cx, cy - h * 0.15, 300, now, wide: w * 0.4) }
        if round { for k in 0..<3 { ripples.append(Ripple(x: cx, y: cy, start: now + 0.09 * Double(k), far: 520 - 90 * Double(k))) } }
    }
    func lose(side: Double, at now: Double) { launch(pass: nil, lose: loses.draw(), side: side, slab: true, now); px = 0; py = 0; pvx = 0; pvy = 0; held = false; press = 0; pressing = false; risen = now; streak = 0 }
    /// A card comes back, or the run begins anew.
    func clear(at now: Double) { launch(pass: .crush, lose: nil, side: 0, slab: false, now); streak = 0; risen = now }
    func finish(_ word: Lettering<Outline>, at now: Double) {
        rows = []; gloss = word; born = now + 0.3; turned = nil; seed += 1; isOver = true; enter = .rain; rain = now; drops = 0; settle()
        if !calm { spray(80, cx, cy, 700, now, wide: w * 0.3); rays(24, now) }
    }
    func drag(_ x: Double, _ y: Double) { px = x; py = y; held = true }
    func release() { held = false }
    /// A finger rests on the card: the letters under it grow.
    func touch(_ down: Bool, x: Double = 0) { pressing = down; if down { finger = x - cx } }
    /// Nothing will move until something happens.
    var isResting: Bool { calm && flights.isEmpty && now - born > 1 && now - (turned ?? -99) > 1 && abs(partNow - part) < 0.001 && !held && abs(px) < 0.5 }

    private func settle() {
        most = min(full, 17 * (rows.map { $0.pitch(w - 2 * Self.edge) }.min() ?? 0) * Double(rows.count))
        home = rows.flatMap { row in let plain = Array(repeating: Pose(), count: row.signs.count), set = row.lay(w - 2 * Self.edge, most, plain); return row.signs.indices.map { i in set.first { $0.i == i }?.x ?? 0 } }
        let n = count + gloss.glyphs.count; fx = Array(repeating: px, count: n); fy = Array(repeating: py, count: n); fvx = Array(repeating: 0, count: n); fvy = fvx
    }
    private func launch(pass: Motion.Pass?, lose: Motion.Lose?, side: Double, slab: Bool, _ now: Double) {
        self.now = now; pause = calm ? 0.1 : pass.map(Motion.pause) ?? 0.24; let spot = spot
        let letters: [Flying] = turned == nil && !isOver ? [] : gloss.glyphs.indices.map { i in let at = glyph(i); return Flying(outline: gloss.glyphs[i].outline, x: at.x, y: at.y, r: at.r, c: gloss.glyphs[i].x / gloss.em, em: gloss.em, tall: gloss.tall) }
        flights.append(Flight(rows: rows, home: home, poses: home.indices.map(pose), off: home.indices.map { (fx[$0] - px, fy[$0] - py) }, spot: spot, letters: letters, pass: pass, lose: lose, side: side, start: now, seed: seed, slab: slab ? (cx + px, cy + py, tilt) : nil))
    }
    private func spray(_ n: Int, _ x: Double, _ y: Double, _ speed: Double, _ now: Double, wide: Double = 0) {
        for _ in 0..<n { let way = Double.random(in: 0..<2 * .pi), v = speed * Double.random(in: 0.3...1); bits.append(Bit(x: x + .random(in: -1...1) * wide, y: y + .random(in: -1...1) * wide * 0.6, vx: cos(way) * v, vy: sin(way) * v - speed * 0.35, fall: 900, size: .random(in: 7...20), shape: .random(in: 0..<5), r: .random(in: 0...6), spin: .random(in: -9...9), start: now, life: .random(in: 0.5...1.05))) }
    }
    private func rays(_ n: Int, _ now: Double) { for k in 0..<n { let way = (Double(k) + .random(in: 0...0.7)) / Double(n) * 2 * .pi, v = Double.random(in: 500...1100), far = Double.random(in: 60...150); bits.append(Bit(x: cx + cos(way) * far, y: cy + sin(way) * far, vx: cos(way) * v, vy: sin(way) * v, fall: 0, size: .random(in: 50...130), shape: 5, r: way, spin: 0, start: now, life: .random(in: 0.25...0.45))) } }

    // MARK: where things are

    private var tilt: Double { max(-14, min(14, px / 22)) * .pi / 180 }
    private var size: (dy: Double, s: Double) {
        guard !calm else { return (0, 1) }
        let u = Motion.back((now - risen) / 0.36), t = now - thumped
        return (28 * (1 - u), (0.95 + 0.05 * u) * (1 - (t > 0 ? 0.045 * exp(-9 * t) * sin(20 * t) : 0)))
    }
    /// The word has the card to itself until its meaning comes and pushes it together.
    private var spot: Spot {
        let (dy, s) = size, tall = gloss.height + Self.air, u = turned.map { calm ? 1 : Motion.elastic((now - $0) / 0.8) } ?? 0, room = full - tall * (rows.isEmpty || gloss.glyphs.isEmpty ? 0 : u)
        return Spot(y: (room - full) / 2, w: w - 2 * Self.edge, h: min(room, most), ox: cx + px, oy: cy + py + dy, r: tilt, s: s)
    }
    private func letter(_ i: Int) -> Motion.Letter { Motion.Letter(i: i, n: count, c: home[i] / em, h: most / Double(max(1, rows.count)) / 2 / em, seed: seed) }
    /// What letter i of the word does now.
    private func pose(_ i: Int) -> Pose {
        if calm { return Pose(a: Motion.unit((now - born) / 0.15)) }
        let l = letter(i), t = now - born; var p = Motion.enter(enter, l, t) + Motion.idle(idle, l, t)
        if let turned { p = p + Motion.turn(turn, l, now - turned) }
        if press > 0.01 { let d = (home[i] - finger) / (w * 0.13); p.m *= 1 + 1.7 * press * exp(-d * d); p.fat *= 1 + 0.12 * press }
        return p
    }
    /// A pen letter's pose, as far as a printed character can follow it.
    private static func flat(_ p: Pose) -> Pose { var q = p; q.sx *= min(1.6, max(0, p.m)); q.sy *= max(0, 1 - p.top - p.foot); q.y += (p.top - p.foot) / 2; q.a *= min(1, p.trim) * min(1, 0.2 + p.fat); return q }
    /// Character i of the meaning, or of the last words of a run.
    private func glyph(_ i: Int) -> (x: Double, y: Double, r: Double, s: Double, pose: Pose) {
        let g = gloss.glyphs[i], l = Motion.Letter(i: i, n: gloss.glyphs.count, c: g.x / gloss.em, seed: seed), n = count + i; var p = Pose()
        if calm { p.a = Motion.unit((now - (isOver ? born : turned ?? now)) / 0.15) }
        else if isOver { p = Self.flat(Motion.enter(enter, l, now - born) + Motion.idle(.hop, l, now - born)) }
        else if let turned { p = Motion.gloss(glossy, l, now - turned); p.y += 0.035 * Motion.calmed(now - turned) * sin(2.2 * now - Double(i) * 0.6) }
        let (dy, s) = size, r = isOver ? 0 : tilt, mid = isOver ? 0 : (full - gloss.height) / 2
        let x = (g.x + p.x * gloss.em) * s + fx[n] - px, y = (mid + g.y + p.y * gloss.em * gloss.tall) * s + fy[n] - py
        return (cx + px + x * cos(r) - y * sin(r), cy + py + dy + x * sin(r) + y * cos(r), r + p.r, s, p)
    }
    private func step(_ next: Double) {
        let dt = max(0, min(1 / 30.0, next - now)); now = next; let parts = 4, d = dt / Double(parts)
        for _ in 0..<parts {
            if !held { pvx += (-360 * px - 22 * pvx) * d; pvy += (-360 * py - 22 * pvy) * d; px += pvx * d; py += pvy * d }
            partV += (210 * (part - partNow) - 15 * partV) * d; partNow += partV * d; press += ((pressing ? 1 : 0) - press) * min(1, 16 * d)
            // The letters hang on springs of their own, the outer ones on softer ones, so the word trails behind the finger.
            let n = count, mid = max(1, Double(n - 1) / 2)
            for i in fx.indices {
                let k = i < n ? 620 - 400 * abs(Double(i) - mid) / mid : 380, c = 0.42 * 2 * k.squareRoot()
                fvx[i] += (k * (px - fx[i]) - c * fvx[i]) * d; fvy[i] += (k * (py - fy[i]) - c * fvy[i]) * d; fx[i] += fvx[i] * d; fy[i] += fvy[i] * d
            }
        }
        if calm { partNow = part; for i in fx.indices { fx[i] = px; fy[i] = py } }
        flights.removeAll { now - $0.start > Motion.flight }; bits.removeAll { now - $0.start > $0.life }; ripples.removeAll { now - $0.start > 0.7 }
        // The end of a run: three seconds of confetti.
        if isOver, !calm, now - rain < 3 { while Double(drops) < (now - rain) * 40 { drops += 1; bits.append(Bit(x: cx + Double.random(in: -0.6...0.6) * max(w, 300), y: cy - h * 0.65, vx: .random(in: -40...40), vy: .random(in: 60...240), fall: 220, size: .random(in: 9...24), shape: .random(in: 0..<5), r: .random(in: 0...6), spin: .random(in: -6...6), start: now, life: 2.6)) } }
    }

    // MARK: the picture

    private func show<B: Brush>(_ brush: inout B, _ rows: [Row], _ spot: Spot, _ poses: [Pose], _ off: [(Double, Double)], zoom: Double = 1, a: Double = 1) where B.Outline == Outline {
        guard !rows.isEmpty else { return }; let gap = rows.count > 1 ? 9.0 : 0, n = Double(rows.count), high = (spot.h - gap * (n - 1)) / n; guard high > 4 else { return }
        // One pen for all lines, nearly: a short line beside a long one may be a little bolder.
        let pen = rows.map { $0.pen(spot.w, high) }.min()! * 1.5; var k = 0
        for (j, row) in rows.enumerated() {
            let middle = spot.y - spot.h / 2 + (high + gap) * Double(j) + high / 2
            for b in row.lay(spot.w, high, Array(poses[k..<k + row.signs.count]), pen: pen) {
                let p = poses[k + b.i], o = off[k + b.i], z = spot.s * zoom, x = (b.x + p.x * em) * z + o.0, y = (middle + b.y + p.y * em) * z + o.1
                brush.trace(b.trace, pen: b.pen, trim: p.trim, x: spot.ox + x * cos(spot.r) - y * sin(spot.r), y: spot.oy + x * sin(spot.r) + y * cos(spot.r), r: spot.r + p.r, sx: p.sx * z, sy: p.sy * z, a: p.a * a, light: false)
            }
            k += row.signs.count
        }
    }
    /// The three ways in that need more than one copy of the word.
    private func perform<B: Brush>(_ brush: inout B, _ spot: Spot, _ poses: [Pose], _ off: [(Double, Double)], _ t: Double) where B.Outline == Outline {
        switch enter {
        case .rows:
            // The word many times over in rows that swell and shrink, until the middle one takes it all.
            let v = Motion.unit((t - 0.4) / 0.42), e = v * v * (3 - 2 * v), many = 7; var parts: [Double] = []
            for k in 0..<many { parts.append(k == many / 2 ? 1 + 0.8 * sin(Double(k) * 1.1 - t * 7) * (1 - e) + 90 * e * e : (1 + 0.8 * sin(Double(k) * 1.1 - t * 7)) * (1 - e) + 0.0001) }
            let all = parts.reduce(0, +); var y = spot.y - spot.h / 2
            for k in 0..<many { let high = spot.h * parts[k] / all; if high > 12 { var at = spot; at.y = y + high / 2; at.h = high - 7 * (1 - e); show(&brush, rows, at, poses, off.map { ($0.0 + (k % 2 == 0 ? 1 : -1) * w * 1.1 * (1 - Motion.out((t - Double(k) * 0.02) / 0.4)), $0.1) }) }; y += high }
        case .tunnel:
            for c in stride(from: 5, through: 0, by: -1) { let s = 1 + 5 * (1 - Motion.out((t - Double(c) * 0.055) / 0.46)); if c == 0 || s > 1.01 { show(&brush, rows, spot, poses, off, zoom: s, a: c == 0 ? Motion.unit((t - 0.08) * 4) : 0.16) } }
        default:
            // Every letter on a reel of its own, light and dark by turns.
            let gap = rows.count > 1 ? 9.0 : 0, n = Double(rows.count), high = (spot.h - gap * (n - 1)) / n, pen = rows.map { $0.pen(spot.w, high) }.min()! * 1.5; var k = 0
            for (j, row) in rows.enumerated() {
                let y = spot.oy + spot.y - spot.h / 2 + (high + gap) * Double(j) + high / 2, set = row.lay(spot.w, high, Array(poses[k..<k + row.signs.count]), pen: pen)
                for (q, b) in set.enumerated() {
                    let left = q == 0 ? -spot.w / 2 : (set[q - 1].x + (set[q - 1].w + set[q - 1].pen) / 2 + b.x - (b.w + b.pen) / 2) / 2, right = q == set.count - 1 ? spot.w / 2 : (set[q + 1].x - (set[q + 1].w + set[q + 1].pen) / 2 + b.x + (b.w + b.pen) / 2) / 2
                    let way: Double = b.i % 2 == 0 ? 1 : -1, o = (1 - Motion.out((t - Double(b.i) * min(0.05, 0.3 / Double(row.signs.count))) / 0.75)) * 4, base = Int(o), part = o - Double(base)
                    brush.window((spot.ox + (left + right) / 2, y, right - left + 0.5, high + 8))
                    for c in 0...1 { let at = y + way * (Double(c) - part) * (high + 8) * -1, dark = (base + c) % 2 == 1; if dark { brush.block(x: spot.ox + (left + right) / 2, y: at, w: right - left + 1, h: high + 8.5) }; brush.trace(b.trace, pen: b.pen, trim: 1, x: spot.ox + b.x, y: at + b.y, r: 0, sx: 1, sy: 1, a: Motion.unit(t * 12), light: dark) }
                    brush.window(nil)
                }
                k += row.signs.count
            }
        }
    }

    func paint<B: Brush>(_ brush: inout B, at next: Double) where B.Outline == Outline {
        step(next); let swell = calm || now < arrived ? 0 : 5 * exp(-7 * (now - arrived)) * abs(cos(9 * (now - arrived)))
        brush.bar(track: true, x: barX, y: barY, w: barW, h: 8); if partNow > 0.001 { brush.bar(track: false, x: barX, y: barY, w: max(8, barW * min(1, partNow)), h: 8 + swell) }
        if !isOver {
            let (dy, s) = size
            if hasMore { brush.slab(1, x: cx, y: cy + 24, w: w * 0.94, h: h * 0.96, r: 0, a: 1) }
            brush.slab(0, x: cx + px, y: cy + py + dy, w: w * s, h: h * s, r: tilt, a: 1)
        }
        for ripple in ripples where now > ripple.start { let u = (now - ripple.start) / 0.7; brush.ring(x: ripple.x, y: ripple.y, radius: ripple.far * Motion.out(u), width: 12 * (1 - u), a: 0.4 * (1 - u)) }
        if !rows.isEmpty {
            let poses = home.indices.map(pose), off = home.indices.map { (fx[$0] - px, fy[$0] - py) }, t = now - born
            if !calm, turned == nil, t > 0, t < 1.15, [.rows, .tunnel, .slats].contains(enter) { perform(&brush, spot, poses, off, t) } else { show(&brush, rows, spot, poses, off) }
        }
        if turned != nil || isOver { for (i, g) in gloss.glyphs.enumerated() { let at = glyph(i); if at.pose.a > 0.01 { brush.letter(g.outline, em: gloss.em, x: at.x, y: at.y, r: at.r, sx: at.pose.sx * at.s, sy: at.pose.sy * at.s * gloss.tall, a: at.pose.a) } } }
        for flight in flights {
            let t = now - flight.start
            if let slab = flight.slab { let u = calm ? 0 : t / 0.42, x = slab.x + flight.side * (60 * u + 1.25 * w * u * u); if u < 1.6 { brush.slab(0, x: x, y: slab.y + 30 * u * u, w: w, h: h, r: slab.r + flight.side * 0.3 * u, a: calm ? 1 - Motion.unit(t / 0.15) : 1 - Motion.unit((u - 0.6) / 0.7)) } }
            let n = flight.home.count, all = n + flight.letters.count
            func away(_ l: Motion.Letter, _ gx: Double, _ gy: Double) -> Pose { calm ? Pose(a: 1 - Motion.unit(t / 0.15)) : flight.pass.map { Motion.pass($0, l, t, gx, gy) } ?? flight.lose.map { Motion.lose($0, l, t, flight.side) } ?? Pose() }
            let goalX = barX + barW * part, tall = flight.spot.h / Double(max(1, flight.rows.count)) / 2 / em
            let poses = flight.home.indices.map { i in flight.poses[i] + away(Motion.Letter(i: i, n: n, c: flight.home[i] / em, h: tall, seed: flight.seed), (goalX - flight.spot.ox - flight.home[i]) / em, (barY - flight.spot.oy - flight.spot.y) / em) }
            show(&brush, flight.rows, flight.spot, poses, flight.off)
            for (i, letter) in flight.letters.enumerated() {
                let p = Self.flat(away(Motion.Letter(i: n + i, n: all, c: letter.c, seed: flight.seed), (goalX - letter.x) / letter.em, (barY - letter.y) / letter.em))
                if p.a > 0.01 { brush.letter(letter.outline, em: letter.em, x: letter.x + p.x * letter.em, y: letter.y + p.y * letter.em, r: letter.r + p.r, sx: p.sx, sy: p.sy * letter.tall, a: p.a) }
            }
        }
        for bit in bits where now >= bit.start { let t = now - bit.start, u = t / bit.life; brush.bit(bit.shape, x: bit.x + bit.vx * t, y: bit.y + bit.vy * t + bit.fall * t * t / 2, size: bit.size * (1 - 0.5 * u), r: bit.r + bit.spin * t, a: 1 - u * u) }
        if streak > 1, !isOver {
            // How many in a row, on a star that turns.
            let t = now - scored, s = calm ? 1 : Motion.elastic(t / 0.55), x = cx + px + w / 2 - 26, y = cy + py - h / 2 + 8, radius = 37.0 * s, row = Row(String(streak))
            brush.star(x: x, y: y, radius: radius, r: calm ? 0 : now * 0.7 + 1.6 * (1 - Motion.out(t / 0.5)))
            for b in row.lay(row.text.count > 1 ? 31 : 17, 30, Array(repeating: Pose(), count: row.signs.count)) { let r = -0.14; brush.trace(b.trace, pen: b.pen, trim: 1, x: x + b.x * s * cos(r), y: y + b.x * s * sin(r) + b.y, r: r, sx: s, sy: s, a: 1, light: true) }
        }
    }
}

/// Cuts a text where a line may end. Punctuation stays with the character it belongs to, Latin words stay whole, a space ends a piece.
enum Lines {
    /// The lines of a word on its card: every word of a phrase gets one of its own, unless they are more than five.
    static func words(_ text: String) -> [String] {
        var out = text.split(separator: " ").map(String.init).filter { $0 != "/" }
        while out.count > 5 {
            var k = 0; for i in 0..<out.count - 1 { let here = out[i].count + out[i + 1].count, best = out[k].count + out[k + 1].count; if here < best { k = i } }
            let next = out.remove(at: k + 1); out[k] = "\(out[k]) \(next)"
        }
        return out
    }
    static func pieces(_ text: String) -> [String] {
        var out: [String] = [], open = false // the last piece may still grow
        for c in text {
            let code = c.unicodeScalars.first!.value, latin = code < 0x2000
            if c == " " { if !out.isEmpty, out.last!.last != " " { out[out.count - 1].append(c) }; open = false }
            else if !out.isEmpty, "，。、；：？！）》】”’…".contains(c) { out[out.count - 1].append(c); open = false }
            else if latin, open { out[out.count - 1].append(c) }
            else if let last = out.last?.last, "（《【“‘".contains(last) { out[out.count - 1].append(c); open = latin }
            else { out.append(String(c)); open = latin }
        }
        return out
    }
    /// Fills lines up to a width of 1 unit times `max`; nil when a piece is wider than that by itself.
    static func fill(_ pieces: [String], _ max: Double, _ width: (String) -> Double) -> [String]? {
        var out: [String] = []
        for piece in pieces {
            guard width(piece.trimmingCharacters(in: .whitespaces)) <= max else { return nil }
            if let last = out.last, width((last + piece).trimmingCharacters(in: .whitespaces)) <= max { out[out.count - 1] = last + piece } else { out.append(piece) }
        }
        return out.map { $0.trimmingCharacters(in: .whitespaces) }
    }
    /// The largest size at which the text fits, and its lines there. `width`: of a text at size 1.
    static func fit(_ text: String, wide: Double, high: Double, sizes: (from: Double, to: Double), leading: Double, _ width: (String) -> Double) -> (size: Double, lines: [String]) {
        // Whole meanings are kept on a line when that does not make the text much smaller.
        let loose = fit(pieces(text), wide, high, sizes, leading, width), whole = fit(groups(text), wide, high, sizes, leading, width)
        return whole.size >= loose.size * 0.7 && !whole.lines.isEmpty ? whole : loose
    }
    /// The same text cut only after punctuation and spaces.
    static func groups(_ text: String) -> [String] {
        var out: [String] = [], open = false
        for piece in pieces(text) { if open { out[out.count - 1] += piece } else { out.append(piece) }; open = !"，。、；：！？ ".contains(piece.last!) }
        return out
    }
    private static func fit(_ pieces: [String], _ wide: Double, _ high: Double, _ sizes: (from: Double, to: Double), _ leading: Double, _ width: (String) -> Double) -> (size: Double, lines: [String]) {
        var size = sizes.from
        while size > sizes.to { if let lines = fill(pieces, wide / size, width), Double(lines.count) * leading * size <= high { return (size, lines) }; size -= 2 }
        return (sizes.to, fill(pieces, wide / sizes.to, width) ?? [])
    }
}
