package cidian.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** One meaning. Keys are short because the file holds twelve thousand of these. */
@Serializable data class Sense(val p: String = "", val h: String? = null, val t: String = "", val n: Int? = null, val a: Boolean = false, val c: String = "", val k: Boolean = false) {
    val part get() = p
    /** The phrase this meaning belongs to, such as "make up". */
    val phrase get() = h
    val text get() = t
    val context get() = c
    /** The list prints these in bold: the ones the exam keeps coming back to. */
    val isKey get() = k
    val shown get() = t.ifEmpty { c }
}
/** A word as one unit of the list prints it. */
@Serializable data class Listing(val u: List<List<Int>>, val f: Int = 0, val a: Boolean = false, val x: Boolean = false, val z: Boolean = false, val s: List<Sense>) {
    val isUnseen get() = x
    /** The list left the cell empty; the meaning was added for this app. */
    val isAdded get() = z
    val countText get() = (if (a) "≈" else "") + f
    fun amount(sense: Sense) = sense.n?.let { (if (sense.a) "≈" else "") + it + if (x) "%" else "" }
}
/** One word or a short phrase that several meanings of a word grow out of: "对准某处" for 地址, 处理 and 对…讲话. [s]: their places among the word's senses. */
@Serializable data class Core(val t: String, val s: List<Int>)
@Serializable data class Entry(val w: String, val q: List<String>, val g: List<Listing>) {
    val word get() = w
    val spoken get() = q.firstOrNull() ?: w
    val senses by lazy { g.flatMap { it.s } }
    /** The meanings that matter most: the ones the list prints in bold. A word the exam never used has none in bold, so its most common ones stand in. */
    val key: List<Pair<String, String>> by lazy {
        val plain = senses.filter { it.phrase == null }
        val chosen = plain.filter { it.isKey }.ifEmpty { plain.filter { (it.n ?: 0) >= 30 } }.ifEmpty { plain.take(1) }.ifEmpty { senses.filter { it.isKey } }.ifEmpty { senses.take(1) }
        val out = LinkedHashMap<String, LinkedHashSet<String>>()
        for (s in chosen) if (s.shown.isNotEmpty()) out.getOrPut(s.phrase ?: s.part) { LinkedHashSet() }.add(s.shown)
        out.map { (part, texts) -> part to texts.joinToString("；") }
    }
    /** The same on one line, for lists. */
    val brief by lazy { key.joinToString("  ") { (part, text) -> if (part.isEmpty()) text else "$part $text" } }
    /** What a core meaning gives rise to: "n. 地址  v. 处理，解决；对…讲话". Empty when the core says it all. */
    fun branches(core: Core): String {
        val chosen = core.s.mapNotNull(senses::getOrNull); if (chosen.size == 1 && core.t in chosen[0].t) return ""
        val out = StringBuilder(); var part = ""; val seen = HashSet<String>()
        for (s in chosen) {
            val text = s.t.ifEmpty { s.c }; if (text.isEmpty() || !seen.add(s.p + text)) continue
            if (out.isEmpty() || s.p != part) out.append(if (out.isEmpty()) "" else "  ").append(if (s.p.isEmpty()) "" else s.p + " ").append(text) else out.append('；').append(text)
            part = s.p
        }
        return out.toString()
    }
    /** Only in the basic half of the list. */
    val isBasic get() = g.all { l -> l.u.all { it[0] == 1 } }
    val amount get() = if (g[0].isUnseen) "未考" else g[0].countText
}
@Serializable data class Part(val b: Int, val n: Int, val w: List<Int>) { val id get() = b * 100 + n; val book get() = BOOKS[b]; companion object { val BOOKS = listOf("必考词", "基础词") } }

enum class Kind(val title: String) { root("词根"), prefix("前缀"), suffix("后缀") }
/** Words that share a root, a prefix or a suffix. */
data class Family(val id: Int, val kind: Kind, val form: String, val meaning: String, val words: List<Int>) {
    /** What it is remembered by: its number may be another one in the next word list, and two roots can be spelled alike. */
    val name get() = "${kind.ordinal}.$form.$meaning"
    /** Short enough for a tile: three spellings at most. */
    val brief get() = form.split(" / ").let { if (it.size > 3) it.take(3).joinToString(" / ") + " …" else form }
    /** Of "con- / com- / col-" only the one this word begins with. */
    fun short(word: String): String {
        val forms = form.split(" / ")
        return forms.filter { val bare = it.trim('-'); when (kind) { Kind.prefix -> word.startsWith(bare); Kind.root -> bare in word; Kind.suffix -> word.endsWith(bare) } }.maxByOrNull { it.length } ?: forms[0]
    }
}
data class Hit(val index: Int, val kind: Type, val sense: Sense? = null) { enum class Type { exact, form, prefix, phrase, meaning, near } }

