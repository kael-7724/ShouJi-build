package cidian.core

import kotlinx.serialization.Serializable
import kotlin.random.Random

/**
 * One run through a list of words, a card at a time, until every one has been passed.
 * A word passed at first sight is done. A forgotten one comes back after a few cards and then has to be passed
 * more than once, the second time after a longer gap, so that it is not merely still ringing in the ear.
 * The same rules as in the iPhone app (App/Core/Drill.swift).
 */
@Serializable data class Drill(
    /** Every card of this run, and those still to pass in the order they will come up. */
    val all: List<String>, val left: List<String>,
    /** How often a forgotten card still has to be passed, and how often it was forgotten. */
    val need: Map<String, Int> = emptyMap(), val lapses: Map<String, Int> = emptyMap(),
    /** The card at the front is turned over. */
    val shown: Boolean = false) {
    val current get() = left.firstOrNull()
    val done get() = all.size - left.size
    /** Nothing worth keeping happened yet. */
    val isFresh get() = left.size == all.size && need.isEmpty() && !shown

    fun pass(): Drill {
        val card = current ?: return this; val more = (need[card] ?: 1) - 1; val rest = left.drop(1)
        return if (more > 0) copy(left = put(rest, card, if (more > 1) 8 else 14), need = need + (card to more), shown = false) else copy(left = rest, need = need - card, shown = false)
    }
    fun forget(): Drill {
        val card = current ?: return this; val times = (lapses[card] ?: 0) + 1
        return copy(left = put(left.drop(1), card, 4), need = need + (card to minOf(1 + times, 3)), lapses = lapses + (card to times), shown = false)
    }
    private fun put(rest: List<String>, card: String, gap: Int) = rest.toMutableList().apply { add(minOf(gap, size), card) }

    /** The list behind the run has changed. Words that are gone leave it; new ones join at the end, unless the list was dealt out anew: then the run stays what it was when it began. */
    fun follow(now: List<String>, exists: (String) -> Boolean): Drill {
        val run = if (all.all(exists)) this else copy(all = all.filter(exists), left = left.filter(exists), need = need.filterKeys(exists), lapses = lapses.filterKeys(exists))
        val mine = run.all.toSet(); val theirs = now.toSet()
        return if (theirs.size > mine.size && theirs.containsAll(mine)) start(now.filter { it !in mine }).let { run.copy(all = run.all + it.all, left = run.left + it.left) } else run
    }

    companion object { fun start(cards: List<String>, random: Random = Random) = cards.distinct().shuffled(random).let { Drill(it, it) } }
}

/** What this device remembers of its pages: what was uncovered, and the row each was left at. */
@Serializable data class Places(val peeks: Map<String, Set<String>> = emptyMap(), val rows: Map<String, String> = emptyMap()) {
    fun has(row: String, page: String) = peeks[page]?.contains(row) == true
    fun flip(row: String, page: String) = with(page, peeks[page].orEmpty().let { if (row in it) it - row else it + row })
    /** Covers these rows again, or all of the page. */
    fun cover(page: String, some: Collection<String>? = null) = with(page, if (some == null) emptySet() else peeks[page].orEmpty() - some.toSet())
    fun left(page: String, row: String?) = copy(rows = if (row == null) rows - page else rows + (page to row))
    /** Forgets all pages whose names start like this. */
    fun clear(start: String) = Places(peeks.filterKeys { !it.startsWith(start) }, rows.filterKeys { !it.startsWith(start) })
    private fun with(page: String, set: Set<String>) = copy(peeks = if (set.isEmpty()) peeks - page else peeks + (page to set))
}
