package cidian.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.unit.dp
import cidian.core.Core
import cidian.core.Entry
import cidian.core.Lexicon
import cidian.core.Listing
import cidian.core.Part
import cidian.core.Sense

/** A unit of the list, or the words of one root. On a wide window the word stands beside it. */
@Composable
fun ListScreen(shelf: Shelf, book: Lexicon, source: Source) {
    val room = LocalRoom.current; val words = remember(source) { source.words(book) }
    var picked by rememberSaveable { mutableIntStateOf(words.firstOrNull() ?: 0) }
    if (!room.wide) WordList(shelf, book, source, words, null) { shelf.go(Route.Word(it, source)) }
    else Row(Modifier.fillMaxSize()) {
        Box(Modifier.weight(0.42f)) { WordList(shelf, book, source, words, picked) { picked = it } }
        Box(Modifier.fillMaxHeight().width(0.7.dp).background(Ink.line))
        Box(Modifier.weight(0.58f)) { WordPane(shelf, book, words, picked, null) { picked = it } }
    }
}

@Composable
private fun WordList(shelf: Shelf, book: Lexicon, source: Source, words: List<Int>, picked: Int?, open: (Int) -> Unit) {
    val cover = shelf.cover("list"); val page = remember(source) { source.name(book) }; var asking by remember { mutableStateOf(false) }
    val fresh = words.map { book.entries[it].word }.filter { it !in shelf.owned }; val state = rememberLazyListState(remember(source) { words.indexOfFirst { book.entries[it].word == shelf.places.rows[page] }.coerceAtLeast(0) })
    LaunchedEffect(state) { snapshotFlow { state.firstVisibleItemIndex }.collect { at -> words.getOrNull(at)?.let { shelf.places = shelf.places.left(page, book.entries[it].word) } } }
    LaunchedEffect(picked) { val at = words.indexOf(picked); if (at >= 0 && state.layoutInfo.visibleItemsInfo.let { v -> v.isNotEmpty() && v.none { it.index == at } }) state.animateScrollToItem(maxOf(0, at - 2)) }
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            val (name, note) = when (source) { is Source.Unit -> book.unit(source.id)!!.let { "${it.book} Unit ${it.n}" to null }; is Source.Family -> book.families[source.id].let { it.form to it.meaning } }
            TopBar(name, note, shelf::back) { Box(Modifier.height(44.dp).press(fresh.isNotEmpty()) { asking = true }.padding(horizontal = 14.dp), Alignment.Center) { Txt("全部添加", size = 15f, color = if (fresh.isEmpty()) Ink.soft.copy(alpha = 0.5f) else Ink.text) } }
            LazyColumn(Modifier.fillMaxSize(), state, PaddingValues(bottom = LocalRoom.current.bottom + 84.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                items(words, { it }) { index ->
                    val hidden = cover != Cover.none && !shelf.peeks(book.entries[index].word, cover.page(page)); val entry = book.entries[index]; var menu by remember { mutableStateOf(false) }
                    Column(Modifier.widthIn(max = 720.dp).then(if (picked == index) Modifier.background(Ink.tile) else Modifier).padding(start = 20.dp, end = 6.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.weight(1f).press(onHold = { menu = true }) { if (cover == Cover.none) open(index) else { Haptic.tick(); shelf.places = shelf.places.flip(entry.word, cover.page(page)); if (picked != null) open(index) } }) {
                                WordRow(entry, hideEnglish = hidden && cover == Cover.english, hideChinese = hidden && cover == Cover.chinese)
                                Menu(menu, { menu = false }, listOf(Triple(Icons.book, "打开词条") { open(index) }, Triple(Icons.speaker, "朗读") { shelf.speak(entry.spoken) }))
                            }
                            AddButton(shelf, entry.word)
                        }
                        Rule()
                    }
                }
            }
        }
        Row(Modifier.align(Alignment.BottomCenter).padding(bottom = LocalRoom.current.bottom + 14.dp), Arrangement.spacedBy(8.dp)) {
            CoverBar(cover) { shelf.places = shelf.places.cover(cover.page(page)); shelf.cover("list", it) }
            RoundButton(Icons.cards, "卡片") { Haptic.tap(); shelf.go(Route.Cards(DrillList(page, words.map { book.entries[it].word }, false))) }
        }
    }
    if (asking) Ask("把这里的 ${fresh.size} 个词都加进单词表？", null, "添加 ${fresh.size} 个", { asking = false }) { shelf.change { it.add(fresh) }; Haptic.done() }
}

