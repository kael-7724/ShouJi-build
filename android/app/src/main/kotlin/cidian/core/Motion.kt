package cidian.core

import kotlin.math.*

/**
 * What one letter does at a moment, against its place in the row. Lengths in letter heights of the text, turns in radians.
 * [m] its share of the row's width; [top], [foot] how far its ends are pulled in, in heights of the row; [fat] the thickness of the pen; [mid] where its waist sits; [trim] how much of it is written.
 */
class Pose(@JvmField var x: Double = 0.0, @JvmField var y: Double = 0.0, @JvmField var sx: Double = 1.0, @JvmField var sy: Double = 1.0, @JvmField var r: Double = 0.0, @JvmField var a: Double = 1.0,
    @JvmField var m: Double = 1.0, @JvmField var top: Double = 0.0, @JvmField var foot: Double = 0.0, @JvmField var fat: Double = 1.0, @JvmField var mid: Double = 0.0, @JvmField var trim: Double = 1.0) {
    /** One movement on top of another. */
    operator fun plus(q: Pose) = Pose(x + q.x, y + q.y, sx * q.sx, sy * q.sy, r + q.r, a * q.a, m * q.m, top + q.top, foot + q.foot, fat * q.fat, mid + q.mid, min(trim, q.trim))
    val all get() = listOf(x, y, sx, sy, r, a, m, top, foot, fat, mid, trim)
}

/** All the ways a word moves on its card, as plain functions of time in seconds. The same ones as in the iPhone app (App/Core/Motion.swift); a test holds the two against each other. */
object Motion {
    enum class Enter { grow, hang, focus, rain, stamp, flag, write, fatten, rows, tunnel, slats, flip, gather, collide, jelly, domino, swing }
    enum class Idle { flux, skyline, roots, waist, ink, flag, focus, teeter, hop }
    enum class Turn { hop, flip, surge, pulse, wave }
    enum class Gloss { pop, drop, stamp, rise, flip, fan }
    enum class Pass { rocket, crush, blast, collect, sweep, unwrite, thin, vortex, balloon }
    enum class Lose { crumble, wind, melt, deflate, roll }

    /** A letter: its place in the word, how far it stands from the middle, half its height, and a number that makes this card unlike the last. */
    class Letter(@JvmField val i: Int, @JvmField val n: Int, @JvmField val c: Double, @JvmField val h: Double = 0.5, @JvmField val seed: Int)

    fun unit(t: Double) = max(0.0, min(1.0, t))
    fun out(t: Double): Double { val u = 1 - unit(t); return 1 - u * u * u }
    fun back(t: Double): Double { val u = unit(t) - 1; return 1 + 2.9 * u * u * u + 1.9 * u * u }
    fun bounce(t: Double): Double {
        var u = unit(t); val k = 7.5625; val d = 2.75
        if (u < 1 / d) return k * u * u
        if (u < 2 / d) { u -= 1.5 / d; return k * u * u + 0.75 }
        if (u < 2.5 / d) { u -= 2.25 / d; return k * u * u + 0.9375 }
        u -= 2.625 / d; return k * u * u + 0.984375
    }
    fun elastic(t: Double): Double { val u = unit(t); return if (u == 0.0 || u == 1.0) u else 2.0.pow(-9 * u) * sin((u * 9 - 0.75) * 2 * PI / 3) + 1 }
    /** A swing that dies away. */
    fun ring(t: Double, turns: Double, loss: Double) = if (t < 0) 0.0 else exp(-loss * t) * cos(2 * PI * turns * t)
    private fun bump(u: Double, at: Double, width: Double): Double { val d = (u - at) / width; return exp(-d * d) }
    /** Chance that can be played again: always the same for the same numbers, between -1 and 1. */
    fun luck(i: Int, seed: Int, k: Int): Double {
        var x = i * 374_761_393 + seed * 668_265_263 + k * 1_274_126_177
        x = (x xor (x ushr 13)) * 1_274_126_177; x = x xor (x ushr 16)
        return (x.toUInt() % 20001u).toDouble() / 10000 - 1
    }

