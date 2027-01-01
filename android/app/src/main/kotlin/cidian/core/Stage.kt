package cidian.core

import kotlin.math.*
import kotlin.random.Random

/** One character of a laid-out meaning: the middle of it against the middle of the text, and its outline. */
class Glyph<O>(@JvmField val x: Double, @JvmField val y: Double, @JvmField val outline: O)
/** [tall]: how much the characters are pulled upwards to fill their room. */
class Lettering<O>(@JvmField val glyphs: List<Glyph<O>> = emptyList(), @JvmField val em: Double = 1.0, @JvmField val height: Double = 0.0, @JvmField val tall: Double = 1.0)

/** Whatever can put the picture on the screen. All places are the middle of the thing. light: in the colour of the paper. */
interface Brush<O> {
    /** The card: 0 the one in front, 1 the one lying under it. */
    fun slab(depth: Int, x: Double, y: Double, w: Double, h: Double, r: Double, a: Double)
    /** A letter of the word, drawn with the pen. */
    fun trace(trace: Script.Trace, pen: Double, trim: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double, light: Boolean)
    fun letter(outline: O, em: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double)
    fun bit(shape: Int, x: Double, y: Double, size: Double, r: Double, a: Double)
    fun ring(x: Double, y: Double, radius: Double, width: Double, a: Double)
    fun star(x: Double, y: Double, radius: Double, r: Double)
    fun block(x: Double, y: Double, w: Double, h: Double)
    /** Whatever [draw] draws shows in this window only. */
    fun window(x: Double, y: Double, w: Double, h: Double, draw: () -> Unit)
    /** A capsule from its left end: the track of the progress bar, or what is done of it. */
    fun bar(track: Boolean, x: Double, y: Double, w: Double, h: Double)
}

/**
 * The card table as a small game: what lies on it, what is flying off it, and where everything is at any moment.
 * The word fills its card whatever its length. The same one as in the iPhone app (App/Core/Stage.swift).
 */
class Stage<O> {
    /** Where a word stands: the middle of its box against the middle of the card, and how the card itself lies. */
    private class Spot(@JvmField val y: Double, @JvmField val w: Double, @JvmField val h: Double, @JvmField val ox: Double, @JvmField val oy: Double, @JvmField val r: Double, @JvmField val s: Double)
    private class Flying<O>(@JvmField val outline: O, @JvmField val x: Double, @JvmField val y: Double, @JvmField val r: Double, @JvmField val c: Double, @JvmField val em: Double, @JvmField val tall: Double)
    private class Flight<O>(val rows: List<Row>, val home: DoubleArray, val poses: List<Pose>, val offX: DoubleArray, val offY: DoubleArray, val spot: Spot, val letters: List<Flying<O>>, val pass: Motion.Pass?, val lose: Motion.Lose?, val side: Double, val start: Double, val seed: Int, val slab: DoubleArray?)
    private class Bit(val x: Double, val y: Double, val vx: Double, val vy: Double, val fall: Double, val size: Double, val shape: Int, val r: Double, val spin: Double, val start: Double, val life: Double)
    private class Ripple(val x: Double, val y: Double, val start: Double, val far: Double)
    private class At(@JvmField val x: Double, @JvmField val y: Double, @JvmField val r: Double, @JvmField val s: Double, @JvmField val pose: Pose)

    // Where things are on the screen.
    var cx = 0.0; var cy = 0.0; var w = 0.0; var h = 0.0; var barX = 0.0; var barY = 0.0; var barW = 0.0
    /** For those who asked their phone to keep still: things only fade. */
    var calm = false
    var hasMore = true; var isOver = false; private set
    /** How much of the run is done; the bar swings there by itself. */
    var part = 0.0