@Composable
fun WordScreen(shelf: Shelf, book: Lexicon, route: Route.Word) {
    LaunchedEffect(route) { if (route.from == null && route.lookup) shelf.remember(book.entries[route.index].word) }
    WordPane(shelf, book, route.from?.words(book) ?: listOf(route.index), route.index, shelf::back) {}
}

/** One word, or a list's words side by side to swipe through. */
@Composable
fun WordPane(shelf: Shelf, book: Lexicon, words: List<Int>, current: Int, onBack: (() -> Unit)?, onChange: (Int) -> Unit) {
    val pager = rememberPagerState(maxOf(0, words.indexOf(current))) { words.size }; val cover = shelf.cover("word")
    LaunchedEffect(current, words) { val at = words.indexOf(current); if (at >= 0 && at != pager.currentPage) pager.scrollToPage(at) }
    LaunchedEffect(pager.settledPage) { words.getOrNull(pager.settledPage)?.let { if (it != current && pager.settledPage != words.indexOf(current)) onChange(it) } }
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            val at = pager.currentPage.coerceIn(words.indices)
            TopBar("", if (words.size > 1) "${at + 1} / ${words.size}" else null, onBack, "第几个") { AddButton(shelf, book.entries[words[at]].word) }
            HorizontalPager(pager, Modifier.fillMaxSize(), key = { words[it] }) { WordPage(shelf, book, words[it], cover) }
        }
        CoverBar(cover, Modifier.align(Alignment.BottomCenter).padding(bottom = LocalRoom.current.bottom + 14.dp)) { shelf.cover("word", it) }
    }
}

@Composable
private fun WordPage(shelf: Shelf, book: Lexicon, index: Int, cover: Cover) {
    val entry = book.entries[index]; val parts = remember(index) { book.parts(index) }
    // Rows uncovered with a tap: -1 is the headline, -2 the core meanings, the rest are meanings.
    var peeked by remember(cover) { mutableStateOf(emptySet<Int>()) }
    val hides = { kind: Cover, row: Int -> cover == kind && row !in peeked }
    val peek = { row: Int -> if (cover != Cover.none) { Haptic.tick(); peeked = if (row in peeked) peeked - row else peeked + row } }
    val column = Modifier.widthIn(max = 720.dp).fillMaxWidth().padding(horizontal = 22.dp)
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(top = 6.dp, bottom = LocalRoom.current.bottom + 96.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        item { Row(column.padding(bottom = 22.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { Serif(entry.word, if (entry.word.length > 16) 30f else 40f, 600, Modifier.press(cover != Cover.none, scale = 1f) { peek(-1) }.covered(hides(Cover.english, -1)), leading = 1.15f) }
            RoundButton(Icons.speaker, "朗读") { Haptic.tap(); shelf.speak(entry.spoken) }
        } }
        item { CoreBox(entry, shelf.cores[entry.word].orEmpty(), hides(Cover.chinese, -2), column.press(cover != Cover.none, scale = 1f) { peek(-2) }) }
        var start = 0
        for (listing in entry.g) { listing(shelf, entry, listing, start, column, hides, peek); start += listing.s.size }
        if (parts.isNotEmpty()) item { Column(column.padding(top = 32.dp), Arrangement.spacedBy(14.dp)) {
            Caption("词根词缀")
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { for (part in parts) Row(Modifier.height(36.dp).press { shelf.go(Route.Listing(Source.Family(part.id))) }.background(Ink.tile, CircleShape).padding(horizontal = 13.dp).semantics { contentDescription = "${part.form}，${part.meaning}" }, Arrangement.spacedBy(7.dp), Alignment.CenterVertically) { Serif(part.short(entry.spoken), 17f, 600, lines = 1); Txt(part.meaning, size = 12f, color = Ink.soft, lines = 1) } }
        } }
    }
}

@Composable
private fun CoreBox(entry: Entry, cores: List<Core>, hidden: Boolean, modifier: Modifier) = Column(modifier.background(Ink.tile, RoundedCornerShape(18.dp)).padding(horizontal = 16.dp, vertical = 14.dp).semantics { contentDescription = "核心义" }, Arrangement.spacedBy(12.dp)) {
    for (core in cores) Column(Modifier.covered(hidden), Arrangement.spacedBy(2.dp)) {
        Song(core.t, 21f, leading = 1.35f); val branches = entry.branches(core)
        if (branches.isNotEmpty()) Song(branches, 14f, color = Ink.soft, leading = 1.5f)
    }
}

private fun LazyListScope.listing(shelf: Shelf, entry: Entry, listing: Listing, start: Int, column: Modifier, hides: (Cover, Int) -> Boolean, peek: (Int) -> Unit) {
    val all = listing.s.withIndex().toList(); val meanings = all.filter { it.value.phrase == null }; val phrases = all.filter { it.value.phrase != null }
    item { Column(column.padding(top = 28.dp, bottom = 4.dp), Arrangement.spacedBy(8.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), itemVerticalAlignment = Alignment.CenterVertically) {
            for ((b, n) in listing.u) Chip("${Part.BOOKS[b]} Unit $n") { shelf.go(Route.Listing(Source.Unit(b * 100 + n))) }
            Txt((if (listing.isUnseen) "真题未考" else "真题 ${listing.countText} 次") + if (listing.isAdded) " · 补充释义" else "", Modifier.padding(start = 4.dp), size = 13f, color = Ink.soft)
        }
    } }
    itemsIndexed(meanings) { _, s -> Meaning(shelf, entry, listing, s.value, start + s.index, column, hides, peek) }
    if (phrases.isNotEmpty() && meanings.isNotEmpty()) item { Box(column.padding(top = 26.dp)) { Caption("词组") } }
    itemsIndexed(phrases) { _, s -> Meaning(shelf, entry, listing, s.value, start + s.index, column, hides, peek) }
}