    /** A word comes in. [Enter.rows], [Enter.tunnel] and [Enter.slats] are played by the stage with several copies of the word. */
    fun enter(kind: Enter, l: Letter, t: Double): Pose {
        val p = Pose(); if (t <= 0) { p.a = 0.0; return p }; val n = l.n.toDouble(); val i = l.i.toDouble(); val gap = min(0.05, 0.36 / n); val late = t - i * gap
        fun a(s: Int) = luck(l.i, l.seed, s)
        when (kind) {
            Enter.grow -> { val u = late / 0.75; p.top = 1.0 - elastic(u); p.a = if (u > 0) 1.0 else 0.0 }
            Enter.hang -> { val u = late / 0.75; p.foot = 1.0 - elastic(u); p.a = if (u > 0) 1.0 else 0.0 }
            Enter.focus -> { val s = t / 0.62 * (n + 0.6) - 0.8; val g = 1 - out((t - 0.5) / 0.35); val d = i - s; p.m = 1.0 + 9 * exp(-d * d * 1.3) * g; if (d > 0.9) { p.m = max(0.001, p.m - g) }; p.a = if (d < 1.2) 1.0 else 0.0 }
            Enter.rain -> { val u = late / 0.62; p.y = -9.0 * (1 - bounce(u)); p.a = if (u > 0) 1.0 else 0.0; val hit = 0.3 * bump(u, 0.364, 0.07) + 0.16 * bump(u, 0.727, 0.05); p.top = hit; p.r = a(1) * 0.35 * (1 - unit(u / 0.36)) }
            Enter.stamp -> { val step = min(0.08, 0.55 / n); val u = (t - i * step) / 0.16; p.sx = 1.0 + 2.6 * (1 - out(u)); p.sy = p.sx; p.a = unit(u * 2.5); p.r = a(1) * 0.7 * (1 - out(u)); for (j in 0 until l.n) if (j != l.i) { val since = t - j.toDouble() * step - 0.13; if (since > 0 && since < 0.3) { p.y += 0.16 * ring(since, 9.0, 14.0) * (if (abs(j - l.i) < 3) 1.0 else 0.5) } } }
            Enter.flag -> { val k = exp(-3.2 * t); p.x = -9.0 * (1 - out(t / 0.45)); p.y = 2.4 * k * sin(10 * t - i * 0.8); p.r = 0.5 * k * cos(10 * t - i * 0.8); p.a = unit(t * 9) }
            Enter.write -> { p.trim = out((t - i * min(0.07, 0.5 / n)) / 0.5); p.fat = 0.35 + 0.65 * back((t - 0.5) / 0.4); p.a = if (p.trim > 0) 1.0 else 0.0 }
            Enter.fatten -> { val u = (t - 0.12 - i * gap) / 0.45; p.fat = 0.05 + 0.95 * back(u); p.a = unit(t * 10) }
            Enter.rows, Enter.tunnel, Enter.slats -> {  }
            Enter.flip -> { val u = late / 0.5; p.sx = cos((1 - out(u)) * PI * 1.5); p.a = if (u > 0) 1.0 else 0.0 }
            Enter.gather -> { val u = (t - 0.12 * (a(4) + 1) / 2) / 0.6; val k = 1 - back(u); p.x = a(1) * 6 * k; p.y = a(2) * 8 * k; p.r = a(3) * 4 * (1 - out(u)); p.sx = 0.4 + 0.6 * out(u); p.sy = p.sx; p.a = unit(u * 4) }
            Enter.collide -> { val side = if (l.c < 0) -1.0 else 1.0; val hit = 0.24; if (t < hit) { val u = t / hit; p.x = side * 9 * (1 - u * u) } else { val s = t - hit; val q = exp(-6 * s) * sin(2 * PI * 2.2 * s); p.m = 1.0 + 0.9 * q * side * (if (l.i % 2 == 0) 1 else -1); p.top = 0.22 * abs(a(1)) * exp(-5 * s) * abs(sin(9 * s)); p.foot = 0.16 * abs(a(2)) * exp(-5 * s) * abs(sin(8 * s)) } }
            Enter.jelly -> { val s = 0.7 * ring(t - 0.02 * abs(l.c), 2.4, 5.5) * unit(t * 12); p.sx = max(0.1, 1 + s * 0.6); p.sy = max(0.1, 1 - 0.7 * s); p.x = l.c * s * 0.6; p.a = unit(t * 10) }
            Enter.domino -> { val u = late / 0.6; val v = PI / 2 * (1 - bounce(u)); p.r = v; p.x = l.h * sin(v); p.y = l.h * (1 - cos(v)); p.a = unit(u * 7) }
            Enter.swing -> { val arm = l.h + 1; val drop = -9 * (1 - out(t / 0.3)); val v = 0.5 * ring(t, 1.15, 2.7); p.x = l.c * cos(v) - arm * sin(v) - l.c; p.y = l.c * sin(v) + arm * cos(v) - arm + drop; p.r = v; p.a = unit(t * 8) }
        }
        return p
    }