    private var rows: List<Row> = emptyList(); private var home = DoubleArray(0); private var gloss = Lettering<O>()
    private var born = -99.0; private var turned: Double? = null; private var risen = -99.0; private var thumped = -99.0; private var scored = -99.0; private var arrived = -99.0; private var seed = 1
    /** The time of the last picture; what happens is counted from it. */
    var now = 0.0; private set
    private var enter = Motion.Enter.rain; private var idle = Motion.Idle.flux; private var turn = Motion.Turn.hop; private var glossy = Motion.Gloss.pop
    private val enters = Bag(Motion.Enter.entries); private val idles = Bag(Motion.Idle.entries); private val turns = Bag(Motion.Turn.entries); private val glosses = Bag(Motion.Gloss.entries); private val passes = Bag(Motion.Pass.entries); private val loses = Bag(Motion.Lose.entries)
    private val flights = ArrayList<Flight<O>>(); private val bits = ArrayList<Bit>(); private val ripples = ArrayList<Ripple>(); private var rain = -99.0; private var drops = 0
    private var px = 0.0; private var py = 0.0; private var pvx = 0.0; private var pvy = 0.0; private var held = false; private var press = 0.0; private var pressing = false; private var finger = 0.0; private var partNow = 0.0; private var partV = 0.0
    private var fx = DoubleArray(0); private var fy = DoubleArray(0); private var fvx = DoubleArray(0); private var fvy = DoubleArray(0)
    var streak = 0; private set
    /** The next word waits this long for the last one to get out of its way. */
    private var pause = 0.0
    private val em get() = w * 0.17
    private val full get() = h - 2 * EDGE
    /** Pulled any taller than this, a long word could no longer be read. */
    private var most = 0.0

    /** A word comes in, every part of it on a line of its own. [isTurned]: its meaning was already showing when the screen was last left. */
    fun deal(words: List<String>, gloss: Lettering<O>, isTurned: Boolean) {
        rows = words.map(::Row); this.gloss = gloss; born = now + pause; pause = 0.0; turned = if (isTurned) now - 99 else null; seed += 1; isOver = false
        enter = enters.draw(); idle = idles.draw(); settle()
    }
    /** For trying one kind after another. */
    fun choose(enter: Motion.Enter? = null, idle: Motion.Idle? = null, turn: Motion.Turn? = null, gloss: Motion.Gloss? = null, pass: Motion.Pass? = null, lose: Motion.Lose? = null) {
        enter?.let { this.enter = it }; idle?.let { this.idle = it }; turn?.let { this.turn = it }; gloss?.let { glossy = it }
        val f = flights.lastOrNull() ?: return; if (pass != null || lose != null) { if (pass != null) pause = Motion.pause(pass); flights[flights.lastIndex] = Flight(f.rows, f.home, f.poses, f.offX, f.offY, f.spot, f.letters, pass, lose, f.side, f.start, f.seed, f.slab) }
    }
    /** A new layout after the screen changed its size; nothing starts again. */
    fun refit(gloss: Lettering<O>) { this.gloss = gloss; settle() }
    fun reveal(x: Double, y: Double) {
        turned = now; turn = turns.draw(); glossy = glosses.draw(); if (calm) return
        ripples += Ripple(x, y, now, 170.0); spray(10, x, y, 260.0, now)
    }
    /** The word is known: it leaves in one of many ways. Every tenth in a row goes up with a bang. */
    fun pass() {
        streak += 1; val round = streak % 10 == 0; val kind = if (round) Motion.Pass.blast else passes.draw(); launch(kind, null, 0.0, false); thumped = now; arrived = now + 0.45; scored = now
        if (calm) return
        if (kind == Motion.Pass.blast || kind == Motion.Pass.balloon) { spray(if (round) 90 else 34, cx, cy - h * 0.15, if (round) 760.0 else 520.0, now + if (kind == Motion.Pass.balloon) 0.12 else 0.0, w * 0.4); rays(if (round) 26 else 14, now) } else spray(8 + min(streak, 10), cx, cy - h * 0.15, 300.0, now, w * 0.4)
        if (round) for (k in 0 until 3) ripples += Ripple(cx, cy, now + 0.09 * k, 520.0 - 90 * k)
    }
    fun lose(side: Double) { launch(null, loses.draw(), side, true); px = 0.0; py = 0.0; pvx = 0.0; pvy = 0.0; held = false; press = 0.0; pressing = false; risen = now; streak = 0 }
    /** A card comes back, or the run begins anew. */
    fun clear() { launch(Motion.Pass.crush, null, 0.0, false); streak = 0; risen = now }
    fun finish(word: Lettering<O>) {
        rows = emptyList(); gloss = word; born = now + 0.3; turned = null; seed += 1; isOver = true; enter = Motion.Enter.rain; rain = now; drops = 0; settle()
        if (!calm) { spray(80, cx, cy, 700.0, now, w * 0.3); rays(24, now) }
    }
    fun drag(x: Double, y: Double) { px = x; py = y; held = true }
    fun release() { held = false }
    /** A finger rests on the card: the letters under it grow. */
    fun touch(down: Boolean, x: Double = 0.0) { pressing = down; if (down) finger = x - cx }
    /** Nothing will move until something happens. */
    val isResting get() = calm && flights.isEmpty() && now - born > 1 && now - (turned ?: -99.0) > 1 && abs(partNow - part) < 0.001 && !held && abs(px) < 0.5

