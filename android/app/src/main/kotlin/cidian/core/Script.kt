package cidian.core

import kotlin.math.*

/**
 * Our own letters: bare strokes in a box that can be pulled to any width and height while the pen stays as thick as it is.
 * Heights are told in four lines: 0 the top of b, 1 the top of x, 2 the foot of x, 3 the foot of p. A star rounds the corner.
 * The same table as in the iPhone app (App/Core/Script.swift).
 */
object Script {
    private const val TABLE = """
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
    class Node(@JvmField val x: Double, @JvmField val y: Double, @JvmField val round: Boolean)
    class Stroke(@JvmField val closed: Boolean, @JvmField val nodes: List<Node>)
    class Sign(@JvmField val wide: Double, @JvmField val strokes: List<Stroke>)
    val signs: Map<Char, Sign> by lazy {
        TABLE.lines().map { it.trim().split(" ", limit = 3) }.filter { it.size == 3 }.associate { (name, wide, strokes) ->
            name[0] to Sign(wide.toDouble(), strokes.split("|").map { stroke -> Stroke(stroke.startsWith("@"), stroke.removePrefix("@").split(" ").map { node -> val at = node.removeSuffix("*").split(","); Node(at[0].toDouble(), at[1].toDouble(), node.endsWith("*")) }) })
        } + (' ' to Sign(0.5, emptyList()))
    }
    class Zones(@JvmField val top: Double, @JvmField val tail: Double, @JvmField val dots: Boolean)
    /** How much of the height the tops and the tails of a line need. */
    fun zones(text: String) = Zones(if (text.any { it in "bdfhkl'/()" || it.isUpperCase() || it.isDigit() }) 0.25 else if (text.any { it in "ijt" }) 0.16 else 0.0, if (text.any { it in "gjpqy" }) 0.2 else if ("," in text) 0.1 else 0.0, text.any { it in "ij" })

    /** A drawn letter: moves, lines and curves around its own middle. 0 x y, 1 x y, 2 x1 y1 x2 y2 x y. */
    class Trace { @JvmField var at = DoubleArray(96); @JvmField var size = 0; fun add(vararg v: Double) { if (size + v.size > at.size) at = at.copyOf(at.size * 2); v.copyInto(at, size); size += v.size } }
    /** [l0]..[l3]: where the four heights lie, from the middle of the box; [w]: between the middles of the outer strokes. */
    fun trace(sign: Sign, w: Double, l0: Double, l1: Double, l2: Double, l3: Double): Trace {
        val out = Trace(); val most = 0.62 * min(w, l2 - l1)
        fun y(v: Double) = if (v <= 1) l0 + (l1 - l0) * v else if (v <= 2) l1 + (l2 - l1) * (v - 1) else l2 + (l3 - l2) * (v - 2)
        for (stroke in sign.strokes) {
            val n = stroke.nodes.size; val xs = DoubleArray(n) { (stroke.nodes[it].x - 0.5) * w }; val ys = DoubleArray(n) { y(stroke.nodes[it].y) }
            // How much of the way from corner a towards corner b its curve may take.
            fun cut(a: Int, b: Int): Double { val far = hypot(xs[b] - xs[a], ys[b] - ys[a]); return if (far <= 0.001) 0.0 else min(far * (if (stroke.nodes[b].round) 0.5 else 0.85), most) / far }
            for (i in 0 until if (stroke.closed) n + 1 else n) {
                val k = i % n; val x = xs[k]; val y = ys[k]
                if (!stroke.nodes[k].round || !stroke.closed && (i == 0 || i == n - 1)) { out.add(if (i == 0) 0.0 else 1.0, x, y); continue }
                val b = (k + n - 1) % n; val o = (k + 1) % n; val back = cut(k, b); val on = cut(k, o); val bx = (xs[b] - x) * back; val by = (ys[b] - y) * back; val ox = (xs[o] - x) * on; val oy = (ys[o] - y) * on
                if (i == 0) { out.add(0.0, x + ox, y + oy); continue }
                out.add(1.0, x + bx, y + by); out.add(2.0, x + bx * 0.44, y + by * 0.44, x + ox * 0.44, y + oy * 0.44, x + ox, y + oy)
            }
        }
        return out
    }
}

/** One letter as it stands in its row at this moment, told from the middle of the row's box. */
class Block(@JvmField val i: Int, @JvmField val x: Double, @JvmField val y: Double, @JvmField val w: Double, @JvmField val h: Double, @JvmField val pen: Double, @JvmField val trace: Script.Trace)

/** A row of letters that always fills its box, however the letters share it among themselves. */
class Row(text: String) {
    val text = text.filter { it in Script.signs }; val signs = this.text.map { Script.signs.getValue(it) }; private val zones = Script.zones(this.text)

    /** The thickness of the pen for a box of this size, when the letters stand still. */
    fun pen(w: Double, h: Double) = min(0.3 * pitch(w), min(h * 0.115, w * 0.16))
    /** The room of an ordinary letter when the row is this wide. */
    fun pitch(w: Double) = w / (0.59 * signs.sumOf { it.wide } + 0.3 * signs.size + 0.11 * (signs.size - 1))
    fun lay(w: Double, h: Double, poses: List<Pose>, most: Double = Double.POSITIVE_INFINITY): List<Block> {
        if (signs.isEmpty()) return emptyList()
        val pen = min(pen(w, h), most); val share = DoubleArray(signs.size) { min(1.0, poses[it].m * 1.4) }; val all = share.sum()
        var wide = 0.0; for (i in signs.indices) wide += signs[i].wide * poses[i].m
        var gap = 0.37 * pen; val rest = w - pen * all - gap * max(0.0, all - 1); var unit = if (wide > 0.05) max(0.0, rest) / wide else 0.0
        // Only bars, as in "ill": they move apart a little and stand in the middle.
        if (wide <= 0.05) { gap = min(pen * 1.1, if (all > 1) (w - pen * all) / (all - 1) else 0.0); unit = 0.0 }
        var x = if (unit > 0) -w / 2 else -(unit * wide + pen * all + gap * max(0.0, all - 1)) / 2
        val out = ArrayList<Block>(signs.size)
        for (i in signs.indices) {
            val p = poses[i]; val s = share[i]; val width = signs[i].wide * p.m * unit; val room = pen * s + width; val left = x; x += room + gap * s
            val top = -h / 2 + h * p.top; val foot = h / 2 - h * p.foot; val tall = foot - top; if (!(tall > 1 && s > 0.02 && p.a > 0.01)) continue
            val thick = max(0.6, min(pen * s * p.fat, tall * 0.2)); val half = thick / 2; val upper = if (zones.top > 0) max(zones.top * tall, if (zones.dots) min(2.3 * thick, tall * 0.3) else 0.0) else 0.0; val mid = (top + foot) / 2
            val l0 = top + half - mid; val l3 = foot - half - mid; val l1 = l0 + upper; val l2 = l3 - zones.tail * tall; val shift = max(-upper * 0.7, min(p.mid * (l2 - l1), (l2 - l1) * 0.45))
            out += Block(i, left + room / 2, mid, width, tall, thick, Script.trace(signs[i], width, l0, l1 + shift, l2, l3))
        }
        return out
    }
}
