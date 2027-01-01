package cidian.ui

import android.graphics.Path
import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.launch
import cidian.core.Lettering
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import cidian.core.Card
import cidian.core.Drill
import cidian.core.Lexicon
import cidian.core.Lines
import cidian.core.Stage
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max

/** The list a run of cards goes through, and the name its progress is kept under. [sheet]: from the word sheet, which shows the meanings alone; a unit shows them with their parts of speech. */
data class DrillList(val id: String, val cards: List<String>, val sheet: Boolean) { override fun toString() = id }

/** One word at a time. A tap turns it over, another passes it; a swipe to either side means it was forgotten. The stage draws everything that moves. */
@Composable
fun DrillScreen(shelf: Shelf, book: Lexicon, list: DrillList) {
    fun open(): Drill {
        val mine = list.cards.toSet(); val kept = shelf.drills[list.id]?.follow(list.cards) { book.card(it) != null && it in (if (list.sheet) shelf.owned else mine) }
        // A finished run over words this list no longer holds says nothing about the ones it holds now.
        return kept?.takeIf { it.all.isNotEmpty() && (it.left.isNotEmpty() || it.all.toSet() == mine) } ?: Drill.start(list.cards)
    }
    val context = LocalContext.current; val room = LocalRoom.current
    var run by remember { mutableStateOf(open()) }
    /** The run before the last card went, for a finger that was too quick. */
    var before by remember { mutableStateOf<Drill?>(null) }; var resetting by remember { mutableStateOf(false) }
    val stage = remember { Stage<Path>().apply { calm = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f } }; val painter = remember { Painter() }
    val lively = shelf.lively; var frame by remember { mutableLongStateOf(0L) }
    if (lively) LaunchedEffect(Unit) { while (true) withFrameNanos { frame = it } }
    // Where the printed card lies while a finger pulls it, and how far it has faded in.
    val slide = remember { Animatable(0f) }; val shade = remember { Animatable(1f) }; val scope = rememberCoroutineScope()

    fun card() = run.current?.let { book.card(it, shelf.deck.picks[it]) }
    fun meaning(card: Card) = if (list.sheet || card.id.startsWith("~")) card.meaning else book.entries[card.index].brief
    fun gloss(card: Card) = Letters.set(meaning(card), stage.w - 2 * Stage.EDGE, stage.h * 0.38, minOf(190.0, stage.w * 0.23))
    /** The card on top of the run, or the end of it. */
    fun deal() {
        if (!shelf.lively) return
        stage.part = if (run.all.isEmpty()) 0.0 else run.done / run.all.size.toDouble(); stage.hasMore = run.left.size > 1; val card = card()
        if (card != null) stage.deal(Lines.words(card.title), gloss(card), run.shown) else { stage.finish(Letters.set("全部 过关", stage.w - 30, stage.h * 0.62, stage.w * 0.5)); Haptic.done() }
    }
    fun set(next: Drill) { run = next; shelf.keep(next, list.id) }
    fun restart() { stage.clear(); before = null; set(Drill.start(list.cards)); deal(); Haptic.done() }
    fun undo() { before?.let { Haptic.tap(); stage.clear(); before = null; set(it); deal() } }
    fun tap(x: Double, y: Double) {
        if (run.current == null) return; Haptic.tap()
        if (!shelf.lively) { if (run.shown) { before = run; set(run.pass()); scope.launch { shade.snapTo(0f); shade.animateTo(1f, tween(180)) }; if (run.current == null) Haptic.done() } else set(run.copy(shown = true)); return }
        if (!run.shown) { stage.reveal(x, y); set(run.copy(shown = true)) } else { before = run; stage.pass(); set(run.pass()); deal() }
    }
    fun forget(side: Double) {
        if (run.current == null) return; Haptic.tap()
        if (shelf.lively) { before = run; stage.lose(side); set(run.forget()); deal() }
        else if (!slide.isRunning) scope.launch { slide.animateTo((side * stage.w * 1.3).toFloat(), tween(200)); before = run; set(run.forget()); slide.snapTo(0f); shade.snapTo(0f); shade.animateTo(1f, tween(160)) }
    }
    /** The same card, printed or dancing. */
    fun switch() { Haptic.tap(); shelf.lively = !shelf.lively; deal() }
    // Another device went on with this run.
    val elsewhere = shelf.drills[list.id]; val known = remember { mutableStateOf(elsewhere) }
    LaunchedEffect(elsewhere) { if (elsewhere != known.value) { known.value = elsewhere; if (elsewhere != run) { run = open(); before = null; stage.clear(); deal() } } }

    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = minOf(maxWidth - 24.dp, 1100.dp); val left = (maxWidth - wide) / 2; val top = room.top + 56.dp + 22.dp; val high = maxOf(200.dp, maxHeight - top - room.bottom - 50.dp - 14.dp - 46.dp)
        remember(wide, left, top, high) {
            val first = stage.w == 0.0
            stage.w = wide.value.toDouble(); stage.h = high.value.toDouble(); stage.cx = (left + wide / 2).value.toDouble(); stage.cy = (top + high / 2).value.toDouble(); stage.barX = left.value.toDouble(); stage.barY = top.value - 14.0; stage.barW = stage.w
            if (first) deal() else card()?.let { stage.refit(gloss(it)) }
        }
        val dp = LocalDensity.current.density
        if (lively) Canvas(Modifier.fillMaxSize()) { val at = frame / 1e9; drawIntoCanvas { c -> painter.canvas = c.nativeCanvas; val n = c.nativeCanvas.save(); c.nativeCanvas.scale(dp, dp); stage.paint(painter, at); c.nativeCanvas.restoreToCount(n) } }
        else {
            val part by animateFloatAsState(if (run.all.isEmpty()) 0f else run.done / run.all.size.toFloat(), tween(250), label = "done")
            Box(Modifier.offset(left, top - 18.dp).width(wide).height(8.dp).background(Ink.line, CircleShape)) { Box(Modifier.fillMaxWidth(part).fillMaxHeight().background(Ink.text, CircleShape)) }
            val now = card(); if (now == null) Plain(Letters.set("全部 过关", stage.w - 30, stage.h * 0.62, stage.w * 0.42, style = Letters.Style.song), Modifier.align(Alignment.Center).width(wide))
            else {
                if (run.left.size > 1) Box(Modifier.offset(left, top).size(wide, high).graphicsLayer { scaleX = 0.94f; scaleY = 0.96f; translationY = 24.dp.toPx() }.alpha(0.6f).background(Ink.tile, RoundedCornerShape(34.dp)))
                Printed(shelf, book, now, meaning(now), run.shown, wide, high, Modifier.offset(left, top).size(wide, high).graphicsLayer { translationX = slide.value * dp; rotationZ = (slide.value / 22).coerceIn(-14f, 14f); alpha = 0.35f + 0.65f * shade.value })
            }
        }
        TopBar("${run.done} / ${run.all.size}", null, shelf::back) { Box(Modifier.alpha(if (run.isFresh) 0.35f else 1f)) { IconButton(Icons.reset, "重置") { if (!run.isFresh) resetting = true } } }
        val card = card()
        if (card == null) Box(Modifier.align(Alignment.BottomCenter).padding(bottom = room.bottom + 44.dp).height(50.dp).press { restart() }.background(Ink.text, CircleShape).padding(horizontal = 40.dp).semantics { contentDescription = "再来一遍" }, Alignment.Center) { Txt("再来一遍", size = 16f, weight = 600, color = Ink.paper) }
        else {
            val onTap by rememberUpdatedState(::tap); val onForget by rememberUpdatedState(::forget)
            Box(Modifier.offset(left, top).size(wide, high).systemGestureExclusion().pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(); val speed = VelocityTracker().apply { addPosition(down.uptimeMillis, down.position) }; var x = 0f; var y = 0f; var dragging = false; stage.touch(true, stage.cx - stage.w / 2 + down.position.x / density)
                    while (true) {
                        val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                        x += change.positionChange().x; y += change.positionChange().y; speed.addPosition(change.uptimeMillis, change.position); change.consume()
                        if (!dragging && hypot(x, y) > 12 * density) dragging = true
                        stage.touch(true, stage.cx - stage.w / 2 + (down.position.x + x) / density); if (dragging) { if (shelf.lively) stage.drag(x / density.toDouble(), y / density * 0.25) else { val to = x / density; scope.launch { slide.snapTo(to) } } }
                        if (!change.pressed) break
                    }
                    stage.touch(false); val fling = speed.calculateVelocity().x / density; val far = abs(x) / density
                    if (!dragging) onTap(stage.cx - stage.w / 2 + down.position.x / density, stage.cy - stage.h / 2 + down.position.y / density)
                    else if (abs(x) > abs(y) && (far > 90 || abs(fling) > 800) && fling * x >= 0) scope.launch { onForget(if (x > 0) 1.0 else -1.0) } else { stage.release(); scope.launch { slide.animateTo(0f, tween(220)) } }
                }
            }.semantics(mergeDescendants = true) {
                contentDescription = if (run.shown) "${card.title}，${meaning(card)}" else card.title; onClick { tap(stage.cx, stage.cy); true }; customActions = listOf(CustomAccessibilityAction("忘了") { forget(1.0); true })
            })
            Row(Modifier.align(Alignment.BottomCenter).padding(bottom = room.bottom + 14.dp), Arrangement.spacedBy(8.dp)) {
                RoundButton(Icons.undo, "撤回", faint = before == null) { undo() }
                RoundButton(Icons.lively, "动效", on = lively) { switch() }
                RoundButton(Icons.speaker, "朗读") { Haptic.tap(); shelf.speak(card.spoken) }
                RoundButton(Icons.book, "打开词条") { shelf.go(Route.Word(card.index, null, false)) }
            }
        }
    }
    if (resetting) Ask("重置进度，从头再来？", yes = "重置", onClose = { resetting = false }) { restart() }
}

