package cidian.ui

import android.content.res.AssetManager
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.Typeface
import cidian.core.Brush
import cidian.core.Glyph
import cidian.core.Lettering
import cidian.core.Lines
import cidian.core.Script
import kotlin.math.max
import kotlin.math.min

/** Turns a text into single characters that can be moved on their own. */
object Letters {
    /** [poster]: the tall face that goes with our own letters; the others are those of the rest of the app. */
    enum class Style(val rise: Float, val leading: Double) { poster(37f, 1.14), serif(25f, 0.98), song(37f, 1.3) }
    private val cache = HashMap<String, Path>()
    private val huang by lazy { pen(Typeface.createFromAsset(Face.assets, "ZCOOLQingKe.ttf")) }; private val latin by lazy { pen(Typeface.create("sans-serif-condensed", Typeface.BOLD)) }
    private val song by lazy { pen(Typeface.createFromAsset(Face.assets, "NotoSerifSC.ttf")) }; private val serif by lazy { pen(Typeface.Builder(Face.assets, "Newsreader.ttf").setFontVariationSettings("'wght' 600, 'opsz' 72").build()) }; private val small by lazy { pen(Typeface.Builder(Face.assets, "Newsreader.ttf").setFontVariationSettings("'wght' 500, 'opsz' 30").build()) }
    private fun pen(face: Typeface) = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = face; textSize = 100f }
    private fun pen(c: Char, style: Style) = when (style) { Style.poster -> if (c.code < 0x2000) latin else huang; Style.serif -> if (c.code < 0x3000) serif else song; Style.song -> if (c.code < 0x2000) small else song }
    /** Where each character of a line starts, and where the line ends, at size 100. */
    private fun starts(text: String, style: Style): FloatArray {
        val out = FloatArray(text.length + 1); var from = 0; var x = 0f
        while (from < text.length) { val pen = pen(text[from], style); var to = from; while (to < text.length && pen(text[to], style) === pen) to++; for (i in from..to) out[i] = x + pen.getRunAdvance(text, from, to, from, to, false, i); x = out[to]; from = to }
        return out
    }
    /** All outlines are kept at size 100, their middle at zero. */
    private fun outline(c: Char, wide: Float, style: Style) = cache.getOrPut("$c $wide $style") { Path().also { pen(c, style).getTextPath(c.toString(), 0, 1, -wide / 2, style.rise, it) } }
    /** As large as it can be, and pulled up to fill what room is left above it, but by no more than [most]. */
    fun set(text: String, wide: Double, high: Double, from: Double, least: Double = 16.0, style: Style = Style.poster, most: Double = 1.4): Lettering<Path> {
        val leading = style.leading; val (size, lines) = Lines.fit(text, wide, high, from, least, leading) { if (it.isEmpty()) 0.0 else starts(it, style).last() / 100.0 }; val tall = min(most, max(1.0, high / (lines.size * leading * size))); val out = ArrayList<Glyph<Path>>()
        lines.forEachIndexed { n, line -> val x = starts(line, style); val y = (n - (lines.size - 1) / 2.0) * leading * size * tall; for (i in line.indices) if (line[i] != ' ') out += Glyph(((x[i] + x[i + 1] - x.last()) / 2) * size / 100, y, outline(line[i], x[i + 1] - x[i], style)) }
        return Lettering(out, size, lines.size * leading * size * tall, tall)
    }
}