/** A sentence that shows one meaning at work. The word and its Chinese sit between ** marks. */
data class Sample(
    /** "2016 英语二"; empty when the sentence was written for this app because no paper uses the meaning. */
    val source: String, val english: String, val chinese: String) {
    companion object {
        fun read(json: String): Map<String, List<Sample?>> = Json.decodeFromString<Map<String, List<List<String>>>>(json).mapValues { (_, l) -> l.map { if (it.size == 3) Sample(it[0], it[1], it[2]) else null } }
        fun pieces(text: String) = text.split("**").mapIndexed { i, s -> s to (i % 2 == 1) }.filter { it.first.isNotEmpty() }
    }
}

class Lexicon(json: String, roots: String?, private val lemmas: Lemmatizer) {
    @Serializable private class File(val words: List<Entry>, val units: List<Part>)
    @Serializable private class Root(val k: Int, val f: String, val m: String, val w: List<String>)
    class Use(val index: Int, val sense: Sense)

    val entries: List<Entry>
    val units: List<Part>
    val families: List<Family>
    private val familiesOf = HashMap<Int, MutableList<Int>>()
    private val exact = HashMap<String, MutableList<Int>>()
    /** Every spelling in alphabetical order, for finding by the first letters. */
    private val spellings: List<Pair<String, Int>>
    private val phrases = ArrayList<Pair<String, Use>>()
    private val byWord = HashMap<String, Int>()
    /** Every phrase with the words it stands under, the most frequent use first. */
    val phraseUses: Map<String, List<Use>>

    init {
        val file = Json.decodeFromString<File>(json); entries = file.words; units = file.units
        val all = ArrayList<Pair<String, Int>>()
        entries.forEachIndexed { i, e ->
            byWord[e.w] = i
            for (key in e.q) { exact.getOrPut(key) { ArrayList(1) }.add(i); all += key to i }
            for (s in e.senses) s.phrase?.let { phrases += " " + plain(it) to Use(i, s) }
        }
        spellings = all.sortedWith(compareBy({ it.first }, { it.second }))
        phraseUses = phrases.groupBy({ it.first.drop(1) }, { it.second }).mapValues { (_, l) -> l.sortedWith(compareBy({ -(it.sense.n ?: 0) }, { it.index })) }
        families = ArrayList<Family>().also { out ->
            for (r in roots?.let { Json.decodeFromString<List<Root>>(it) } ?: emptyList()) {
                val words = r.w.mapNotNull(byWord::get); if (words.size < 2) continue
                for (w in words) familiesOf.getOrPut(w) { ArrayList(3) }.add(out.size)
                out += Family(out.size, Kind.entries[r.k], r.f, r.m, words)
            }
        }
    }

    /** What a word is built from: prefix, root, suffix. */
    fun parts(index: Int): List<Family> { val order = listOf(Kind.prefix, Kind.root, Kind.suffix); return familiesOf[index].orEmpty().map(families::get).sortedWith(compareBy({ order.indexOf(it.kind) }, { it.id })) }
    fun index(word: String) = byWord[word]
    /** The word spelled this way; one whose name is just that comes before variants. */
    fun exactIndex(spelling: String) = exact[spelling]?.let { found -> found.firstOrNull { entries[it].w.lowercase() == spelling } ?: found.first() }
    fun unit(id: Int) = units.firstOrNull { it.id == id }

    fun search(raw: String, limit: Int = 120): List<Hit> {
        val query = plain(raw)
        return when { query.isEmpty() -> emptyList(); query.any { it.code >= 0x2E80 } -> chinese(query, limit); else -> english(query, limit) }
    }

    private fun english(query: String, limit: Int): List<Hit> {
        val hits = LinkedHashMap<Int, Hit>()
        fun add(index: Int, kind: Hit.Type, sense: Sense? = null) { if (hits.size < limit && index !in hits) hits[index] = Hit(index, kind, sense) }
        exact[query]?.forEach { add(it, Hit.Type.exact) }
        val words = query.split(" "); val single = words.size == 1
        if (single) for (lemma in lemmas.candidates(query)) if (lemma != query) exact[lemma]?.forEach { add(it, Hit.Type.form) }
        var low = 0; var high = spellings.size
        while (low < high) { val middle = (low + high) / 2; if (spellings[middle].first < query) low = middle + 1 else high = middle }
        while (low < spellings.size && spellings[low].first.startsWith(query) && hits.size < limit) { add(spellings[low].second, Hit.Type.prefix); low++ }
        if (query.length > 1) {
            // "took place" should find "take place".
            val wanted = listOf(" $query") + if (single) emptyList() else lemmas.candidates(words[0]).filter { it != words[0] }.map { " " + (listOf(it) + words.drop(1)).joinToString(" ") }
            phrases.filter { p -> wanted.any { it in p.first } }.map { it.second }.sortedWith(compareBy({ -(it.sense.n ?: 0) }, { it.index })).forEach { add(it.index, Hit.Type.phrase, it.sense) }
        }
        if (hits.isEmpty() && single && query.length > 2) {
            val allowed = if (query.length < 5) 1 else 2
            spellings.mapNotNull { (key, index) -> distance(query, key, allowed).takeIf { it <= allowed }?.let { it to index } }
                .sortedWith(compareBy({ it.first }, { -entries[it.second].g[0].f })).take(12).forEach { add(it.second, Hit.Type.near) }
        }
        return hits.values.toList()
    }

