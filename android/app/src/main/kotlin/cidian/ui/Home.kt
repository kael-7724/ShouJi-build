package cidian.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import cidian.core.Entry
import cidian.core.Hit
import cidian.core.Kind
import cidian.core.Lexicon
import cidian.core.Part
import cidian.core.Sense
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable
fun Home(shelf: Shelf, book: Lexicon) {
    var query by rememberSaveable { mutableStateOf("") }; var hits by remember { mutableStateOf<List<Hit>?>(null) }
    val focus = LocalFocusManager.current; val room = LocalRoom.current; val searching = query.isNotBlank()
    // On a wide window the word shows beside the results.
    var picked by rememberSaveable { mutableIntStateOf(-1) }
    LaunchedEffect(query) { hits = withContext(Dispatchers.Default) { book.search(query) }; picked = -1 }
    BackHandler(searching && shelf.path.size == 1) { query = ""; focus.clearFocus() }
    fun open(index: Int) { focus.clearFocus(); if (room.wide) { picked = index; shelf.remember(book.entries[index].word) } else shelf.go(Route.Word(index, null)) }
    Column(Modifier.fillMaxSize().padding(top = room.top).imePadding()) {
        val field: @Composable (Modifier) -> Unit = { modifier ->
            Box(modifier.background(Ink.tile, CircleShape).padding(horizontal = 16.dp)) {
                Field(query, { query = it }, "单词、词组或中文", Modifier.fillMaxWidth(), KeyboardOptions(KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Search), KeyboardActions(onSearch = { hits?.firstOrNull()?.takeIf { it.kind == Hit.Type.exact || it.kind == Hit.Type.form }?.let { open(it.index) } ?: focus.clearFocus() }), bare = true, icon = Icons.search, trailing = { if (query.isNotEmpty()) IconButton(Icons.close, "清除", size = 36.dp, glyph = 17.dp) { query = "" } })
            }
        }
        if (room.wide) Row(Modifier.fillMaxWidth().padding(start = 28.dp, end = 28.dp, top = 18.dp, bottom = 12.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) { Txt("词典", size = 32f, font = Face.headline(32f)); Row(verticalAlignment = Alignment.CenterVertically) { field(Modifier.width(380.dp)); AccountButton(shelf, Modifier.padding(start = 8.dp)) } }
        else Column(Modifier.padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 10.dp)) { Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { Txt("词典", size = 32f, font = Face.headline(32f)); AccountButton(shelf) }; field(Modifier.padding(top = 10.dp).fillMaxWidth()) }
        if (!searching) Front(shelf, book) else Row(Modifier.fillMaxSize()) {
            Results(book, hits, picked, Modifier.weight(if (room.wide) 0.42f else 1f), ::open)
            if (room.wide) { Box(Modifier.fillMaxHeight().width(0.7.dp).background(Ink.line)); Box(Modifier.weight(0.58f)) { val at = if (picked >= 0) picked else hits?.firstOrNull()?.index; if (at != null) WordPane(shelf, book, listOf(at), at, null) {} } }
        }
    }
}