    /** How much the waiting has set in. */
    fun calmed(t: Double): Double { val u = unit((t - 0.9) / 0.9); return u * u * (3 - 2 * u) }
    fun idle(kind: Idle, l: Letter, time: Double): Pose {
        val p = Pose(); val g = calmed(time); if (g <= 0) return p; val i = l.i.toDouble(); val n = l.n.toDouble(); val t = time - 0.9
        when (kind) {
            Idle.flux -> { p.m = 1.0 + 0.62 * g * sin(1.9 * t - i * 0.8) }
            Idle.skyline -> { p.top = 0.13 * g * (1 - cos(1.8 * t - i * 0.75)) }
            Idle.roots -> { p.foot = 0.13 * g * (1 - cos(1.8 * t - i * 0.75)) }
            Idle.waist -> { p.mid = 0.27 * g * sin(1.9 * t - i * 0.65) }
            Idle.ink -> { p.fat = 1.0 + 0.34 * g * sin(2.1 * t - i * 0.6); p.m = 1.0 + 0.2 * g * sin(2.1 * t - i * 0.6) }
            Idle.flag -> { p.y = 0.3 * g * sin(2.2 * t - i * 0.55); p.r = 0.06 * g * cos(2.2 * t - i * 0.55) }
            Idle.focus -> { val s = (n - 1) / 2 * (1 - cos(0.85 * t)); val d = i - s; p.m = 1.0 + 1.9 * g * exp(-d * d / 1.3) }
            Idle.teeter -> { val v = 0.12 * g * (1 - cos(2.3 * t)); if (l.i % 2 == 0) { p.top = v } else { p.foot = v } }
            Idle.hop -> { val k = t / 0.24; val turn = k.toInt() % (l.n + 5); if (turn == l.i) { val u = k - k.toInt(); val v = sin(PI * u) * g; p.y = -0.42 * v; p.top = 0.1 * cos(2 * PI * u) * g; p.m = 1.0 + 0.3 * v } }
        }
        return p
    }

    /** It is turned over. */
    fun turn(kind: Turn, l: Letter, t: Double): Pose {
        val p = Pose(); val i = l.i.toDouble(); val u = (t - i * min(0.035, 0.25 / l.n)) / 0.45; if (u <= 0) return p; val v = sin(PI * unit(u))
        when (kind) {
            Turn.hop -> { p.y = -0.7 * v; p.top = 0.12 * v }
            Turn.flip -> { p.sx = cos(2 * PI * out(u)) }
            Turn.surge -> { p.m = 1.0 + 2.4 * v }
            Turn.pulse -> { p.fat = 1.0 + 0.5 * v }
            Turn.wave -> { p.top = 0.3 * v; p.foot = 0.1 * v }
        }
        return p
    }
    /** Its meaning, character by character. */
    fun gloss(kind: Gloss, l: Letter, t: Double): Pose {
        val p = Pose(); val late = t - 0.06 - l.i * min(0.03, 0.4 / l.n); if (late <= 0) { p.a = 0.0; return p }
        when (kind) {
            Gloss.pop -> { p.sx = max(0.0, elastic(late / 0.6)); p.sy = p.sx }
            Gloss.drop -> { val u = late / 0.5; p.y = -2.4 * (1 - bounce(u)); p.a = unit(u * 5) }
            Gloss.stamp -> { val u = late / 0.15; p.sx = 1.0 + 1.8 * (1 - out(u)); p.sy = p.sx; p.a = unit(u * 2) }
            Gloss.rise -> { val u = late / 0.42; p.y = 1.5 * (1 - back(u)); p.a = unit(u * 3) }
            Gloss.flip -> { val u = late / 0.38; p.sy = max(0.02, back(u)); p.y = 0.5 * (1 - back(u)); p.a = unit(u * 4) }
            Gloss.fan -> { val u = late / 0.45; p.r = -1.5 * (1 - back(u)); p.x = -0.8 * (1 - back(u)); p.sx = 0.3 + 0.7 * out(u); p.sy = p.sx; p.a = unit(u * 4) }
        }
        return p
    }

