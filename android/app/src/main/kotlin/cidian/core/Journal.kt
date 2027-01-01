package cidian.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.text.Normalizer
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

/**
 * The word sheet as devices exchange it. Whether a word is on the sheet, whether it is forgotten and which meanings were chosen
 * each carry the time of their last change, and so does the order; the newer one wins.
 * The server (server/merge.js) and the iPhone app follow the same rules.
 */
@Serializable data class Journal(val cards: Map<String, Mark> = emptyMap(), val forgot: Map<String, Mark> = emptyMap(), val picks: Map<String, Choice> = emptyMap(), val order: Order = Order(), val drills: Map<String, Run> = emptyMap()) {
    @Serializable data class Mark(val on: Boolean, val t: Long)
    @Serializable data class Choice(val bits: List<String>, val own: String, val t: Long)
    @Serializable data class Order(val ids: List<String> = emptyList(), val t: Long = 0)

    /** A run of cards, kept whole: the newer state of it wins. */
    @Serializable data class Run(val v: Drill, val t: Long)

    val deck: Deck by lazy {
        val placed = HashSet<String>(); val known = order.ids.filter { cards[it]?.on == true && placed.add(it) }
        val rest = cards.filter { it.value.on && it.key !in placed }.entries.sortedWith(compareBy({ it.value.t }, { it.key })).map { it.key }
        Deck(known + rest, forgot.filter { it.value.on && cards[it.key]?.on == true }.keys.toSet(), picks.mapValues { Pick(it.value.bits.toSet(), it.value.own) }.filterValues { !it.isEmpty })
    }
    /** The time of the last change in here. */
    val latest: Long by lazy { maxOf(maxOf(cards.values.maxOfOrNull { it.t } ?: 0, forgot.values.maxOfOrNull { it.t } ?: 0, picks.values.maxOfOrNull { it.t } ?: 0), drills.values.maxOfOrNull { it.t } ?: 0, order.t) }
    /** Only what changed after that time. */
    fun since(t: Long) = Journal(cards.filterValues { it.t > t }, forgot.filterValues { it.t > t }, picks.filterValues { it.t > t }, if (order.t > t) order else Order(), drills.filterValues { it.t > t })
    fun record(drill: Drill, list: String, now: Long = System.currentTimeMillis()) = if (drills[list]?.v == drill) this else copy(drills = drills + (list to Run(drill, maxOf(now, latest + 1))))

    /** Notes what changed on this device. Never earlier than anything seen so far, so a slow clock cannot undo what the user just did. */
    fun record(next: Deck, now: Long = System.currentTimeMillis()): Journal {
        val was = deck; if (next == was) return this
        var t = maxOf(now, latest + 1) - 1; fun tick() = ++t
        val before = was.cards.toHashSet(); val after = next.cards.toHashSet(); val cards = cards.toMutableMap(); val forgot = forgot.toMutableMap(); val picks = picks.toMutableMap()
        for (card in next.cards) if (card !in before) cards[card] = Mark(true, tick())
        for (card in was.cards) if (card !in after) cards[card] = Mark(false, tick())
        for (card in (was.forgotten - next.forgotten) + (next.forgotten - was.forgotten)) forgot[card] = Mark(card in next.forgotten, tick())
        for (card in was.picks.keys + next.picks.keys) if (was.picks[card] != next.picks[card]) { val pick = next.picks[card] ?: Pick(); picks[card] = Choice(pick.bits.sorted(), pick.own, tick()) }
        val out = Journal(cards, forgot, picks, order, drills)
        return if (out.deck.cards == next.cards) out else out.copy(order = Order(next.cards, tick()))
    }
    /** Takes in what the server has. At the same time the server's word counts, so every device ends up the same. */
    fun merge(other: Journal) = Journal(join(cards, other.cards) { it.t }, join(forgot, other.forgot) { it.t }, join(picks, other.picks) { it.t }, if (other.order.t >= order.t && other.order.ids.isNotEmpty()) other.order else order, join(drills, other.drills) { it.t })
    private fun <T> join(mine: Map<String, T>, theirs: Map<String, T>, time: (T) -> Long): Map<String, T> { val out = mine.toMutableMap(); for ((id, x) in theirs) { val old = out[id]; if (old == null || time(x) >= time(old)) out[id] = x }; return out }

    companion object {
        /** The words every copy of the app starts with. At time zero, so any change made anywhere wins over them. */
        fun start(cards: List<String>) = Journal(cards.associateWith { Mark(true, 0) }, order = Order(cards))
    }
}

/** The journal and where it stands with the account. [rev]: the server's version last seen; [owner]: whose sheet this is, null until the first sign-in; [dirty]: something here is not on the server yet; [seen]: changes up to this time are, so only later ones are uploaded. */
@Serializable data class Ledger(val journal: Journal, val rev: Int = 0, val owner: String? = null, val dirty: Boolean = true, val seen: Long? = null) {
    /** What the server answers to every call; no doc means nothing new. */
    @Serializable data class Answer(val rev: Int, val doc: Journal? = null)
    /** Another account gets a sheet of its own instead of this one's. */
    fun enter(uid: String, start: List<String>) = if (owner == uid) this else Ledger(if (owner == null) journal else Journal.start(start), 0, uid, true)
    val news get() = journal.since(seen ?: -1)
    /** [sent]: the last change uploaded with this call, if there was an upload. A lower version means the server was started afresh. */
    fun take(answer: Answer, sent: Long?) = Ledger(answer.doc?.let(journal::merge) ?: journal, answer.rev, owner, answer.rev < rev || dirty && sent != journal.latest, if (answer.rev < rev) null else sent ?: seen)
}

/** Someone signed in. The password is not kept, only the token the site gave. */
@Serializable data class Account(val uid: String, val name: String, val token: String)

/** What the two sites are told: 手迹 knows the accounts, 词典 keeps the sheets. */
object Site {
    val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    fun plain(name: String) = Normalizer.normalize(name, Normalizer.Form.NFKC).trim().lowercase()
    /** As on the 手迹 site: the password goes through 600,000 rounds first and never leaves the device as typed. The site's own admin password is compared as it is. */
    fun signIn(name: String, password: String): String {
        val who = plain(name)
        val key = if (who == "admin") password else SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(PBEKeySpec(Normalizer.normalize(password, Normalizer.Form.NFKC).toCharArray(), "shouji|$who".toByteArray(), 600_000, 256)).encoded.joinToString("") { "%02x".format(it) }
        return json.encodeToString(mapOf("name" to who, (if (who == "admin") "pass" else "key") to key))
    }
}
