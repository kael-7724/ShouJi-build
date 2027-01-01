package cidian.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.speech.tts.TextToSpeech
import android.util.AtomicFile
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import cidian.core.Core
import cidian.core.Deck
import cidian.core.Drill
import cidian.core.Journal
import cidian.core.Ledger
import cidian.core.Lemmatizer
import cidian.core.Lexicon
import cidian.core.Places
import cidian.core.Sample
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.io.File
import java.util.Locale
import java.util.concurrent.Executors

/** Which language is hidden on a page. */
enum class Cover { none, english, chinese;
    /** The name under which a page remembers what was uncovered. */
    fun page(name: String) = "$name.${this.name}"
}

/** What the whole app shares: the word list, the words being learned, the pages that are open, and the voice. */
class Shelf(private val app: Context) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val disk = Executors.newSingleThreadExecutor()
    private val prefs = app.getSharedPreferences("app", Context.MODE_PRIVATE)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    /** The sheet with the time of every change. Version 1.2 is the first on Android, so there is no older file to take over. */
    private val file = AtomicFile(File(app.filesDir, "sheet.json"))

    var book by mutableStateOf<Lexicon?>(null); private set
    /** Sentences for every meaning of a word; they arrive a moment after the words. */
    var samples by mutableStateOf<Map<String, List<Sample?>>>(emptyMap()); private set
    /** What the meanings of each word grow out of. */
    var cores: Map<String, List<Core>> = emptyMap(); private set
    var deck by mutableStateOf(Deck()); private set
    var ledger: Ledger? = null; private set
    private var first: List<String> = emptyList()
    val sync by lazy { Sync(app, scope, this) }
    var owned by mutableStateOf<Set<String>>(emptySet()); private set
    var recent by mutableStateOf(prefs.getString("recent", "")!!.split("\n").filter { it.isNotEmpty() }); private set
    var notice by mutableStateOf<String?>(null)
    val path = mutableStateListOf<Route>(Route.Home)

    // Choices that survive a restart.
    private fun number(key: String) = mutableIntStateOf(prefs.getInt(key, 0))
    private val shownState = number("shown"); private val pageState = number("page")
    var shown get() = shownState.intValue; set(v) { shownState.intValue = v; prefs.edit().putInt("shown", v).apply() }
    /** The batch on the word sheet; -1 is everything forgotten. */
    var page get() = pageState.intValue; set(v) { pageState.intValue = v; prefs.edit().putInt("page", v).apply() }
    private val covers = listOf("list", "word", "study", "family").associateWith { number("cover.$it") }
    fun cover(page: String) = Cover.entries[covers.getValue(page).intValue.coerceIn(0, 2)]
    fun cover(page: String, value: Cover) { covers.getValue(page).intValue = value.ordinal; prefs.edit().putInt("cover.$page", value.ordinal).apply() }
    /** Which side of the sheet the words and the circles stand on. */
    private val sides = listOf("word", "mark").associateWith { mutableStateOf(prefs.getBoolean("right.$it", false)) }
    fun right(what: String) = sides.getValue(what).value
    fun right(what: String, on: Boolean) { sides.getValue(what).value = on; prefs.edit().putBoolean("right.$what", on).apply() }

    /** The words on the cards dance; otherwise they are printed large and stand still. */
    private val livelyState = mutableStateOf(prefs.getBoolean("lively", true))
    var lively get() = livelyState.value; set(v) { livelyState.value = v; prefs.edit().putBoolean("lively", v).apply() }

    /** What is uncovered and where each page was left; for this device only. */
    private val spots = AtomicFile(File(app.filesDir, "places.json"))
    var places = runCatching { json.decodeFromString<Places>(spots.readFully().decodeToString()) }.getOrDefault(Places())
        set(v) { if (v != field) { field = v; if (uncovered != v.peeks) uncovered = v.peeks; save("places", spots) { json.encodeToString(Places.serializer(), v) } } }

    /** Kept apart, so that scrolling draws nothing again. */
    private var uncovered by mutableStateOf(places.peeks)
    fun peeks(row: String, page: String) = uncovered[page]?.contains(row) == true

    /** The run through each list, as it was left. */
    var drills by mutableStateOf<Map<String, Drill>>(emptyMap()); private set
    fun keep(drill: Drill, list: String) { val now = ledger ?: return; val next = now.journal.record(drill, list); if (next === now.journal) return; keep(now.copy(journal = next, dirty = true)); sync.touch(6000) }

    fun go(route: Route) { if (path.last() != route) { path += route; note() } }
    fun back() { if (path.size > 1) { path.removeAt(path.lastIndex); note() } }
    /** The app opens again on the word sheet or the list it was last left on. */
    private fun note() { val book = book ?: return; prefs.edit().putString("last", path.mapNotNull { if (it == Route.Study) "study" else (it as? Route.Listing)?.source?.name(book) }.lastOrNull()).apply() }

    private var opening = false
    fun open() {
        if (opening) return; opening = true
        scope.launch {
            fun text(name: String) = app.assets.open(name).bufferedReader().use { it.readText() }
            val loaded = withContext(Dispatchers.Default) { Lexicon(text("words.json"), text("roots.json"), Lemmatizer(text("lexicon.txt"), text("exceptions.txt"))) }
            val saved = withContext(Dispatchers.IO) { read() }
            first = withContext(Dispatchers.Default) { text("batch.txt").lines().mapNotNull { line -> line.trim().takeIf(String::isNotEmpty)?.let { loaded.match(it, false) } }.distinct() }
            keep(saved ?: Ledger(Journal.start(first), owner = sync.account?.uid))
            cores = withContext(Dispatchers.Default) { runCatching { json.decodeFromString<Map<String, List<Core>>>(text("cores.json")) }.getOrElse { Log.w("CiDian", "no cores", it); emptyMap() } }
            val last = prefs.getString("last", null); if (path.size == 1 && last != null) (if (last == "study") Route.Study else Source.named(last, loaded)?.let(Route::Listing))?.let { path += it }
            book = loaded
            samples = withContext(Dispatchers.Default) { runCatching { Sample.read(text("examples.json")) }.getOrElse { Log.w("CiDian", "no examples", it); emptyMap() } }
        }
    }
    private fun read(): Ledger? {
        if (!file.baseFile.exists()) return null
        return runCatching { json.decodeFromString<Ledger>(file.readFully().decodeToString()) }.getOrElse {
            // Never write over marks that could not be read.
            Log.w("CiDian", "sheet unreadable", it); file.baseFile.copyTo(File(app.filesDir, "sheet.unreadable-${System.currentTimeMillis()}.json")); null
        }
    }
    inline fun change(edit: (Deck) -> Deck) = put(edit(deck))
    @PublishedApi internal fun put(next: Deck) {
        val now = ledger ?: return; if (next == deck) return
        keep(now.copy(journal = now.journal.record(next), dirty = true)); sync.touch()
    }
    private fun keep(next: Ledger) {
        if (next == ledger) return
        ledger = next; val shown = next.journal.deck
        if (shown != deck) { if (shown.cards != deck.cards) owned = shown.cards.toHashSet(); deck = shown }
        drills = next.journal.drills.mapValues { it.value.v }
        save("sheet", file) { json.encodeToString(Ledger.serializer(), next) }
    }
    /** While one state is being written only the latest of those that follow is kept, so quick tapping never builds up a queue that closing the app would cut off. */
    private val waiting = java.util.concurrent.ConcurrentHashMap<String, () -> String>()
    private fun save(name: String, file: AtomicFile, text: () -> String) { if (waiting.put(name, text) == null) disk.execute { waiting.remove(name)?.let { write(file, name, it) } } }
    /** The app is being left: everything is on the disk before it goes. */
    fun finish() { runCatching { disk.submit {}.get(1, java.util.concurrent.TimeUnit.SECONDS) } }
    private fun write(file: AtomicFile, name: String, text: () -> String) { val out = file.startWrite(); try { out.write(text().toByteArray()); file.finishWrite(out) } catch (e: Exception) { file.failWrite(out); Log.w("CiDian", "$name not saved", e) } }
    fun enter(uid: String) { ledger?.let { keep(it.enter(uid, first)) } }
    fun take(answer: Ledger.Answer, sent: Long?) { ledger?.let { keep(it.take(answer, sent)) } }

    fun remember(word: String) { if (recent.firstOrNull() != word) keep((listOf(word) + (recent - word)).take(20)) }
    fun forgetAll() = keep(emptyList())
    private fun keep(words: List<String>) { recent = words; prefs.edit().putString("recent", words.joinToString("\n")).apply() }

    fun copy(text: String) { app.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("词典", text)); notice = "已复制" }
    fun pasted() = app.getSystemService(ClipboardManager::class.java).primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(app)?.toString().orEmpty()

    // The system's own English voice; some tablets ship without one.
    private var voice: TextToSpeech? = null
    private var ready: Boolean? = null
    fun speak(text: String) {
        when (ready) { true -> say(text); false -> notice = "这台设备没有英语语音，可以在系统设置里安装"; null -> if (voice == null) voice = TextToSpeech(app) { status -> scope.launch { ready = status == TextToSpeech.SUCCESS && runCatching { voice!!.setLanguage(Locale.US) >= TextToSpeech.LANG_AVAILABLE }.getOrDefault(false); voice?.setSpeechRate(0.92f); speak(text) } } }
    }
    private fun say(text: String) { voice?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "word") }
}