    private fun chinese(query: String, limit: Int): List<Hit> {
        class Found(val rank: Int, val weight: Int, val hit: Hit)
        val found = ArrayList<Found>()
        entries.forEachIndexed { index, entry ->
            var best: Found? = null
            for (l in entry.g) for (s in l.s) {
                val rank = when { query in s.t -> if (s.t.split(STOPS).any { it == query || it == query + "的" || it == query + "地" }) 0 else 1; query in s.c -> 2; else -> continue }
                val weight = if (l.x) 0 else s.n ?: 0; val order = rank * 2 + if (s.h == null) 0 else 1
                val b = best; if (b == null || order < b.rank || order == b.rank && weight > b.weight) best = Found(order, weight, Hit(index, Hit.Type.meaning, s))
            }
            best?.let(found::add)
        }
        return found.sortedWith(compareBy({ it.rank }, { -it.weight }, { it.hit.index })).take(limit).map { it.hit }
    }

    // The word sheet.

    fun card(id: String): Card? {
        if (id.startsWith("~")) {
            val uses = phraseUses[id.drop(1)] ?: return null; val name = uses[0].sense.phrase.orEmpty()
            return Card(id, name, uses.map { it.sense.t }.filter { it.isNotEmpty() }.distinct().take(4).joinToString("；"), uses[0].index, name)
        }
        val index = byWord[id] ?: return null; val e = entries[index]
        return Card(id, e.word, recall(e, false), index, e.spoken)
    }
    /** The word and the number of the meaning a card is mostly about: the first one chosen, or the one that matters most. */
    fun lead(id: String, pick: Pick?): Pair<Int, Int>? {
        val n = pick?.let { p -> bits(id).firstOrNull { it.id in p.bits }?.sense }
        if (id.startsWith("~")) { val use = phraseUses[id.drop(1)]?.let { it.getOrNull(n ?: 0) } ?: return null; return use.index to entries[use.index].senses.indexOf(use.sense) }
        val index = byWord[id] ?: return null; val all = entries[index].senses; val plain = all.filter { it.phrase == null }.ifEmpty { all }
        return index to all.indexOf(plain.getOrNull(n ?: plain.indexOfFirst { it.isKey }.coerceAtLeast(0)) ?: return null)
    }
    /** Every meaning of a card, in the order of the list. */
    fun bits(id: String): List<Bit> {
        val senses = if (id.startsWith("~")) phraseUses[id.drop(1)].orEmpty().map { it.sense } else byWord[id]?.let { i -> entries[i].senses.filter { it.phrase == null }.ifEmpty { entries[i].senses } }.orEmpty()
        return senses.flatMapIndexed { n, s -> (if (s.t.isEmpty()) listOf("（${s.c}）") else Bit.cut(s.t)).map { Bit(s.p, it, n) } }.distinctBy { it.id }
    }
    fun card(id: String, pick: Pick?): Card? {
        val card = card(id) ?: return null; if (pick == null || pick.isEmpty) return card
        val out = StringBuilder(); var last: Bit? = null; val seen = HashSet<String>()
        for (b in bits(id)) if (b.id in pick.bits && seen.add(b.text)) {
            last?.let { out.append(if (b.sense == it.sense) "，" else "；") }
            out.append(b.text); last = b
        }
        if (pick.own.isNotEmpty()) { if (out.isNotEmpty()) out.append('；'); out.append(pick.own) }
        return if (out.isEmpty()) card else card.copy(meaning = out.toString())
    }
    /** The meanings worth learning, short enough for the sheet: the ones in bold, up to four, or topped up to three with rarer ones. The sheet itself shows them without their parts of speech. */
    fun recall(e: Entry, parts: Boolean): String {
        val plain = e.g[0].s.filter { it.phrase == null }; val key = plain.filter { it.isKey }
        val chosen = if (key.size >= 3) key.take(4) else (key + plain.filter { !it.isKey }).take(3)
        if (chosen.isEmpty()) return if (parts) e.brief else e.key.joinToString("；") { it.second }
        val out = StringBuilder(); var part = ""; val seen = HashSet<String>()
        for (s in chosen) {
            val text = s.t.ifEmpty { "（${s.c}）" }; if (!seen.add((if (parts) s.p else "") + text)) continue
            if (!parts) { if (out.isNotEmpty()) out.append('；'); out.append(text); continue }
            if (out.isEmpty() || s.p != part) out.append(if (out.isEmpty()) "" else "  ").append(if (s.p.isEmpty()) "" else s.p + " ").append(text) else out.append('；').append(text)
            part = s.p
        }
        return out.toString()
    }