    private fun settle() {
        most = min(full, 17 * (rows.minOfOrNull { it.pitch(w - 2 * EDGE) } ?: 0.0) * rows.size)
        home = rows.flatMap { row -> val set = row.lay(w - 2 * EDGE, most, List(row.signs.size) { Pose() }); row.signs.indices.map { i -> set.firstOrNull { it.i == i }?.x ?: 0.0 } }.toDoubleArray()
        val n = home.size + gloss.glyphs.size; fx = DoubleArray(n) { px }; fy = DoubleArray(n) { py }; fvx = DoubleArray(n); fvy = DoubleArray(n)
    }
    private fun launch(pass: Motion.Pass?, lose: Motion.Lose?, side: Double, slab: Boolean) {
        pause = if (calm) 0.1 else if (pass != null) Motion.pause(pass) else 0.24; val n = home.size
        val letters = if (turned == null && !isOver) emptyList() else gloss.glyphs.mapIndexed { i, g -> val at = glyph(i); Flying(g.outline, at.x, at.y, at.r, g.x / gloss.em, gloss.em, gloss.tall) }
        flights += Flight(rows, home, List(n, ::pose), DoubleArray(n) { fx[it] - px }, DoubleArray(n) { fy[it] - py }, spot(), letters, pass, lose, side, now, seed, if (slab) doubleArrayOf(cx + px, cy + py, tilt) else null)
    }
    private fun chance(from: Double, to: Double) = Random.nextDouble(from, to)
    private fun spray(n: Int, x: Double, y: Double, speed: Double, now: Double, wide: Double = 0.0) = repeat(n) { val way = chance(0.0, 2 * PI); val v = speed * chance(0.3, 1.0); bits += Bit(x + chance(-1.0, 1.0) * wide, y + chance(-1.0, 1.0) * wide * 0.6, cos(way) * v, sin(way) * v - speed * 0.35, 900.0, chance(7.0, 20.0), Random.nextInt(5), chance(0.0, 6.0), chance(-9.0, 9.0), now, chance(0.5, 1.05)) }
    private fun rays(n: Int, now: Double) { for (k in 0 until n) { val way = (k + chance(0.0, 0.7)) / n * 2 * PI; val v = chance(500.0, 1100.0); val far = chance(60.0, 150.0); bits += Bit(cx + cos(way) * far, cy + sin(way) * far, cos(way) * v, sin(way) * v, 0.0, chance(50.0, 130.0), 5, way, 0.0, now, chance(0.25, 0.45)) } }

