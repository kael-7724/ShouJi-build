package cidian.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import cidian.core.Bit
import cidian.core.Card
import cidian.core.Deck
import cidian.core.Lexicon
import cidian.core.Pick
import cidian.core.Reading
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** The word sheet: words on one side, meanings on the other, a hundred at a time. Two columns of them on a wide window. */
@Composable
fun StudyScreen(shelf: Shelf, book: Lexicon) {
    val deck = shelf.deck; val room = LocalRoom.current; val cover = shelf.cover("study")
    val page = shelf.page.coerceAtMost(maxOf(0, deck.pages - 1))
    /** Grows with every shuffle or change of batch, so the sheet is laid out anew. */
    var turn by rememberSaveable { mutableIntStateOf(0) }
    var picking by rememberSaveable { mutableStateOf(false) }; var menu by remember { mutableStateOf(false) }; var clearing by remember { mutableStateOf(false) }
    // The forgotten list is taken once when it opens: unmarking a word leaves it in place until then.
    val weak = remember(page, turn) { deck.weak }
    val ids = if (page < 0) weak.filter { it in shelf.owned } else remember(deck.cards, page) { deck.page(page) }
    val rows = remember(ids, deck.picks) { ids.mapNotNull { book.card(it, deck.picks[it]) } }
    val name = "study.$page"; val peeks = cover.page("study"); val wordRight = shelf.right("word"); val markRight = shelf.right("mark")
    // Every batch opens where it was last left; a tap on the one already open goes back to its top.
    fun show(index: Int) { Haptic.tap(); if (index == page) shelf.places = shelf.places.left(name, null); shelf.page = index; turn++ }
    BackHandler(picking) { picking = false }

    Box(Modifier.fillMaxSize().imePadding()) {
        Column(Modifier.fillMaxSize()) {
            key(page, turn, room.wide) {
                val state = rememberLazyGridState(remember { rows.indexOfFirst { it.id == shelf.places.rows[name] }.coerceAtLeast(0) })
                val top by remember { derivedStateOf { state.firstVisibleItemIndex } }
                LaunchedEffect(rows) { snapshotFlow { state.firstVisibleItemIndex }.collect { at -> rows.getOrNull(at)?.let { shelf.places = shelf.places.left(name, it.id) } } }
                TopBar(if (page < 0) "忘了的词" else Deck.name(page), if (rows.isEmpty()) null else "${minOf(top + 1, rows.size)} / ${rows.size}", shelf::back, "位置") {
                    IconButton(Icons.plus, "添加单词") { shelf.go(Route.Import) }
                    Box { IconButton(Icons.more, "更多") { menu = true }; Menu(menu, { menu = false }, listOf(Triple(Icons.swap, if (wordRight) "单词放左边" else "单词放右边") { shelf.right("word", !wordRight) }, Triple(Icons.circle, if (markRight) "标记放左边" else "标记放右边") { shelf.right("mark", !markRight) }, Triple(Icons.copy, "复制这些单词") { shelf.copy(rows.joinToString("\n") { it.title }) }, Triple(Icons.trash, "清空忘记标记") { if (deck.forgotten.isNotEmpty()) clearing = true })) }
                }
                if (deck.cards.isNotEmpty()) Strip(deck, page, ::show)
                if (rows.isEmpty()) Nothing(if (page < 0) Icons.check else Icons.pencil, if (page < 0) "没有忘了的词" else "还没有单词")
                else LazyVerticalGrid(GridCells.Fixed(if (room.wide) 2 else 1), Modifier.fillMaxSize(), state, PaddingValues(horizontal = if (room.wide) 14.dp else 0.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    items(rows, { it.id }) { card ->
                        Box(contentAlignment = Alignment.TopCenter, modifier = Modifier.fillMaxWidth()) {
                            if (picking) PickRow(shelf, card, book.bits(card.id))
                            else SheetRow(shelf, card, card.id in deck.forgotten, cover == Cover.english && !shelf.peeks(card.id, peeks), cover == Cover.chinese && !shelf.peeks(card.id, peeks), wordRight, markRight, { Haptic.tap(); shelf.change { it.mark(card.id) } },
                                { if (cover == Cover.none) shelf.go(Route.Word(card.index, null, false)) else { Haptic.tick(); shelf.places = shelf.places.flip(card.id, peeks) } }, { shelf.go(Route.Word(card.index, null, false)) }, { picking = true })
                        }
                    }
                    item(span = { GridItemSpan(maxLineSpan) }) {
                        Box(Modifier.fillMaxWidth().padding(top = 24.dp, bottom = room.bottom + 96.dp), Alignment.Center) { if (page >= 0 && page + 1 < deck.pages) LineButton(Deck.name(page + 1), icon = Icons.go, height = 44.dp) { show(page + 1) } }
                    }
                }
            }
        }
        if (rows.isNotEmpty()) Row(Modifier.align(Alignment.BottomCenter).padding(bottom = room.bottom + 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            if (picking) Row(Modifier.height(50.dp).press { Haptic.tap(); picking = false }.floating(CircleShape).padding(horizontal = 22.dp).semantics { contentDescription = "选好了" }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icons.check, 18.dp); Txt("选好了", size = 15f, weight = 500) }
            else {
                RoundButton(Icons.choose, "选意思") { Haptic.tap(); picking = true }
                CoverBar(cover, sheet = true, flipped = wordRight) { shelf.places = shelf.places.cover(peeks, rows.map { it.id }); shelf.cover("study", it) }
                RoundButton(Icons.shuffle, "打乱全部单词") { Haptic.done(); shelf.places = shelf.places.clear("study."); shelf.change { it.shuffled() }; turn++ }
                RoundButton(Icons.cards, "卡片") { Haptic.tap(); shelf.go(Route.Cards(DrillList(name, rows.map { it.id }, true))) }
            }
        }
    }
    if (clearing) Ask("清空全部 ${deck.forgotten.size} 个忘记标记？", yes = "清空", onClose = { clearing = false }) { shelf.change { it.copy(forgotten = emptySet()) }; if (page < 0) show(0) }
}

@Composable
private fun Strip(deck: Deck, page: Int, show: (Int) -> Unit) {
    val scroll = rememberScrollState(); val step = px(53.dp)
    LaunchedEffect(page) { scroll.animateScrollTo(maxOf(0, ((page - 2) * step).toInt())) }
    Row(Modifier.fillMaxWidth().horizontalScroll(scroll).padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.spacedBy(7.dp)) {
        for (i in -1 until deck.pages) {
            val on = page == i; val ink = if (on) Ink.paper else Ink.text
            Row(Modifier.height(36.dp).widthIn(min = 46.dp).press { show(i) }.background(if (on) Ink.text else Ink.tile, CircleShape).padding(horizontal = 14.dp).semantics { selected = on; contentDescription = if (i < 0) "忘了的词，${deck.forgotten.size} 个" else Deck.name(i) }, Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                if (i < 0) { Box(Modifier.size(9.dp).background(ink, CircleShape)); Txt("忘了 ${deck.forgotten.size}", size = 14f, weight = 500, color = ink) } else Serif("${i + 1}", 18f, 600, color = ink)
            }
        }
    }
}

@Composable
private fun SheetRow(shelf: Shelf, card: Card, forgotten: Boolean, hideWord: Boolean, hideMeaning: Boolean, wordRight: Boolean, markRight: Boolean, mark: () -> Unit, tap: () -> Unit, open: () -> Unit, pick: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    Column(Modifier.widthIn(max = 720.dp)) {
        Rule(Modifier.padding(horizontal = 16.dp))
        Row(Modifier.height(IntrinsicSize.Min).heightIn(min = 55.dp), verticalAlignment = Alignment.CenterVertically) {
            val circle = @Composable { Box(Modifier.width(48.dp).fillMaxHeight().press(onClick = mark, scale = 0.85f).semantics { contentDescription = (if (forgotten) "取消标记 " else "标记忘了 ") + card.title }, Alignment.Center) { Box(Modifier.size(19.dp).then(if (forgotten) Modifier.background(Ink.text, CircleShape) else Modifier.border(1.3.dp, Ink.soft.copy(alpha = 0.75f), CircleShape))) } }
            if (!markRight) circle()
            Row(Modifier.weight(1f).press(onHold = { menu = true }, onClick = tap).padding(top = 10.dp, bottom = 10.dp, start = if (markRight) 16.dp else 0.dp, end = if (markRight) 0.dp else 16.dp).semantics { contentDescription = if (hideWord) "单词盖住了，${card.meaning}" else if (hideMeaning) "${card.title}，意思盖住了" else "${card.title}，${card.meaning}" }, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                val word = @Composable { Box(Modifier.weight(0.4f).heightIn(min = 30.dp).covered(hideWord), Alignment.CenterStart) { Serif(card.title, if (card.title.length > 15) 16f else 20f, 600, lines = 2, leading = 1.15f) } }
                val meaning = @Composable { Box(Modifier.weight(0.6f).heightIn(min = 30.dp).covered(hideMeaning), Alignment.CenterStart) { Song(card.meaning, 15f, lines = 3, leading = 1.4f) } }
                if (wordRight) { meaning(); word() } else { word(); meaning() }
                Menu(menu, { menu = false }, listOf(Triple(Icons.speaker, "朗读") { shelf.speak(card.spoken) }, Triple(Icons.book, "打开词条", open), Triple(Icons.choose, "选意思", pick), Triple(Icons.trash, "移出单词表") { shelf.change { it.remove(card.id) } }))
            }
            if (markRight) circle()
        }
    }
}

/** A word with every meaning as something to tap, and room for the user's own. */
@Composable
private fun PickRow(shelf: Shelf, card: Card, bits: List<Bit>) {
    val pick = shelf.deck.picks[card.id] ?: Pick(); var writing by remember { mutableStateOf(false) }; var draft by remember { mutableStateOf("") }; val focus = remember { FocusRequester() }
    /** The user's own meaning being changed; null while writing a new one. */
    var old by remember { mutableStateOf<String?>(null) }
    fun keep() { if (writing) { writing = false; shelf.change { it.write(draft, card.id, old) } } }
    fun write(word: String?) { keep(); old = word; draft = word.orEmpty(); writing = true }
    DisposableEffect(Unit) { onDispose { keep() } }
    Column(Modifier.widthIn(max = 720.dp)) {
        Rule(Modifier.padding(horizontal = 20.dp))
        Column(Modifier.padding(horizontal = 20.dp, vertical = 14.dp), Arrangement.spacedBy(10.dp)) {
            Row(Modifier.fillMaxWidth().heightIn(min = 34.dp).press { keep(); shelf.go(Route.Word(card.index, null, false)) }.semantics { contentDescription = "${card.title}，打开词条" }, Arrangement.spacedBy(5.dp), Alignment.CenterVertically) { Serif(card.title, 21f, 600, Modifier.weight(1f, false)); Glyph(Icons.chevron, 16.dp, Ink.soft) }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalArrangement = Arrangement.spacedBy(7.dp), itemVerticalAlignment = Alignment.CenterVertically) {
                bits.forEachIndexed { i, bit ->
                    if (bit.part.isNotEmpty() && (i == 0 || bits[i - 1].part != bit.part)) Serif(bit.part, 16f, 400, Modifier.padding(start = if (i == 0) 0.dp else 5.dp), Ink.soft, 1)
                    PickChip(bit.text, "${card.title} ${bit.text}", bit.id in pick.bits) { Haptic.tap(); shelf.change { it.toggle(bit.id, card.id) } }
                }
                for (word in pick.words) PickChip(word, "${card.title} $word", true) { write(word) }
                Box(Modifier.height(36.dp).width(46.dp).press { write(null) }.border(1.dp, Ink.line, CircleShape).semantics { contentDescription = "自己写 ${card.title}" }, Alignment.Center) { Glyph(Icons.pencil, 16.dp) }
            }
            if (writing) androidx.compose.runtime.key(old) {
                var had by remember { mutableStateOf(false) }; LaunchedEffect(Unit) { focus.requestFocus() }
                Field(draft, { draft = it }, "自己写意思", Modifier.fillMaxWidth().focusRequester(focus).onFocusChanged { if (it.isFocused) had = true else if (had) keep() }, KeyboardOptions(imeAction = ImeAction.Done), KeyboardActions(onDone = { keep() }), text = style(16f, font = Face.song), trailing = { IconButton(Icons.check, "写好了", size = 38.dp) { keep() } })
            }
        }
    }
}
@Composable private fun PickChip(text: String, label: String, on: Boolean, onClick: () -> Unit) = Box(Modifier.heightIn(min = 36.dp).press(onClick = onClick).background(if (on) Ink.text else Ink.tile, RoundedCornerShape(18.dp)).padding(horizontal = 13.dp, vertical = 5.dp).semantics { selected = on; contentDescription = label }, Alignment.Center) { Song(text, 16f, color = if (on) Ink.paper else Ink.text, leading = 1.35f) }

