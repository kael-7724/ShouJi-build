package cidian.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitHorizontalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import cidian.core.Card
import cidian.core.Drill
import cidian.core.Lexicon
import kotlinx.coroutines.launch
import kotlin.math.abs

/** The list a run of cards goes through, and the name its progress is kept under. [sheet]: from the word sheet, which shows the meanings alone; a unit shows them with their parts of speech. */
data class DrillList(val id: String, val cards: List<String>, val sheet: Boolean) { override fun toString() = id }

/** One word at a time. A tap turns it over, another passes it; a swipe to either side means it was forgotten. */
@Composable
fun DrillScreen(shelf: Shelf, book: Lexicon, list: DrillList) {
    fun open(): Drill {
        val mine = list.cards.toSet(); val kept = shelf.drills[list.id]?.follow(list.cards) { book.card(it) != null && it in (if (list.sheet) shelf.owned else mine) }
        // A finished run over words this list no longer holds says nothing about the ones it holds now.
        return kept?.takeIf { it.all.isNotEmpty() && (it.left.isNotEmpty() || it.all.toSet() == mine) } ?: Drill.start(list.cards)
    }
    var run by remember { mutableStateOf(open()) }
    /** The run before the last card went, for a finger that was too quick. */
    var before by remember { mutableStateOf<Drill?>(null) }
    /** Counts the cards gone by: the same word coming up again at once is still a new card. */
    var turn by remember { mutableIntStateOf(0) }
    var resetting by remember { mutableStateOf(false) }; var leaving by remember { mutableStateOf(false) }
    val x = remember { Animatable(0f) }; val y = remember { Animatable(0f) }; val scope = rememberCoroutineScope(); val reach = with(LocalDensity.current) { 90.dp.toPx() }; val far = with(LocalDensity.current) { 900.dp.toPx() }
    fun set(next: Drill) { run = next; shelf.keep(next, list.id) }
    // Another device went on with this run.
    val elsewhere = shelf.drills[list.id]; val known = remember { mutableStateOf(elsewhere) }
    LaunchedEffect(elsewhere) { if (elsewhere != known.value) { known.value = elsewhere; if (elsewhere != run && !leaving) { run = open(); before = null; turn++ } } }
    /** The card flies off, and the next one is already lying under it. */
    fun go(dx: Float, dy: Float, act: (Drill) -> Drill) {
        if (leaving) return; leaving = true
        scope.launch {
            val way = tween<Float>(200); if (dx != 0f) x.animateTo(dx, way) else y.animateTo(dy, way)
            before = run; set(act(run)); turn++; x.snapTo(0f); y.snapTo(0f); leaving = false; if (run.current == null) Haptic.done()
        }
    }
    fun restart() { before = null; set(Drill.start(list.cards)); turn++; Haptic.done() }
    fun tap() { if (leaving) return; Haptic.tap(); if (run.shown) go(0f, -far) { it.pass() } else set(run.copy(shown = true)) }
    fun forget(side: Float) { Haptic.tap(); go(side * far, 0f) { it.forget() } }

    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        TopBar("${run.done} / ${run.all.size}", null, shelf::back) { Box(Modifier.alpha(if (run.isFresh) 0.35f else 1f)) { IconButton(Icons.reset, "重置") { if (!run.isFresh) resetting = true } } }
        val part by animateFloatAsState(if (run.all.isEmpty()) 0f else run.done / run.all.size.toFloat(), tween(250), label = "done")
        Box(Modifier.widthIn(max = 620.dp).fillMaxWidth().padding(horizontal = 20.dp).height(3.dp).background(Ink.line, CircleShape)) { Box(Modifier.fillMaxWidth(part).fillMaxHeight().background(Ink.text, CircleShape)) }
        val card = run.current?.let { book.card(it, shelf.deck.picks[it]) }
        if (card == null) Column(Modifier.fillMaxSize().padding(bottom = 60.dp), Arrangement.spacedBy(28.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            Glyph(Icons.check, 64.dp); Song("全部过关", 24f)
            Box(Modifier.height(50.dp).press { restart() }.background(Ink.text, CircleShape).padding(horizontal = 40.dp).semantics { contentDescription = "再来一遍" }, Alignment.Center) { Txt("再来一遍", size = 16f, weight = 600, color = Ink.paper) }
        } else {
            val onTap by rememberUpdatedState(::tap); val onForget by rememberUpdatedState(::forget)
            Box(Modifier.weight(1f).widthIn(max = 620.dp).fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 30.dp)) {
                if (run.left.size > 1) Box(Modifier.fillMaxSize().graphicsLayer { scaleX = 0.95f; scaleY = 0.95f; translationY = 28.dp.toPx() }.alpha(0.55f).background(Ink.tile, RoundedCornerShape(28.dp)))
                val grown = remember(turn) { Animatable(if (turn == 0) 1f else 0.95f) }; LaunchedEffect(turn) { grown.animateTo(1f, tween(160)) }
                Box(Modifier.fillMaxSize().systemGestureExclusion().graphicsLayer { translationX = x.value; translationY = y.value; rotationZ = (x.value / 22.dp.toPx()).coerceIn(-14f, 14f); scaleX = grown.value; scaleY = grown.value }
                    .background(Ink.tile, RoundedCornerShape(28.dp))
                    .pointerInput(turn) {
                        awaitEachGesture {
                            val down = awaitFirstDown(false); val speed = VelocityTracker(); speed.addPosition(down.uptimeMillis, down.position); var sum = 0f
                            val moved = awaitHorizontalTouchSlopOrCancellation(down.id) { change, over -> change.consume(); sum = over }
                            if (moved == null || leaving) return@awaitEachGesture
                            scope.launch { x.snapTo(sum) }
                            val ended = horizontalDrag(moved.id) { change -> sum += change.positionChange().x; speed.addPosition(change.uptimeMillis, change.position); change.consume(); if (!leaving) { val to = sum; scope.launch { x.snapTo(to) } } }
                            val fling = speed.calculateVelocity().x
                            if (ended && !leaving && (abs(sum) > reach || abs(fling) > reach * 9 && fling * sum > 0)) onForget(if (sum > 0) 1f else -1f) else scope.launch { x.animateTo(0f, tween(220)) }
                        }
                    }
                    .press(scale = 1f) { onTap() }
                    .semantics { contentDescription = if (run.shown) "${card.title}，${text(book, card, list)}" else card.title; customActions = listOf(CustomAccessibilityAction("忘了") { forget(1f); true }) }, Alignment.Center) {
                    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 30.dp), Arrangement.spacedBy(26.dp), Alignment.CenterHorizontally) {
                        Serif(card.title, if (card.title.length > 24) 26f else if (card.title.length > 13) 34f else 46f, 600, leading = 1.15f, align = TextAlign.Center)
                        Song(text(book, card, list), 21f, Modifier.alpha(if (run.shown) 1f else 0f), leading = 1.5f, align = TextAlign.Center)
                    }
                }
            }
            Row(Modifier.padding(bottom = LocalRoom.current.bottom + 14.dp), Arrangement.spacedBy(8.dp)) {
                RoundButton(Icons.undo, "撤回", faint = before == null) { before?.let { Haptic.tap(); set(it); before = null; turn++ } }
                RoundButton(Icons.speaker, "朗读") { Haptic.tap(); shelf.speak(card.spoken) }
                RoundButton(Icons.book, "打开词条") { shelf.go(Route.Word(card.index, null, false)) }
            }
        }
    }
    if (resetting) Ask("重置进度，从头再来？", yes = "重置", onClose = { resetting = false }) { restart() }
}
private fun text(book: Lexicon, card: Card, list: DrillList) = if (list.sheet || card.id.startsWith("~")) card.meaning else book.entries[card.index].brief