    /** How long a letter may still be on its way. */
    const val FLIGHT = 1.25
    /** How long the next word waits for the last one to get out of its way. */
    fun pause(kind: Pass) = when (kind) { Pass.blast -> 0.16; Pass.rocket, Pass.crush, Pass.balloon -> 0.26; Pass.collect, Pass.sweep, Pass.unwrite, Pass.thin, Pass.vortex -> 0.34 }
    /** It goes. (gx, gy): the way from this letter to the head of the progress bar. */
    fun pass(kind: Pass, l: Letter, t: Double, gx: Double, gy: Double): Pose {
        val p = Pose(); val i = l.i.toDouble(); val gap = min(0.03, 0.2 / l.n); val late = t - i * gap
        fun a(s: Int) = luck(l.i, l.seed, s)
        when (kind) {
            Pass.rocket -> { val u = max(0.0, late); if (u < 0.1) { p.top = 0.2 * sin(PI / 2 * u / 0.1) } else { val v = u - 0.1; p.top = 0.2 * (1 - unit(v * 9)); p.y = -130.0 * v * v } }
            Pass.crush -> { val u = unit(late / 0.28); val e = u * u; p.foot = 0.97 * e; p.fat = 1.0 - 0.5 * e; p.a = if (u < 1) 1.0 else 0.0 }
            Pass.blast -> { val u = t / 0.6; val way = atan2(a(1) * 1.4 - 0.2, l.c + a(2) * 0.8); val far = (8 + 4 * a(3)) * out(u); p.x = cos(way) * far; p.y = sin(way) * far + 5 * unit(u) * unit(u); p.r = a(4) * 5 * out(u); p.sx = 1.0 - 0.45 * out(u); p.sy = p.sx; p.a = 1.0 - unit((u - 0.3) / 0.5) }
            Pass.collect -> { val u = unit((late - 0.02) / 0.36); val e = u * u * (2.2 * u - 1.2); p.x = gx * u * u; p.y = gy * e; p.r = a(1) * 3 * u * u; p.sx = 1.0 - 0.92 * u * u; p.sy = p.sx; p.a = if (u < 1) 1.0 else 0.0 }
            Pass.sweep -> { val u = t / 0.36 * (l.n.toDouble() + 0.5) - i; p.m = max(0.001, 1 - unit(u)); p.a = if (u < 1) 1.0 else 0.0 }
            Pass.unwrite -> { p.trim = 1.0 - out(late / 0.3); p.a = if (p.trim > 0.01) 1.0 else 0.0 }
            Pass.thin -> { val u = unit(late / 0.3); p.fat = max(0.03, 1 - u * 1.1); p.y = -2.0 * u * u; p.a = 1.0 - unit((u - 0.7) / 0.3) }
            Pass.vortex -> { val u = unit(t / 0.46); val v = 7.5 * u * u; val far = l.c * (1 - u) * (1 + 0.5 * sin(PI * u)); p.x = far * cos(v) - l.c; p.y = far * sin(v) * 0.9 - 0.5 * u; p.r = v; p.sx = 1.0 - u; p.sy = p.sx; p.a = if (u < 1) 1.0 else 0.0 }
            Pass.balloon -> { val u = (t - 0.14 * (a(1) + 1) / 2) / 0.18; p.fat = 1.0 + 1.5 * unit(u); p.sx = 1.0 + 0.15 * unit(u); p.sy = p.sx; p.a = if (u < 1) 1.0 else 0.0 }
        }
        return p
    }
    /** [side]: -1 swiped to the left, 1 to the right. */
    fun lose(kind: Lose, l: Letter, t: Double, side: Double): Pose {
        val p = Pose(); val wait = (if (side > 0) l.n - 1 - l.i else l.i).toDouble()
        fun a(s: Int) = luck(l.i, l.seed, s)
        when (kind) {
            Lose.crumble -> { val u = max(0.0, t - 0.08 * (a(1) + 1)); p.y = -2.0 * u + 34 * u * u; p.x = side * (3 + 3 * a(2)) * u; p.r = a(3) * 6 * u }
            Lose.wind -> { val u = max(0.0, t - 0.018 * wait); p.x = side * (3 * u + 40 * u * u); p.y = -2.0 * sin(u * 5 + a(1)) * unit(u * 4); p.r = side * 5 * u; p.a = 1.0 - unit((u - 0.35) / 0.3) }
            Lose.melt -> { val u = max(0.0, t - 0.05 * (a(1) + 1)); p.foot = -0.45 * out(u / 0.45); p.top = 0.9 * unit((u - 0.08) / 0.4) * unit((u - 0.08) / 0.4); p.fat = 1.0 - 0.4 * unit(u / 0.4); p.y = 30.0 * unit(u - 0.16) * unit(u - 0.16); p.a = 1.0 - unit((u - 0.34) / 0.2) }
            Lose.deflate -> { val u = max(0.0, t - 0.04 * (a(1) + 1)); p.top = 0.86 * bounce(u / 0.42); p.fat = 1.0 - 0.55 * unit(u / 0.3); p.r = a(2) * 0.5 * unit(u / 0.3); p.y = 40.0 * unit(u - 0.34) * unit(u - 0.34) }
            Lose.roll -> { val u = max(0.0, t - 0.03 * wait); p.x = side * 40 * u * u; p.r = side * 30 * u * u }
        }
        return p
    }
}

/** Deals every kind once, in a new order, before any comes again. */
class Bag<T>(private val all: List<T>) {
    private val left = ArrayList<T>(); private var last: T? = null
    fun draw(): T { if (left.isEmpty()) { left += all.shuffled(); if (left.size > 1 && left.last() == last) { val x = left[0]; left[0] = left.last(); left[left.lastIndex] = x } }; return left.removeAt(left.lastIndex).also { last = it } }
}
