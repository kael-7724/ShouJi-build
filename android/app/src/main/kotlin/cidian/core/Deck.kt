package cidian.core

import kotlinx.serialization.Serializable

/** All the words being learned, in one order, cut into batches of a hundred. A card is a word of the list ("make") or one of its phrases ("~make up"). */
@Serializable data class Deck(val cards: List<String> = emptyList(), val forgotten: Set<String> = emptySet(),
    /** The meanings chosen for a card; a card that is not here shows the usual ones. */
    val picks: Map<String, Pick> = emptyMap()) {
    val pages get() = (cards.size + SIZE - 1) / SIZE
    fun page(index: Int) = if (index in 0 until pages) cards.subList(index * SIZE, minOf(cards.size, (index + 1) * SIZE)).toList() else emptyList()
    /** The forgotten ones of every batch. */
    val weak get() = cards.filter { it in forgotten }

    /** Adds what is not there yet, at the end. */
    fun add(more: List<String>): Deck { val known = cards.toHashSet(); val fresh = more.filter(known::add); return if (fresh.isEmpty()) this else copy(cards = cards + fresh) }
    fun remove(card: String) = copy(cards = cards - card, forgotten = forgotten - card)
    fun mark(card: String) = copy(forgotten = if (card in forgotten) forgotten - card else forgotten + card)
    /** Every word gets a new random place across all batches. Marks stay. */
    fun shuffled() = copy(cards = cards.shuffled())
    fun toggle(bit: String, card: String) = with(card, (picks[card] ?: Pick()).let { it.copy(bits = if (bit in it.bits) it.bits - bit else it.bits + bit) })
    /** The user's own wording, shown after the chosen meanings; as many as wanted. With [old], that one is changed, or dropped when the text is empty. */
    fun write(text: String, card: String, old: String? = null): Deck {
        val pick = picks[card] ?: Pick(); val words = pick.words.toMutableList(); val place = old?.let(words::indexOf)?.takeIf { it >= 0 }
        if (place != null) words.removeAt(place)
        words.addAll(place ?: words.size, Pick.cut(text).filter { it !in words }); return with(card, pick.copy(own = words.joinToString("；")))
    }
    private fun with(card: String, pick: Pick) = copy(picks = if (pick.isEmpty) picks - card else picks + (card to pick))

    companion object {
        const val SIZE = 100
        /** 第一批, 第二批 … 第十二批 */
        fun name(index: Int): String {
            val n = index + 1; val digits = "零一二三四五六七八九"; if (n > 99) return "第 $n 批"
            val tens = n / 10; val ones = n % 10
            return "第" + (if (tens > 1) digits[tens].toString() else "") + (if (tens > 0) "十" else "") + (if (ones > 0 || tens == 0) digits[ones].toString() else "") + "批"
        }
    }
}
/** What the user wants to learn of a word. */
@Serializable data class Pick(val bits: Set<String> = emptySet(), val own: String = "") {
    val isEmpty get() = bits.isEmpty() && own.isEmpty()
    /** The user's own meanings one by one. */
    val words get() = cut(own)
    companion object { fun cut(text: String) = text.split('；', ';', '\n').map { it.trim() }.filter { it.isNotEmpty() }.distinct() }
}
/** One meaning small enough to tap: "识别，找出" is two of them. */
data class Bit(val part: String, val text: String, val sense: Int) {
    val id get() = "$part|$text"
    companion object {
        /** Cuts at commas, but not inside brackets. */
        fun cut(text: String): List<String> {
            val out = ArrayList<String>(); val now = StringBuilder(); var depth = 0
            for (c in text) { if (c in "（(") depth++ else if (c in "）)") depth = maxOf(0, depth - 1); if (depth == 0 && c in "，、；,;") { out += now.toString(); now.clear() } else now.append(c) }
            return (out + now.toString()).map { it.trim() }.filter { it.isNotEmpty() }
        }
    }
}
/** One line of the word sheet. */
data class Card(val id: String, val title: String, val meaning: String, val index: Int, val spoken: String)
/** What a pasted text contains. */
data class Reading(val found: List<Item> = emptyList(), val unknown: List<String> = emptyList()) {
    /** [minor]: picked out of running text and only a basic word, so offered but not chosen by itself. */
    data class Item(val id: String, val minor: Boolean)
}