    private val tilt get() = max(-14.0, min(14.0, px / 22)) * PI / 180
    private val dy get() = if (calm) 0.0 else 28 * (1 - Motion.back((now - risen) / 0.36))
    private val size: Double get() { if (calm) return 1.0; val t = now - thumped; return (0.95 + 0.05 * Motion.back((now - risen) / 0.36)) * (1 - if (t > 0) 0.045 * exp(-9 * t) * sin(20 * t) else 0.0) }
    /** The word has the card to itself until its meaning comes and pushes it together. */
    private fun spot(): Spot {
        val u = turned?.let { if (calm) 1.0 else Motion.elastic((now - it) / 0.8) } ?: 0.0; val room = full - (gloss.height + AIR) * (if (rows.isEmpty() || gloss.glyphs.isEmpty()) 0.0 else u)
        return Spot((room - full) / 2, w - 2 * EDGE, min(room, most), cx + px, cy + py + dy, tilt, size)
    }
    /** What letter i of the word does now. */
    private fun pose(i: Int): Pose {
        if (calm) return Pose(a = Motion.unit((now - born) / 0.15))
        val l = Motion.Letter(i, home.size, home[i] / em, most / max(1, rows.size) / 2 / em, seed); val t = now - born; var p = Motion.enter(enter, l, t) + Motion.idle(idle, l, t)
        turned?.let { p = p + Motion.turn(turn, l, now - it) }
        if (press > 0.01) { val d = (home[i] - finger) / (w * 0.13); p.m *= 1 + 1.7 * press * exp(-d * d); p.fat *= 1 + 0.12 * press }
        return p
    }
    /** A pen letter's pose, as far as a printed character can follow it. */
    private fun flat(p: Pose) = Pose(p.x, p.y + (p.top - p.foot) / 2, p.sx * min(1.6, max(0.0, p.m)), p.sy * max(0.0, 1 - p.top - p.foot), p.r, p.a * min(1.0, p.trim) * min(1.0, 0.2 + p.fat))
    /** Character i of the meaning, or of the last words of a run. */
    private fun glyph(i: Int): At {
        val g = gloss.glyphs[i]; val l = Motion.Letter(i, gloss.glyphs.size, g.x / gloss.em, seed = seed); val n = home.size + i; var p = Pose(); val turned = turned
        if (calm) p.a = Motion.unit((now - if (isOver) born else turned ?: now) / 0.15)
        else if (isOver) p = flat(Motion.enter(enter, l, now - born) + Motion.idle(Motion.Idle.hop, l, now - born))
        else if (turned != null) { p = Motion.gloss(glossy, l, now - turned); p.y += 0.035 * Motion.calmed(now - turned) * sin(2.2 * now - i * 0.6) }
        val s = size; val r = if (isOver) 0.0 else tilt; val mid = if (isOver) 0.0 else (full - gloss.height) / 2
        val x = (g.x + p.x * gloss.em) * s + fx[n] - px; val y = (mid + g.y + p.y * gloss.em * gloss.tall) * s + fy[n] - py
        return At(cx + px + x * cos(r) - y * sin(r), cy + py + dy + x * sin(r) + y * cos(r), r + p.r, s, p)
    }
    private fun step(next: Double) {
        // The first picture: what was laid out before it begins now.
        if (now == 0.0) { now = next; born = next; turned = turned?.let { next - 99 } }
        val dt = max(0.0, min(1 / 30.0, next - now)); now = next; val parts = 4; val d = dt / parts
        repeat(parts) {
            if (!held) { pvx += (-360 * px - 22 * pvx) * d; pvy += (-360 * py - 22 * pvy) * d; px += pvx * d; py += pvy * d }
            partV += (210 * (part - partNow) - 15 * partV) * d; partNow += partV * d; press += ((if (pressing) 1 else 0) - press) * min(1.0, 16 * d)
            // The letters hang on springs of their own, the outer ones on softer ones, so the word trails behind the finger.
            val n = home.size; val mid = max(1.0, (n - 1) / 2.0)
            for (i in fx.indices) {
                val k = if (i < n) 620 - 400 * abs(i - mid) / mid else 380.0; val c = 0.42 * 2 * sqrt(k)
                fvx[i] += (k * (px - fx[i]) - c * fvx[i]) * d; fvy[i] += (k * (py - fy[i]) - c * fvy[i]) * d; fx[i] += fvx[i] * d; fy[i] += fvy[i] * d
            }
        }
        if (calm) { partNow = part; fx.fill(px); fy.fill(py) }
        flights.removeAll { now - it.start > Motion.FLIGHT }; bits.removeAll { now - it.start > it.life }; ripples.removeAll { now - it.start > 0.7 }
        // The end of a run: three seconds of confetti.
        if (isOver && !calm && now - rain < 3) while (drops < (now - rain) * 40) { drops += 1; bits += Bit(cx + chance(-0.6, 0.6) * max(w, 300.0), cy - h * 0.65, chance(-40.0, 40.0), chance(60.0, 240.0), 220.0, chance(9.0, 24.0), Random.nextInt(5), chance(0.0, 6.0), chance(-6.0, 6.0), now, 2.6) }
    }