@Composable
private fun Front(shelf: Shelf, book: Lexicon) {
    val room = LocalRoom.current; val side = if (room.wide) 28.dp else 20.dp; val families = shelf.shown > 1; val cover = shelf.cover("family"); var peeked by remember(shelf.shown) { mutableStateOf(emptySet<Int>()) }
    LazyVerticalGrid(GridCells.Adaptive(if (families) 156.dp else 104.dp), Modifier.fillMaxSize(), contentPadding = PaddingValues(side, 8.dp, side, room.bottom + 36.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        item(span = { GridItemSpan(maxLineSpan) }, key = "study") {
            val deck = shelf.deck
            Row(Modifier.padding(bottom = 18.dp).fillMaxWidth().press { shelf.go(Route.Study) }.background(Ink.text, RoundedCornerShape(18.dp)).padding(horizontal = 18.dp, vertical = 16.dp).semantics { contentDescription = "背单词" }, verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), Arrangement.spacedBy(5.dp)) { Song("背单词", 22f, color = Ink.paper, leading = 1.3f); Txt(if (deck.cards.isEmpty()) "还没有单词" else "${deck.cards.size} 词 · ${deck.pages} 批" + if (deck.forgotten.isEmpty()) "" else " · 忘了 ${deck.forgotten.size}", size = 13f, color = Ink.paper.copy(alpha = 0.7f)) }
                Glyph(Icons.chevron, 20.dp, Ink.paper)
            }
        }
        val recent = shelf.recent.mapNotNull { book.index(it)?.let { i -> it to i } }
        if (recent.isNotEmpty()) item(span = { GridItemSpan(maxLineSpan) }, key = "recent") {
            Column(Modifier.padding(bottom = 18.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) { Txt("最近查过", Modifier.weight(1f), size = 13f, color = Ink.soft); IconButton(Icons.close, "清空最近查过", size = 36.dp, glyph = 15.dp, color = Ink.soft) { shelf.forgetAll() } }
                FlowRow(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Arrangement.spacedBy(8.dp)) { for ((word, index) in recent) Box(Modifier.height(36.dp).press { shelf.go(Route.Word(index, null)) }.background(Ink.tile, CircleShape).padding(horizontal = 14.dp), Alignment.Center) { Serif(word, 17f, 500, lines = 1) } }
            }
        }
        item(span = { GridItemSpan(maxLineSpan) }, key = "tabs") {
            Row(Modifier.padding(bottom = 6.dp), Arrangement.spacedBy(20.dp)) {
                (Part.BOOKS + Kind.entries.map { it.title }).forEachIndexed { i, name ->
                    val on = shelf.shown == i
                    Column(Modifier.press { Haptic.tap(); shelf.shown = i }.semantics { selected = on }.width(androidx.compose.foundation.layout.IntrinsicSize.Max)) { Song(name, 19f, Modifier.padding(vertical = 5.dp), if (on) Ink.text else Ink.soft.copy(alpha = 0.7f), 1, 1.3f); Box(Modifier.fillMaxWidth().height(2.dp).background(if (on) Ink.text else androidx.compose.ui.graphics.Color.Transparent, CircleShape)) }
                }
            }
        }
        if (families) item(span = { GridItemSpan(maxLineSpan) }, key = "cover") { CoverSwitch(cover, Modifier.padding(bottom = 4.dp)) { peeked = emptySet(); shelf.cover("family", it) } }
        if (!families) items(book.units.filter { it.b == shelf.shown }, { "u${it.id}" }) { unit ->
            Tile("${unit.book} Unit ${unit.n}，${unit.w.size} 词", { shelf.go(Route.Listing(Source.Unit(unit.id))) }) { Serif("${unit.n}", 26f, 600); Txt("${unit.w.size} 词", size = 12f, color = Ink.soft) }
        } else items(book.families.filter { it.kind.ordinal == shelf.shown - 2 }, { "f${it.id}" }) { family ->
            val hidden = cover != Cover.none && family.id !in peeked
            Tile(if (!hidden) "${family.form}，${family.meaning}，${family.words.size} 词" else if (cover == Cover.english) "英文盖住了，${family.meaning}" else "${family.form}，中文盖住了", { if (hidden) { Haptic.tick(); peeked = peeked + family.id } else shelf.go(Route.Listing(Source.Family(family.id))) }) {
                Serif(family.brief, if (family.brief.length > 17) 16f else 19f, 600, Modifier.covered(hidden && cover == Cover.english), lines = 1)
                Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp)) { Txt(family.meaning, Modifier.weight(1f).covered(hidden && cover == Cover.chinese), size = 12f, color = Ink.soft, lines = 1); Txt("${family.words.size}", size = 12f, color = Ink.soft) }
            }
        }
    }
}
@Composable private fun Tile(label: String, onClick: () -> Unit, content: @Composable () -> Unit) = Column(Modifier.fillMaxWidth().heightIn(min = 64.dp).press(onClick = onClick).background(Ink.tile, RoundedCornerShape(15.dp)).padding(horizontal = 14.dp, vertical = 11.dp).semantics { contentDescription = label }, Arrangement.spacedBy(2.dp, Alignment.CenterVertically)) { content() }

@Composable
private fun Results(book: Lexicon, hits: List<Hit>?, picked: Int, modifier: Modifier, open: (Int) -> Unit) {
    val room = LocalRoom.current; val state = rememberLazyListState(); LaunchedEffect(hits) { state.scrollToItem(0) }
    if (hits == null) return
    if (hits.isEmpty()) { Box(modifier) { Nothing(Icons.search, "没有找到") }; return }
    LazyColumn(modifier.fillMaxSize(), state, PaddingValues(bottom = room.bottom + 30.dp)) {
        if (hits[0].kind == Hit.Type.near) item { Txt("没有这个词，你要找的可能是", Modifier.padding(horizontal = 20.dp, vertical = 8.dp), size = 13f, color = Ink.soft) }
        items(hits, { it.index }) { hit -> Column((if (picked == hit.index) Modifier.background(Ink.tile) else Modifier).padding(horizontal = 20.dp)) { Box(Modifier.press { open(hit.index) }) { WordRow(book.entries[hit.index], sense = hit.sense) }; Rule() } }
    }
}

@Composable
fun WordRow(entry: Entry, modifier: Modifier = Modifier, sense: Sense? = null, hideEnglish: Boolean = false, hideChinese: Boolean = false) =
    Row(modifier.fillMaxWidth().padding(vertical = 11.dp), Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Serif(entry.word, 20f, 600, (if (hideEnglish) Modifier.widthIn(min = 130.dp) else Modifier).covered(hideEnglish), lines = 1)
            Song(if (sense == null) entry.brief else (sense.phrase?.let { "$it  " } ?: if (sense.part.isEmpty()) "" else sense.part + " ") + sense.shown, 14f, (if (hideChinese) Modifier.fillMaxWidth() else Modifier).covered(hideChinese), Ink.soft, 1, 1.4f)
        }
        Txt(entry.amount, Modifier.padding(top = 6.dp), size = 13f, color = Ink.soft)
    }