/** Meanings the list prints in bold stay in full ink, the rare ones step back. */
@Composable
private fun Meaning(shelf: Shelf, entry: Entry, listing: Listing, sense: Sense, number: Int, column: Modifier, hides: (Cover, Int) -> Boolean, peek: (Int) -> Unit) {
    val ink = if (sense.isKey || listing.isUnseen) Ink.text else Ink.soft; val noEnglish = hides(Cover.english, number); val noChinese = hides(Cover.chinese, number)
    val sample = shelf.samples[entry.word]?.getOrNull(number); var menu by remember { mutableStateOf(false) }; val indent = if (sense.phrase == null) 44.dp else 0.dp
    Column(column.press(scale = 1f, onHold = { menu = sample != null }) { peek(number) }.padding(top = 20.dp), Arrangement.spacedBy(10.dp)) {
        Row {
            if (sense.phrase == null) Serif(sense.part, 16f, 400, Modifier.padding(top = 5.dp).width(44.dp), Ink.soft, 1)
            Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                sense.phrase?.let { Serif((if (sense.part.isEmpty()) "" else sense.part + " ") + it, 20f, 600, Modifier.covered(noEnglish), ink) }
                Column(Modifier.then(if (noChinese) Modifier.fillMaxWidth() else Modifier).covered(noChinese)) { Song(sense.shown, if (sense.phrase == null) 19f else 17f, color = ink, leading = 1.45f); if (sense.context.isNotEmpty() && sense.text.isNotEmpty()) Song(sense.context, 14f, color = Ink.soft, leading = 1.45f) }
            }
            listing.amount(sense)?.let { Txt(it, Modifier.padding(start = 14.dp, top = 6.dp), size = 13f, color = Ink.soft) }
        }
        if (sample != null) Row(Modifier.padding(start = indent).height(IntrinsicSize.Min)) {
            Box(Modifier.width(2.dp).fillMaxHeight().background(Ink.line, CircleShape))
            Column(Modifier.padding(start = 13.dp).fillMaxWidth(), Arrangement.spacedBy(6.dp)) {
                Txt(marked(sample.english, SpanStyle(fontFamily = Face.serif(17f, 700))), Modifier.fillMaxWidth().covered(noEnglish), 17f, Ink.soft, Face.serif(17f, 400), 1.4f)
                Txt(marked(sample.chinese, SpanStyle(fontFamily = Face.songBold)), Modifier.fillMaxWidth().covered(noChinese), 15f, Ink.soft, Face.song, 1.55f)
                Txt(sample.source.ifEmpty { "自编例句" }, size = 11f, color = Ink.soft)
            }
        }
        if (sample != null) Menu(menu, { menu = false }, listOf(Triple(Icons.speaker, "朗读例句") { shelf.speak(sample.english.replace("**", "")) }, Triple(Icons.copy, "复制例句") { shelf.copy((sample.english + "\n" + sample.chinese).replace("**", "")) }))
    }
}