    /** One pen for all lines, nearly: a short line beside a long one may be a little bolder. */
    private fun pen(rows: List<Row>, w: Double, high: Double) = rows.minOf { it.pen(w, high) } * 1.5
    private fun show(brush: Brush<O>, rows: List<Row>, spot: Spot, poses: List<Pose>, offX: DoubleArray, offY: DoubleArray, zoom: Double = 1.0, a: Double = 1.0, y0: Double = spot.y, h0: Double = spot.h, slide: Double = 0.0) {
        if (rows.isEmpty()) return; val gap = if (rows.size > 1) 9.0 else 0.0; val high = (h0 - gap * (rows.size - 1)) / rows.size; if (high <= 4) return
        val pen = pen(rows, spot.w, high); var k = 0; val cos = cos(spot.r); val sin = sin(spot.r)
        rows.forEachIndexed { j, row ->
            val middle = y0 - h0 / 2 + (high + gap) * j + high / 2
            for (b in row.lay(spot.w, high, poses.subList(k, k + row.signs.size), pen)) {
                val p = poses[k + b.i]; val z = spot.s * zoom; val x = (b.x + p.x * em) * z + offX[k + b.i] + slide; val y = (middle + b.y + p.y * em) * z + offY[k + b.i]
                brush.trace(b.trace, b.pen, p.trim, spot.ox + x * cos - y * sin, spot.oy + x * sin + y * cos, spot.r + p.r, p.sx * z, p.sy * z, p.a * a, false)
            }
            k += row.signs.size
        }
    }
    /** The three ways in that need more than one copy of the word. */
    private fun perform(brush: Brush<O>, spot: Spot, poses: List<Pose>, offX: DoubleArray, offY: DoubleArray, t: Double) {
        when (enter) {
            // The word many times over in rows that swell and shrink, until the middle one takes it all.
            Motion.Enter.rows -> {
                val v = Motion.unit((t - 0.4) / 0.42); val e = v * v * (3 - 2 * v); val many = 7
                val parts = DoubleArray(many) { k -> if (k == many / 2) 1 + 0.8 * sin(k * 1.1 - t * 7) * (1 - e) + 90 * e * e else (1 + 0.8 * sin(k * 1.1 - t * 7)) * (1 - e) + 0.0001 }
                val all = parts.sum(); var y = spot.y - spot.h / 2
                for (k in 0 until many) { val high = spot.h * parts[k] / all; if (high > 12) show(brush, rows, spot, poses, offX, offY, y0 = y + high / 2, h0 = high - 7 * (1 - e), slide = (if (k % 2 == 0) 1 else -1) * w * 1.1 * (1 - Motion.out((t - k * 0.02) / 0.4))); y += high }
            }
            Motion.Enter.tunnel -> for (c in 5 downTo 0) { val s = 1 + 5 * (1 - Motion.out((t - c * 0.055) / 0.46)); if (c == 0 || s > 1.01) show(brush, rows, spot, poses, offX, offY, s, if (c == 0) Motion.unit((t - 0.08) * 4) else 0.16) }
            // Every letter on a reel of its own, light and dark by turns.
            else -> {
                val gap = if (rows.size > 1) 9.0 else 0.0; val high = (spot.h - gap * (rows.size - 1)) / rows.size; val pen = pen(rows, spot.w, high); var k = 0
                rows.forEachIndexed { j, row ->
                    val y = spot.oy + spot.y - spot.h / 2 + (high + gap) * j + high / 2; val set = row.lay(spot.w, high, poses.subList(k, k + row.signs.size), pen)
                    set.forEachIndexed { q, b ->
                        val left = if (q == 0) -spot.w / 2 else (set[q - 1].x + (set[q - 1].w + set[q - 1].pen) / 2 + b.x - (b.w + b.pen) / 2) / 2; val right = if (q == set.lastIndex) spot.w / 2 else (set[q + 1].x - (set[q + 1].w + set[q + 1].pen) / 2 + b.x + (b.w + b.pen) / 2) / 2
                        val way = if (b.i % 2 == 0) 1.0 else -1.0; val o = (1 - Motion.out((t - b.i * min(0.05, 0.3 / row.signs.size)) / 0.75)) * 4; val base = o.toInt(); val part = o - base; val x = spot.ox + (left + right) / 2
                        brush.window(x, y, right - left + 0.5, high + 8) { for (c in 0..1) { val at = y - way * (c - part) * (high + 8); val dark = (base + c) % 2 == 1; if (dark) brush.block(x, at, right - left + 1, high + 8.5); brush.trace(b.trace, b.pen, 1.0, spot.ox + b.x, at + b.y, 0.0, 1.0, 1.0, Motion.unit(t * 12), dark) } }
                    }
                    k += row.signs.size
                }
            }
        }
    }

