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