/** Draws the stage; the canvas is already scaled to dp. */
class Painter : Brush<Path> {
    lateinit var canvas: Canvas
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG); private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }; private val triangle = Path().apply { moveTo(0f, -0.6f); lineTo(0.55f, 0.4f); lineTo(-0.55f, 0.4f); close() }
    private val way = Path(); private val cut = Path(); private val measure = PathMeasure()
    private val star by lazy { Path().apply { for (k in 0 until 28) { val far = if (k % 2 == 0) 1f else 0.82f; val a = k * Math.PI / 14; val x = (Math.cos(a) * far).toFloat(); val y = (Math.sin(a) * far).toFloat(); if (k == 0) moveTo(x, y) else lineTo(x, y) }; close() } }
    private fun Paint.ink(color: androidx.compose.ui.graphics.Color, a: Double) = apply { this.color = android.graphics.Color.argb((a.coerceIn(0.0, 1.0) * 255).toInt(), (color.red * 255).toInt(), (color.green * 255).toInt(), (color.blue * 255).toInt()) }
    private inline fun at(x: Double, y: Double, r: Double, draw: () -> Unit) { val n = canvas.save(); canvas.translate(x.toFloat(), y.toFloat()); if (r != 0.0) canvas.rotate(Math.toDegrees(r).toFloat()); draw(); canvas.restoreToCount(n) }
    override fun slab(depth: Int, x: Double, y: Double, w: Double, h: Double, r: Double, a: Double) = at(x, y, r) {
        val p = (w / 2).toFloat(); val q = (h / 2).toFloat()
        canvas.drawRoundRect(-p, -q, p, q, 34f, 34f, fill.ink(Ink.tile, if (depth == 0) a else a * 0.6)); canvas.drawRoundRect(-p, -q, p, q, 34f, 34f, line.ink(Ink.line, if (depth == 0) a * 0.9 else a * 0.5).apply { strokeWidth = 1f })
    }
    override fun trace(trace: Script.Trace, pen: Double, trim: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double, light: Boolean) = at(x, y, r) {
        way.rewind(); var i = 0; val t = trace.at
        while (i < trace.size) when (t[i].toInt()) {
            0 -> { way.moveTo(t[i + 1].toFloat(), t[i + 2].toFloat()); i += 3 }
            1 -> { way.lineTo(t[i + 1].toFloat(), t[i + 2].toFloat()); i += 3 }
            else -> { way.cubicTo(t[i + 1].toFloat(), t[i + 2].toFloat(), t[i + 3].toFloat(), t[i + 4].toFloat(), t[i + 5].toFloat(), t[i + 6].toFloat()); i += 7 }
        }
        val shown = if (trim >= 0.999) way else {
            // Written stroke after stroke, as far as the hand has got.
            cut.rewind(); measure.setPath(way, false); var all = 0f; do all += measure.length while (measure.nextContour()); var left = all * trim.toFloat(); measure.setPath(way, false)
            do { val n = measure.length; if (left > 0.01f) measure.getSegment(0f, min(n, left), cut, true); left -= n } while (measure.nextContour()); cut
        }
        canvas.scale(sx.toFloat(), sy.toFloat()); canvas.drawPath(shown, line.ink(if (light) Ink.paper else Ink.text, a).apply { strokeWidth = pen.toFloat() })
    }
    override fun letter(outline: Path, em: Double, x: Double, y: Double, r: Double, sx: Double, sy: Double, a: Double) = at(x, y, r) { canvas.scale((sx * em / 100).toFloat(), (sy * em / 100).toFloat()); canvas.drawPath(outline, fill.ink(Ink.text, a)) }
    override fun bit(shape: Int, x: Double, y: Double, size: Double, r: Double, a: Double) = at(x, y, r) {
        val s = size.toFloat()
        when (shape) {
            0 -> canvas.drawCircle(0f, 0f, s / 2, fill.ink(Ink.text, a))
            1 -> canvas.drawCircle(0f, 0f, s / 2, line.ink(Ink.text, a).apply { strokeWidth = 3.4f })
            2 -> canvas.drawRoundRect(-s * 0.8f, -s * 0.18f, s * 0.8f, s * 0.18f, s * 0.18f, s * 0.18f, fill.ink(Ink.text, a))
            3 -> { canvas.scale(s, s); canvas.drawPath(triangle, fill.ink(Ink.text, a)) }
            5 -> { line.ink(Ink.text, a).strokeWidth = 4f; canvas.drawLine(-s / 2, 0f, s / 2, 0f, line) }
            else -> { line.ink(Ink.text, a).strokeWidth = 4f; canvas.drawLine(0f, -s / 2, 0f, s / 2, line); canvas.drawLine(-s / 2, 0f, s / 2, 0f, line) }
        }
    }
    override fun ring(x: Double, y: Double, radius: Double, width: Double, a: Double) { canvas.drawCircle(x.toFloat(), y.toFloat(), radius.toFloat(), line.ink(Ink.text, a).apply { strokeWidth = width.toFloat() }) }
    override fun star(x: Double, y: Double, radius: Double, r: Double) = at(x, y, r) { canvas.scale(radius.toFloat(), radius.toFloat()); canvas.drawPath(star, fill.ink(Ink.text, 1.0)) }
    override fun block(x: Double, y: Double, w: Double, h: Double) { canvas.drawRect((x - w / 2).toFloat(), (y - h / 2).toFloat(), (x + w / 2).toFloat(), (y + h / 2).toFloat(), fill.ink(Ink.text, 1.0)) }
    override fun window(x: Double, y: Double, w: Double, h: Double, draw: () -> Unit) { val n = canvas.save(); canvas.clipRect((x - w / 2).toFloat(), (y - h / 2).toFloat(), (x + w / 2).toFloat(), (y + h / 2).toFloat()); draw(); canvas.restoreToCount(n) }
    override fun bar(track: Boolean, x: Double, y: Double, w: Double, h: Double) { val r = (h / 2).toFloat(); canvas.drawRoundRect(x.toFloat(), y.toFloat() - r, (x + w).toFloat(), y.toFloat() + r, r, r, fill.ink(if (track) Ink.line else Ink.text, 1.0)) }
}