/** Paste anything; the words the dictionary knows can go onto the sheet. */
@Composable
fun ImportScreen(shelf: Shelf, book: Lexicon) {
    var text by rememberSaveable { mutableStateOf("") }; var reading by remember { mutableStateOf(Reading()) }; var chosen by remember { mutableStateOf(emptySet<String>()) }; val room = LocalRoom.current
    LaunchedEffect(text) { delay(200); val found = withContext(Dispatchers.Default) { book.read(text) }; reading = found; chosen = found.found.filter { !it.minor && it.id !in shelf.owned }.map { it.id }.toSet() }
    val fresh = reading.found.filter { it.id !in shelf.owned }; val old = reading.found.size - fresh.size
    Column(Modifier.fillMaxSize().imePadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        TopBar("添加单词", null, shelf::back)
        LazyColumn(Modifier.weight(1f).widthIn(max = 720.dp).fillMaxWidth(), contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 8.dp, bottom = 24.dp)) {
            item {
                Box(Modifier.fillMaxWidth().background(Ink.tile, RoundedCornerShape(15.dp)).padding(horizontal = 14.dp)) { Field(text, { text = it }, "粘贴单词或一段文字", Modifier.fillMaxWidth().heightIn(max = 190.dp), KeyboardOptions(KeyboardCapitalization.None, autoCorrectEnabled = false), single = false, minHeight = 150.dp, bare = true) }
                Row(Modifier.padding(vertical = 14.dp), Arrangement.spacedBy(10.dp)) { LineButton("粘贴", icon = Icons.paste, filled = true) { text = shelf.pasted() }; if (text.isNotEmpty()) LineButton("清空") { text = "" } }
            }
            if (fresh.isNotEmpty()) item { Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { Txt("认出 ${fresh.size} 个新词", size = 13f, color = Ink.soft); val all = chosen.size == fresh.size; Box(Modifier.height(40.dp).press { Haptic.tap(); chosen = if (all) emptySet() else fresh.map { it.id }.toSet() }.padding(horizontal = 6.dp), Alignment.Center) { Txt(if (all) "全不选" else "全选", size = 14f, weight = 500) } } }
            items(fresh, { it.id }) { item ->
                val on = item.id in chosen; val card = remember(item.id) { book.card(item.id) } ?: return@items
                Column { Row(Modifier.fillMaxWidth().press { Haptic.tap(); chosen = if (on) chosen - item.id else chosen + item.id }.padding(vertical = 10.dp).semantics { selected = on; contentDescription = card.title }, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                    Box(Modifier.size(21.dp).then(if (on) Modifier.background(Ink.text, CircleShape) else Modifier.border(1.3.dp, Ink.soft, CircleShape)), Alignment.Center) { if (on) Glyph(Icons.check, 13.dp, Ink.paper) }
                    Serif(card.title, 18f, 600, lines = 1); Song(if (item.id.startsWith("~")) card.meaning else book.recall(book.entries[card.index], true), 13f, Modifier.weight(1f), Ink.soft, 1, 1.4f)
                }; Rule() }
            }
            if (text.isNotBlank()) item { Column(Modifier.padding(top = 18.dp), Arrangement.spacedBy(10.dp)) {
                if (old > 0) Txt("$old 个已经在单词表里", size = 13f, color = Ink.soft)
                if (reading.unknown.isNotEmpty()) Txt("词典里没有 ${reading.unknown.size} 个：${reading.unknown.take(200).joinToString("、")}", size = 13f, color = Ink.soft, leading = 1.6f)
            } }
        }
        SolidButton("添加 ${chosen.size} 个", Modifier.widthIn(max = 720.dp).fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 8.dp, bottom = 10.dp + room.bottom), chosen.isNotEmpty()) { val more = fresh.map { it.id }.filter(chosen::contains); shelf.change { it.add(more) }; Haptic.done(); shelf.notice = "加了 ${more.size} 个"; shelf.back() }
    }
}
