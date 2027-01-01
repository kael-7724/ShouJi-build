package cidian

import cidian.core.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** The logic against the same data the iPhone app ships. With CIDIAN_DUMP it writes its answers for comparing with the Swift version. */
class CoreTest {
    private val root = File("../../App/Resources")
    private fun text(name: String) = File(root, name).readText()
    private val book by lazy { Lexicon(text("words.json"), text("roots.json"), Lemmatizer(text("lexicon.txt"), text("exceptions.txt"))) }

    private val cores by lazy { Site.json.decodeFromString<Map<String, List<Core>>>(text("cores.json")) }

    @Test fun deck() {
        val cards = text("batch.txt").lines().filter { it.isNotBlank() }.map { book.match(it, false)!! }
        val deck = Deck().add(cards); assertEquals(cards.size, deck.cards.size); assertEquals(cards, (0 until deck.pages).flatMap(deck::page))
        assertTrue(cards.all { book.card(it)!!.meaning.isNotEmpty() && book.bits(it).isNotEmpty() })
        val marked = deck.mark(cards[3]).mark(cards[150]); val mixed = marked.shuffled()
        assertNotEquals(marked.cards, mixed.cards); assertEquals(marked.cards.sorted(), mixed.cards.sorted()); assertEquals(marked.forgotten, mixed.weak.toSet())
        assertSame(deck, deck.add(cards.take(5))); assertFalse(cards[3] in marked.remove(cards[3]).forgotten)
        assertEquals(listOf("第一批", "第二批", "第十批", "第十一批", "第二十批", "第二十一批"), listOf(0, 1, 9, 10, 19, 20).map(Deck::name))
        assertEquals(listOf("完成", "履行（任务、责任）"), Bit.cut("完成，履行（任务、责任）"))
        val card = cards.first { !it.startsWith("~") && book.bits(it).size > 1 }; val bit = book.bits(card)[1]; var d = deck.toggle(bit.id, card).write(" 自己写 ", card)
        assertTrue(book.card(card, d.picks[card])!!.meaning.endsWith(bit.text + "；自己写")); d = d.write("第二个;第三个", card); assertEquals(listOf("自己写", "第二个", "第三个"), d.picks[card]!!.words); d = d.write("改过", card, "第二个"); assertEquals("自己写；改过；第三个", d.picks[card]!!.own); for (w in d.picks[card]!!.words) d = d.write("", card, w); d = d.toggle(bit.id, card); assertTrue(d.picks.isEmpty())
    }
    @Test fun drill() {
        val cards = (0 until 20).map { "c$it" }; var run = Drill.start(cards); assertEquals(cards.toSet(), run.all.toSet()); assertNotEquals(cards, run.all); assertTrue(run.isFresh)
        val a = run.current!!; run = run.copy(shown = true); assertFalse(run.isFresh); run = run.pass(); assertEquals(1, run.done); assertFalse(run.shown || a in run.left)
        val b = run.current!!; run = run.forget(); assertEquals(4, run.left.indexOf(b)); assertEquals(1, run.done); repeat(4) { run = run.pass() }
        assertEquals(b, run.current); run = run.pass(); assertEquals(14, run.left.indexOf(b)); assertEquals(5, run.done); var steps = 0; while (run.current != null && steps++ < 99) run = run.pass(); assertEquals(20, run.done); assertEquals(15, steps)
        var last = Drill.start(listOf("x")).forget(); assertEquals("x", last.current); last = last.pass().pass(); assertNull(last.current)
        var grown = Drill.start(listOf("a", "b")).pass().follow(listOf("a", "b", "c")) { true }; assertEquals(3, grown.all.size); assertEquals("c", grown.left.last()); assertEquals(1, grown.done)
        grown = grown.follow(listOf("a", "z")) { it != "c" }; assertEquals(setOf("a", "b"), grown.all.toSet())
        var places = Places().flip("x", "p").flip("y", "p").flip("x", "p"); assertTrue(places.has("y", "p") && !places.has("x", "p")); places = places.cover("p", listOf("y")); assertEquals(Places(), places)
        assertEquals(Places(rows = mapOf("unit.1" to "r")), Places().left("study.0", "q").left("unit.1", "r").flip("z", "study.english").clear("study."))
        // Files written before 1.4 must still open, and only what is new goes up.
        val old = Site.json.decodeFromString<Ledger>("""{"journal":{"cards":{"a":{"on":true,"t":0}},"forgot":{},"picks":{},"order":{"ids":["a"],"t":0}},"rev":3,"owner":"u","dirty":false}""")
        assertEquals(3, old.rev); assertNull(old.seen); assertEquals(listOf("a"), old.journal.deck.cards)
        var ledger = old.copy(journal = old.journal.record(run, "unit.1"), dirty = true); assertEquals(1, ledger.news.cards.size); ledger = ledger.take(Ledger.Answer(4), ledger.journal.latest); assertFalse(ledger.dirty); assertEquals(Journal(), ledger.news)
        ledger = ledger.copy(journal = ledger.journal.record(run.copy(shown = true), "unit.1"), dirty = true); assertEquals(setOf("unit.1"), ledger.news.drills.keys); assertTrue(ledger.news.cards.isEmpty()); assertTrue(ledger.take(Ledger.Answer(5), ledger.journal.latest - 1).dirty)
        val there = Site.json.decodeFromString<Journal>(Site.json.encodeToString(Journal.serializer(), ledger.journal)); assertEquals(ledger.journal, old.journal.merge(there)); assertNull(ledger.take(Ledger.Answer(1), null).seen)
    }
    /** The movements of both apps, number for number; the Swift ones are written by Tests/main.swift. */
    @Test fun motion() {
        val file = File(System.getenv("CIDIAN_MOTION") ?: return); val lines = file.readLines().iterator(); var n = 0
        fun same(name: String, p: Pose) {
            val parts = lines.next().split(" "); assertEquals(name, parts.take(4).joinToString(" ")); val mine = p.all; for ((i, x) in parts.drop(4).withIndex()) assertEquals(name, x.toDouble(), mine[i], 2e-5); n++
        }
        for (seed in listOf(3, 77)) for (i in 0 until 9) { val l = Motion.Letter(i, 9, (i - 4) * 0.56, 3.7, seed); for (step in -1 until 60) { val t = step * 0.0437
            for (k in Motion.Enter.entries) same("enter $k $i $step", Motion.enter(k, l, t)); for (k in Motion.Idle.entries) same("idle $k $i $step", Motion.idle(k, l, t * 3)); for (k in Motion.Turn.entries) same("turn $k $i $step", Motion.turn(k, l, t)); for (k in Motion.Gloss.entries) same("gloss $k $i $step", Motion.gloss(k, l, t))
            for (k in Motion.Pass.entries) same("pass $k $i $step", Motion.pass(k, l, t, -3.1, -6.4)); for (k in Motion.Lose.entries) same("lose $k $i $step", Motion.lose(k, l, t, if (i % 2 == 0) 1.0 else -1.0)) } }
        assertFalse(lines.hasNext()); println("motions compared: $n")
        assertEquals(listOf("履", "行", "（任", "务、", "责", "任）"), Lines.pieces("履行（任务、责任）")); assertEquals(listOf("adj. ", "高", "效"), Lines.pieces("adj. 高效"))
        assertEquals(74.0 to listOf("take the", "place of"), Lines.fit("take the place of", 300.0, 200.0, 100.0, 20.0, 1.0) { it.length * 0.5 })
    }
    @Test fun samples() {
        val file = File(root, "examples.json"); if (!file.exists()) return; val all = Sample.read(file.readText())
        for (e in book.entries) { val l = all[e.word]; assertNotNull(e.word, l); assertEquals(e.word, e.senses.size, l!!.size); for (s in l) if (s != null) { assertEquals(s.chinese, 1, s.chinese.split("**").size % 2); assertTrue(s.english, "**" in s.english && "**" in s.chinese) } }
    }
    @Test fun dump() {
        val out = System.getenv("CIDIAN_DUMP") ?: return
        File(out).bufferedWriter().use { w ->
            for (e in book.entries) { w.appendLine("${e.word}\t${e.brief}\t${book.card(e.word)!!.meaning}\t${book.recall(e, true)}\t${e.brief}\t${cores.getValue(e.word).joinToString("|") { it.t + "=" + e.branches(it) }}\t${book.bits(e.word).joinToString(" ") { it.id }}\t${book.parts(book.index(e.word)!!).joinToString(" ") { it.form }}") }
            for (q in File(root, "queries.txt").takeIf { it.exists() }?.readLines() ?: File(System.getenv("CIDIAN_QUERIES")).readLines()) w.appendLine("$q\t" + book.search(q).joinToString(" ") { "${it.index}${it.kind}" })
            val r = book.read(File(System.getenv("CIDIAN_QUERIES")).readText()); w.appendLine(r.found.joinToString(" ") { it.id + it.minor }); w.appendLine(r.unknown.joinToString(" "))
        }
    }
}