    /** The card for exactly this word or phrase. With [forms], "adolescents" gives "adolescent" and "took place" gives "take place". */
    fun match(raw: String, forms: Boolean): String? {
        val text = plain(raw)
        (byWord[raw] ?: exactIndex(text))?.let { return entries[it].word }
        if (text in phraseUses) return "~$text"
        if (!forms) return null
        val words = text.split(" ").filter { it.isNotEmpty() }; val first = words.firstOrNull() ?: return null
        for (base in lemmas.candidates(first)) if (base != first) {
            if (words.size == 1) exactIndex(base)?.let { return entries[it].word }
            else (listOf(base) + words.drop(1)).joinToString(" ").let { if (it in phraseUses) return "~$it" }
        }
        return null
    }

    /** Finds the words in anything pasted: a word per line, numbered lists, "word 意思" notes, or whole sentences. */
    fun read(text: String): Reading {
        val found = LinkedHashMap<String, Reading.Item>(); val missing = LinkedHashMap<String, String>()
        fun add(card: String, minor: Boolean = false) { found.getOrPut(card) { Reading.Item(card, minor) } }
        fun miss(word: String) { val w = word.trim('\'', ' ', '-'); if (w.length > 1) missing.getOrPut(w.lowercase()) { w } }
        for (raw in text.lineSequence()) {
            val line = raw.replace('’', '\'')
            match(line.trim { it.isWhitespace() || it.isDigit() || it in ".、)）•·-*○☐" }, false)?.let(::add) ?: run {
                for (run in LABELS.replace(line, ";").split(NOT_WORD)) {
                    val piece = run.trim(' ', '\'', '-', '\t'); if (piece.isEmpty()) continue
                    val whole = match(piece, true); if (whole != null) { add(whole); continue }
                    val words = piece.split(' ', '\t').filter { it.isNotEmpty() }; if (words.size == 1) { miss(piece); continue }
                    var at = 0
                    while (at < words.size) {
                        var taken = 0
                        for (length in minOf(6, words.size - at) downTo 2) { val card = match(words.subList(at, at + length).joinToString(" "), true); if (card != null && (card.startsWith("~") || " " in card)) { add(card); taken = length; break } }
                        if (taken == 0) {
                            taken = 1; val word = words[at].removeSuffix("'s"); val card = match(word, true)
                            if (card != null) add(card, byWord[card]?.let { entries[it].isBasic } == true) else miss(word)
                        }
                        at += taken
                    }
                }
            }
        }
        return Reading(found.values.toList(), missing.values.toList())
    }

    companion object {
        private val STOPS = Regex("[，；、,; （）()]")
        private val LABELS = Regex("(?<![A-Za-z])(n|v|vt|vi|adj|adv|a|ad|prep|pron|conj|num|aux|int|art|det)\\s*\\.", RegexOption.IGNORE_CASE)
        private val NOT_WORD = Regex("[^A-Za-z '\\-\\t]+")
        private val SPACE = Regex("\\s+")
        fun plain(text: String) = text.lowercase().replace('’', '\'').trim().replace(SPACE, " ")
        /** Edit distance where swapping two neighbours counts once; gives up past [limit]. */
        fun distance(a: String, b: String, limit: Int): Int {
            if (kotlin.math.abs(a.length - b.length) > limit) return limit + 1
            var before = IntArray(0); var last = IntArray(b.length + 1) { it }
            for (i in 1..a.length) {
                val row = IntArray(b.length + 1); row[0] = i; var least = i
                for (j in 1..b.length) {
                    row[j] = minOf(last[j] + 1, row[j - 1] + 1, last[j - 1] + if (a[i - 1] == b[j - 1]) 0 else 1)
                    if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) row[j] = minOf(row[j], before[j - 2] + 1)
                    if (row[j] < least) least = row[j]
                }
                if (least > limit) return limit + 1
                before = last; last = row
            }
            return last[b.length]
        }
    }
}
