package cidian

import android.os.Looper
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.center
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.dp
import cidian.core.Kind
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureScreenRoboImage
import cidian.core.Site
import cidian.ui.*
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.rules.TestRule
import org.junit.runner.RunWith
import org.junit.runners.model.Statement
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Walks through every screen on this computer and draws it, for looking at. Skipped without CIDIAN_DEVICE. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], application = App::class)
class ScreensTest {
    private val device = System.getenv("CIDIAN_DEVICE") ?: "phone"; private val dark = System.getenv("CIDIAN_DARK") != null
    private val quality = mapOf("phone" to "w393dp-h852dp-xxhdpi", "tablet" to "w1280dp-h800dp-land-xhdpi", "upright" to "w800dp-h1280dp-port-xhdpi")
    private val shelf get() = ApplicationProvider.getApplicationContext<App>().shelf
    private val compose = createAndroidComposeRule<MainActivity>()
    @get:Rule val rules: TestRule = RuleChain.outerRule { base, _ -> object : Statement() { override fun evaluate() {
        assumeTrue(System.getenv("CIDIAN_DEVICE") != null)
        RuntimeEnvironment.setQualifiers("+zh-rCN-" + quality[device]!!.let { if (dark) it.replace(Regex("-(x+hdpi)$"), "-night-$1") else it }); base.evaluate()
    } } }.around(compose)