/** A text as large as its room allows, standing still. */
@Composable private fun Plain(text: Lettering<Path>, modifier: Modifier) { val painter = remember { Painter() }; Canvas(modifier.height(text.height.dp)) { drawIntoCanvas { c -> painter.canvas = c.nativeCanvas; val n = c.nativeCanvas.save(); c.nativeCanvas.scale(density, density); for (g in text.glyphs) painter.letter(g.outline, text.em, size.width / density / 2.0 + g.x, text.height / 2 + g.y, 0.0, 1.0, text.tall, 1.0); c.nativeCanvas.restoreToCount(n) } } }

/** The card with the movements turned off: the word and a sentence it stands in, printed large. Once it is turned over, the meaning and the translation join them. */
@Composable
private fun Printed(shelf: Shelf, book: Lexicon, card: Card, meaning: String, shown: Boolean, wide: Dp, high: Dp, modifier: Modifier) {
    val w = wide.value - 40.0; val h = high.value.toDouble()
    val sample = book.lead(card.id, shelf.deck.picks[card.id])?.let { (index, number) -> shelf.samples[book.entries[index].word]?.getOrNull(number) }
    val word = remember(card.id, shown, wide, high, sample == null) { Letters.set(Lines.words(card.title).joinToString(" "), w, h * (if (shown) 0.28 else if (sample == null) 0.8 else 0.5), if (shown) max(150.0, w * 0.24) else max(230.0, w * 0.36), 24.0, Letters.Style.serif, if (shown) 1.5 else 2.7) }
    val gloss = remember(meaning, shown, wide, high, sample == null) { if (shown) Letters.set(meaning, w, h * (if (sample == null) 0.5 else 0.28), max(88.0, w * 0.11), 18.0, Letters.Style.song, 1.2) else null }
    Column(modifier.background(Ink.tile, RoundedCornerShape(34.dp)).padding(horizontal = 20.dp, vertical = 22.dp), Arrangement.spacedBy(20.dp, if (shown || sample != null) Alignment.Top else Alignment.CenterVertically)) {
        if (sample == null) { Plain(word, Modifier.fillMaxWidth()); gloss?.let { Plain(it, Modifier.fillMaxWidth()) } }
        else {
            // As large as the sentence leaves room for.
            val rest = if (gloss == null) (h - 84) / 2.25 - 8 else h - 44 - word.height - 40 - gloss.height - 20 - 30; val size = 0.94f * kotlin.math.sqrt(w * max(1.0, rest) / (0.72 * sample.english.length + if (shown) 1.15 * sample.chinese.length else 0.0)).coerceIn(15.0, (if (shown) 32.0 else 38.0) * if (w > 700) 1.5 else 1.0).toFloat()
            Box(if (shown) Modifier else Modifier.weight(1.25f), Alignment.Center) { Plain(word, Modifier.fillMaxWidth()) }; gloss?.let { Plain(it, Modifier.fillMaxWidth()) }; Rule()
            Column(Modifier.weight(1f), Arrangement.spacedBy(12.dp, Alignment.CenterVertically)) {
                Txt(marked(sample.english, SpanStyle(fontFamily = Face.serif(size, 700))), size = size, font = Face.serif(size, 400), color = Ink.soft, leading = 1.35f)
                if (shown) Txt(marked(sample.chinese, SpanStyle(fontFamily = Face.songBold)), size = size * 0.82f, font = Face.song, color = Ink.soft, leading = 1.5f)
            }
        }
    }
}