    fun paint(brush: Brush<O>, next: Double) {
        step(next); val swell = if (calm || now < arrived) 0.0 else 5 * exp(-7 * (now - arrived)) * abs(cos(9 * (now - arrived)))
        brush.bar(true, barX, barY, barW, 8.0); if (partNow > 0.001) brush.bar(false, barX, barY, max(8.0, barW * min(1.0, partNow)), 8 + swell)
        if (!isOver) {
            val s = size; if (hasMore) brush.slab(1, cx, cy + 24, w * 0.94, h * 0.96, 0.0, 1.0)
            brush.slab(0, cx + px, cy + py + dy, w * s, h * s, tilt, 1.0)
        }
        for (ripple in ripples) if (now > ripple.start) { val u = (now - ripple.start) / 0.7; brush.ring(ripple.x, ripple.y, ripple.far * Motion.out(u), 12 * (1 - u), 0.4 * (1 - u)) }
        if (rows.isNotEmpty()) {
            val n = home.size; val poses = List(n, ::pose); val offX = DoubleArray(n) { fx[it] - px }; val offY = DoubleArray(n) { fy[it] - py }; val t = now - born
            if (!calm && turned == null && t > 0 && t < 1.15 && (enter == Motion.Enter.rows || enter == Motion.Enter.tunnel || enter == Motion.Enter.slats)) perform(brush, spot(), poses, offX, offY, t) else show(brush, rows, spot(), poses, offX, offY)
        }
        if (turned != null || isOver) gloss.glyphs.forEachIndexed { i, g -> val at = glyph(i); if (at.pose.a > 0.01) brush.letter(g.outline, gloss.em, at.x, at.y, at.r, at.pose.sx * at.s, at.pose.sy * at.s * gloss.tall, at.pose.a) }
        for (flight in flights) {
            val t = now - flight.start; val spot = flight.spot
            flight.slab?.let { val u = if (calm) 0.0 else t / 0.42; if (u < 1.6) brush.slab(0, it[0] + flight.side * (60 * u + 1.25 * w * u * u), it[1] + 30 * u * u, w, h, it[2] + flight.side * 0.3 * u, 1 - if (calm) Motion.unit(t / 0.15) else Motion.unit((u - 0.6) / 0.7)) }
            val n = flight.home.size; val goal = barX + barW * part; val tall = spot.h / max(1, flight.rows.size) / 2 / em
            fun away(l: Motion.Letter, gx: Double, gy: Double) = if (calm) Pose(a = 1 - Motion.unit(t / 0.15)) else if (flight.pass != null) Motion.pass(flight.pass, l, t, gx, gy) else Motion.lose(flight.lose!!, l, t, flight.side)
            show(brush, flight.rows, spot, List(n) { i -> flight.poses[i] + away(Motion.Letter(i, n, flight.home[i] / em, tall, flight.seed), (goal - spot.ox - flight.home[i]) / em, (barY - spot.oy - spot.y) / em) }, flight.offX, flight.offY)
            flight.letters.forEachIndexed { i, letter ->
                val p = flat(away(Motion.Letter(n + i, n + flight.letters.size, letter.c, seed = flight.seed), (goal - letter.x) / letter.em, (barY - letter.y) / letter.em))
                if (p.a > 0.01) brush.letter(letter.outline, letter.em, letter.x + p.x * letter.em, letter.y + p.y * letter.em, letter.r + p.r, p.sx, p.sy * letter.tall, p.a)
            }
        }
        for (bit in bits) if (now >= bit.start) { val t = now - bit.start; val u = t / bit.life; brush.bit(bit.shape, bit.x + bit.vx * t, bit.y + bit.vy * t + bit.fall * t * t / 2, bit.size * (1 - 0.5 * u), bit.r + bit.spin * t, 1 - u * u) }
        if (streak > 1 && !isOver) {
            // How many in a row, on a star that turns.
            val t = now - scored; val s = if (calm) 1.0 else Motion.elastic(t / 0.55); val x = cx + px + w / 2 - 26; val y = cy + py - h / 2 + 8; val row = Row(streak.toString())
            brush.star(x, y, 37 * s, if (calm) 0.0 else now * 0.7 % (2 * PI) + 1.6 * (1 - Motion.out(t / 0.5)))
            for (b in row.lay(if (row.text.length > 1) 31.0 else 17.0, 30.0, List(row.signs.size) { Pose() })) { val r = -0.14; brush.trace(b.trace, b.pen, 1.0, x + b.x * s * cos(r), y + b.x * s * sin(r) + b.y, r, s, s, 1.0, true) }
        }
    }