    private fun settle(ms: Long = 900) { val until = System.currentTimeMillis() + ms; compose.mainClock.autoAdvance = false; while (System.currentTimeMillis() < until) { shadowOf(Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(32)); compose.mainClock.advanceTimeBy(32); Thread.sleep(5) } }
    private fun shot(name: String) = captureScreenRoboImage("build/shots/$device${if (dark) "-dark" else ""}-$name.png")
    private fun tap(label: String) { compose.onAllNodes(hasContentDescription(label)).onFirst().performClick(); settle() }
    private fun starts(label: String) = androidx.compose.ui.test.SemanticsMatcher("starts with $label") { n -> n.config.getOrElseNullable(androidx.compose.ui.semantics.SemanticsProperties.ContentDescription) { null }?.any { it.startsWith(label) } == true }
    private fun hasEnd(label: String) = androidx.compose.ui.test.SemanticsMatcher("ends with $label") { n -> n.config.getOrElseNullable(androidx.compose.ui.semantics.SemanticsProperties.ContentDescription) { null }?.any { it.endsWith(label) } == true }
    private fun back() { compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }; settle() }

    @Test fun walk() {
        var wait = 0; while (shelf.samples.isEmpty() && wait++ < 60) settle(500); assertNotNull(shelf.book); settle(); shot("01-home")
        val book = shelf.book!!
        for (i in 1..4) { compose.runOnUiThread { shelf.shown = i }; settle(400); if (i == 2 || i == 3) shot("02-tab$i"); if (i == 2) { tap("盖住中文"); shot("02-roots-hidden"); compose.onAllNodes(hasEnd("中文盖住了")).onFirst().performClick(); settle(400); shot("02-roots-peek"); tap("盖住中文") } }; compose.runOnUiThread { shelf.shown = 0 }; settle(400)
        val field = compose.onAllNodes(hasSetTextAction()).onFirst(); field.performTextInput("took place"); settle(1500); shot("03-search"); tap("清除"); compose.onAllNodes(hasSetTextAction()).onFirst().performTextInput("放弃"); settle(1500); shot("04-chinese"); tap("清除")
        tap("必考词 Unit 1，67 词"); shot("05-unit"); compose.onAllNodes(starts("添加 ")).onFirst().performClick(); settle(300)
        compose.runOnUiThread { shelf.cover("list", Cover.chinese) }; settle(); shot("06-unit-chinese-hidden"); compose.runOnUiThread { shelf.cover("list", Cover.english) }; settle(); shot("07-unit-english-hidden"); compose.runOnUiThread { shelf.cover("list", Cover.none) }; settle()
        val before = shelf.deck.cards.size
        if (device != "tablet") { compose.runOnUiThread { shelf.go(Route.Word(book.index("object")!!, Source.Unit(1))) }; settle(1500); shot("08-word"); compose.runOnUiThread { shelf.cover("word", Cover.chinese) }; settle(); shot("09-word-chinese-hidden"); compose.runOnUiThread { shelf.cover("word", Cover.english) }; settle(); shot("10-word-english-hidden"); compose.runOnUiThread { shelf.cover("word", Cover.none) }; settle(); back() }
        assertEquals("hiding must not touch the word sheet", before, shelf.deck.cards.size); back()
        tap("背单词"); shot("20-study"); val first = shelf.deck.cards[0]
        for (i in 0..2) { compose.onAllNodes(starts("标记忘了 ")).onFirst().performClick(); settle(300) }; assertEquals(3, shelf.deck.forgotten.size)
        tap("忘了的词，3 个"); shot("21-forgotten"); tap("第二批"); compose.runOnUiThread { shelf.cover("study", Cover.chinese) }; settle(); shot("22-meaning-hidden"); compose.runOnUiThread { shelf.cover("study", Cover.none) }; settle()
        tap("第一批"); tap("选意思"); shot("23-pick"); val card = book.card(shelf.deck.cards[0])!!; tap("${card.title}，打开词条"); assertEquals(Route.Word(card.index, null, false), shelf.path.last()); shot("23-pick-opened"); back(); assertEquals("still choosing", 1, compose.onAllNodes(hasContentDescription("选好了")).fetchSemanticsNodes().size); val bit = book.bits(card.id)[0]; tap("${card.title} ${bit.text}"); assertTrue(bit.id in shelf.deck.picks[card.id]!!.bits); tap("自己写 ${card.title}"); compose.onAllNodes(hasSetTextAction()).onFirst().performTextInput("自己写的"); settle(400); shot("24-own"); tap("写好了"); tap("自己写 ${card.title}"); compose.onAllNodes(hasSetTextAction()).onFirst().performTextInput("再写一个"); tap("写好了"); assertEquals(listOf("自己写的", "再写一个"), shelf.deck.picks[card.id]!!.words); shot("24-own-two"); book.bits(shelf.deck.cards[2]).take(2).forEach { tap("${book.card(shelf.deck.cards[2])!!.title} ${it.text}") }; assertEquals(2, shelf.deck.picks[shelf.deck.cards[2]]!!.bits.size); tap("选好了"); shot("25-picked")
        assertTrue(book.card(card.id, shelf.deck.picks[card.id])!!.meaning.endsWith("自己写的；再写一个"))
        tap("打乱全部单词"); assertNotEquals(first, shelf.deck.cards[0]); assertEquals(3, shelf.deck.forgotten.size); shot("26-shuffled")
        cards()
        tap("添加单词"); compose.onAllNodes(hasSetTextAction()).onFirst().performTextInput("1. ferry 渡船\n2. took place\nzzzz, make\nWe received a letter"); settle(1200); shot("27-import"); back(); back()
        compose.runOnUiThread { shelf.go(Route.Word(book.index("make")!!, null)) }; settle(1500); shot("30-make"); assertEquals("make", shelf.recent.first()); back(); shot("31-home-recent")
        sync()
    }

    /** Sides, what stays uncovered, the place kept, and the cards. */
    private fun cards() {
        val book = shelf.book!!; tap("盖住意思"); val row = shelf.deck.cards[1]; compose.onAllNodes(starts(book.card(row, shelf.deck.picks[row])!!.title + "，意思盖住了")).onFirst().performClick(); settle(400); assertTrue(shelf.peeks(row, "study.chinese"))
        tap("更多"); compose.onAllNodes(androidx.compose.ui.test.hasText("单词放右边")).onFirst().performClick(); settle(400); tap("更多"); compose.onAllNodes(androidx.compose.ui.test.hasText("标记放右边")).onFirst().performClick(); settle(400); shot("50-sides")
        back(); tap("背单词"); assertTrue(shelf.peeks(row, "study.chinese")); shot("51-still-uncovered"); tap("盖住意思"); assertFalse("turning it off covers them for the next time", shelf.peeks(row, "study.chinese"))
        compose.onAllNodes(androidx.compose.ui.test.hasScrollAction()).let { all -> all[all.fetchSemanticsNodes().size - 1] }.performScrollToIndex(40); settle(400); val left = shelf.places.rows["study.0"]; assertEquals(shelf.deck.cards[40], left); tap("第二批"); assertEquals(shelf.deck.cards[100], shelf.places.rows["study.1"]); tap("第一批"); assertEquals(left, shelf.places.rows["study.0"]); shot("52-place-kept")
        back(); tap("背单词"); assertEquals(left, shelf.places.rows["study.0"]); tap("第一批"); assertEquals(shelf.deck.cards[0], shelf.places.rows["study.0"])
        tap("卡片"); shot("53-card"); val list = "study.0"; assertNull(shelf.drills[list])
        fun run() = shelf.drills.getValue(list)
        compose.onRoot().performTouchInput { click(center) }; settle(); val first = run().current!!; assertTrue(run().shown); shot("54-card-turned"); compose.onRoot().performTouchInput { click(center) }; settle(); assertEquals(1, run().done); assertFalse(first in run().left)
        val second = run().current!!; compose.onRoot().performTouchInput { swipe(center, center + Offset(width * 0.3f, 0f), 160) }; settle(); assertEquals("swiped: back after four", 4, run().left.indexOf(second)); assertEquals(1, run().done)
        compose.onRoot().performTouchInput { down(center); moveBy(Offset(-60.dp.toPx(), 0f)) }; settle(200); shot("55-card-dragged"); compose.onRoot().performTouchInput { up() }; settle(); assertEquals("a small push is nothing", 1, run().lapses.size)
        tap("撤回"); assertEquals(second, run().current); assertTrue(run().lapses.isEmpty()); val kept = run(); tap("打开词条"); back(); assertEquals(kept, run()); back(); tap("卡片"); assertEquals(kept, run()); shot("56-card-kept")
        compose.runOnUiThread { var r = run(); while (r.left.size > 1) r = r.pass(); shelf.keep(r, list) }; settle(); repeat(2) { compose.onRoot().performTouchInput { click(center) }; settle() }; assertNull(run().current); shot("57-all-passed"); tap("再来一遍"); assertEquals(100, run().left.size); assertEquals(0, run().done)
        compose.onRoot().performTouchInput { click(center) }; settle(); tap("重置"); shot("58-reset"); compose.onAllNodes(androidx.compose.ui.test.hasText("重置")).onFirst().performClick(); settle(); assertTrue(run().isFresh); back(); back()
        compose.runOnUiThread { shelf.shown = 2 }; settle(400); val root = book.families.first { it.kind == Kind.root }; compose.runOnUiThread { shelf.go(Route.Listing(Source.Family(root.id))) }; settle(); shot("59-root"); tap("卡片"); repeat(1) { compose.onRoot().performTouchInput { click(center) }; settle() }; shot("60-root-card"); assertTrue(shelf.drills.getValue("family." + root.name).shown); back(); back(); compose.runOnUiThread { shelf.shown = 0 }; tap("背单词")
        tap("更多"); compose.onAllNodes(androidx.compose.ui.test.hasText("单词放左边")).onFirst().performClick(); settle(400)
    }

    /** Against the real server code running on this computer, after Tests/sync has left an iPhone's sheet there. */
    private fun sync() {
        val local = System.getenv("CIDIAN_SITE")
        if (local == null) { tap("登录同步"); shot("40-account"); return }
        val straight = shelf.sync.net; shelf.sync.net = Sync.Net { method, address, token, body -> straight.call(method, address.replace(Regex("https://[^/]+"), local), token, body) }
        val removed = System.getenv("CIDIAN_REMOVED"); val own = shelf.deck; assertTrue(removed in own.cards)
        tap("登录同步"); shot("40-account"); val fields = compose.onAllNodes(hasSetTextAction())
        fields[0].performTextInput(System.getenv("CIDIAN_NAME") ?: "pair"); fields[1].performTextInput("wrong"); settle(300); tap("登录"); until("no answer to a wrong password") { shelf.sync.account == null && compose.onAllNodes(androidx.compose.ui.test.hasText("账号或密码不对。")).fetchSemanticsNodes().isNotEmpty() }; shot("41-wrong")
        fields[1].performTextClearance(); fields[1].performTextInput("pass-word-123"); settle(300); tap("登录"); until("not synced") { shelf.sync.state is Sync.State.Done && !shelf.ledger!!.dirty }; settle(); shot("42-synced")
        val deck = shelf.deck; assertFalse("the iPhone removed it", removed in deck.cards); assertEquals("marks of both", 6, deck.forgotten.size); assertTrue(deck.picks.values.any { it.own == "苹果上写的" } && deck.picks.values.any { it.own == "自己写的；再写一个" })
        back(); tap("背单词"); compose.onAllNodes(starts("标记忘了 ")).onFirst().performClick(); settle(2500); until("the mark did not go up") { !shelf.ledger!!.dirty && shelf.sync.state is Sync.State.Done }; shot("43-study-after")
        java.io.File("build/deck.json").writeText(Site.json.encodeToString(cidian.core.Deck.serializer(), shelf.deck))
    }
    private fun until(what: String, done: () -> Boolean) { repeat(100) { if (done()) return; settle(200) }; shot("99-stuck"); fail("$what: ${(shelf.sync.state as? Sync.State.Failed)?.why ?: shelf.sync.state}") }
}