    companion object { /** The room inside the card, and between a word and its meaning. */ const val EDGE = 17.0; const val AIR = 20.0 }
}

/** Cuts a text where a line may end. Punctuation stays with the character it belongs to, Latin words stay whole, a space ends a piece. */
object Lines {
    /** The lines of a word on its card: every word of a phrase gets one of its own, unless they are more than five. */
    fun words(text: String): List<String> {
        val out = text.split(" ").filter { it.isNotEmpty() && it != "/" }.toMutableList()
        while (out.size > 5) { val k = (0 until out.lastIndex).minBy { out[it].length + out[it + 1].length }; out[k] += " " + out.removeAt(k + 1) }
        return out
    }
    fun pieces(text: String): List<String> {
        val out = ArrayList<String>(); var open = false // the last piece may still grow
        fun grow(c: Char) { out[out.lastIndex] = out.last() + c }
        for (c in text) {
            val latin = c.code < 0x2000
            if (c == ' ') { if (out.isNotEmpty() && out.last().last() != ' ') grow(c); open = false }
            else if (out.isNotEmpty() && c in "，。、；：？！）》】”’…") { grow(c); open = false }
            else if (latin && open) grow(c)
            else if (out.isNotEmpty() && out.last().last() in "（《【“‘") { grow(c); open = latin }
            else { out += c.toString(); open = latin }
        }
        return out
    }
    /** Fills lines; null when a piece is wider than a line by itself. */
    fun fill(pieces: List<String>, max: Double, width: (String) -> Double): List<String>? {
        val out = ArrayList<String>()
        for (piece in pieces) { if (width(piece.trim()) > max) return null; if (out.isNotEmpty() && width((out.last() + piece).trim()) <= max) out[out.lastIndex] = out.last() + piece else out += piece }
        return out.map { it.trim() }
    }
    /** The largest size at which the text fits, and its lines there. [width]: of a text at size 1. */
    fun fit(text: String, wide: Double, high: Double, from: Double, to: Double, leading: Double, width: (String) -> Double): Pair<Double, List<String>> {
        // Whole meanings are kept on a line when that does not make the text much smaller.
        val loose = fit(pieces(text), wide, high, from, to, leading, width); val whole = fit(groups(text), wide, high, from, to, leading, width)
        return if (whole.first >= loose.first * 0.7 && whole.second.isNotEmpty()) whole else loose
    }
    /** The same text cut only after punctuation and spaces. */
    fun groups(text: String): List<String> {
        val out = ArrayList<String>(); var open = false
        for (piece in pieces(text)) { if (open) out[out.lastIndex] = out.last() + piece else out += piece; open = piece.last() !in "，。、；：！？ " }
        return out
    }
    private fun fit(pieces: List<String>, wide: Double, high: Double, from: Double, to: Double, leading: Double, width: (String) -> Double): Pair<Double, List<String>> {
        var size = from
        while (size > to) { val lines = fill(pieces, wide / size, width); if (lines != null && lines.size * leading * size <= high) return size to lines; size -= 2 }
        return to to (fill(pieces, wide / to, width) ?: emptyList())
    }
}
