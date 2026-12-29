package cidian.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** The way to the account; a dot says that signing in again is needed. */
@Composable fun AccountButton(shelf: Shelf, modifier: Modifier = Modifier) = Box(modifier) {
    IconButton(Icons.person, if (shelf.sync.account == null) "登录同步" else "账号") { shelf.go(Route.Account) }
    if (shelf.sync.expired) Box(Modifier.align(Alignment.TopEnd).padding(9.dp).size(7.dp).background(Ink.text, CircleShape))
}

/** Signing in, and afterwards how the syncing is going. */
@Composable
fun AccountScreen(shelf: Shelf) {
    val sync = shelf.sync; val room = LocalRoom.current
    Column(Modifier.fillMaxSize().imePadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        TopBar("同步", null, shelf::back)
        Column(Modifier.widthIn(max = 420.dp).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp).padding(top = 20.dp, bottom = room.bottom + 24.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
            if (sync.account != null && !sync.expired) Signed(shelf) else SignIn(sync)
        }
    }
}

@Composable
private fun SignIn(sync: Sync) {
    var name by rememberSaveable { mutableStateOf(sync.account?.name.orEmpty()) }; var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }; var problem by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope(); val focus = LocalFocusManager.current; val ready = name.isNotBlank() && password.isNotEmpty() && !busy
    fun go() {
        if (!ready) return; focus.clearFocus(); busy = true; problem = null
        scope.launch { try { sync.signIn(name, password); password = "" } catch (e: Sync.Trouble) { problem = e.message; Haptic.no() } finally { busy = false } }
    }
    Txt(if (sync.expired) "登录过期了，重新登录就会接着同步" else "用“手迹”的账号登录", size = 15f, color = Ink.soft, leading = 1.6f, align = TextAlign.Center); Box(Modifier.height(4.dp))
    Box(Modifier.fillMaxWidth().background(Ink.tile, RoundedCornerShape(15.dp)).padding(horizontal = 16.dp)) { Field(name, { name = it }, "账号", Modifier.fillMaxWidth(), KeyboardOptions(KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Next), KeyboardActions(onNext = { focus.moveFocus(FocusDirection.Down) }), bare = true) }
    Box(Modifier.fillMaxWidth().background(Ink.tile, RoundedCornerShape(15.dp)).padding(horizontal = 16.dp)) { Field(password, { password = it }, "密码", Modifier.fillMaxWidth(), KeyboardOptions(KeyboardCapitalization.None, autoCorrectEnabled = false, keyboardType = KeyboardType.Password, imeAction = ImeAction.Go), KeyboardActions(onGo = { go() }), hidden = PasswordVisualTransformation(), bare = true) }
    SolidButton("登录", Modifier.padding(top = 4.dp).fillMaxWidth(), ready || busy, busy, ::go)
    Txt(problem ?: "登录后，单词表、忘记标记和选的意思会在手机和平板之间保持一致", Modifier.padding(top = 6.dp), size = 14f, color = if (problem != null) Ink.text else Ink.soft, leading = 1.6f, align = TextAlign.Center)
}

@Composable
private fun Signed(shelf: Shelf) {
    val sync = shelf.sync; var leaving by remember { mutableStateOf(false) }; val deck = shelf.deck
    Txt(sync.account?.name.orEmpty(), Modifier.padding(bottom = 8.dp), size = 22f, weight = 600)
    Column(Modifier.fillMaxWidth().background(Ink.tile, RoundedCornerShape(18.dp)).padding(horizontal = 18.dp)) {
        listOf("单词表" to "${deck.cards.size} 词", "忘了" to "${deck.forgotten.size} 词", "选过意思" to "${deck.picks.size} 词").forEachIndexed { i, (what, much) ->
            if (i > 0) Rule(); Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).semantics(true) { contentDescription = "$what $much" }, Arrangement.SpaceBetween, Alignment.CenterVertically) { Txt(what, size = 16f); Txt(much, size = 15f, color = Ink.soft) }
        }
    }
    val state = sync.state
    Txt(when (state) { is Sync.State.Working -> "正在同步"; is Sync.State.Done -> "${SimpleDateFormat("HH:mm", Locale.CHINA).format(Date(state.at))} 已同步"; is Sync.State.Failed -> state.why; Sync.State.Idle -> " " }, Modifier.padding(vertical = 8.dp), size = 14f, color = if (state is Sync.State.Failed) Ink.text else Ink.soft, leading = 1.5f, align = TextAlign.Center)
    SolidButton("立即同步", Modifier.fillMaxWidth(), state !is Sync.State.Working) { Haptic.tap(); sync.run() }
    Box(Modifier.fillMaxWidth().height(48.dp).press { leaving = true }, Alignment.Center) { Txt("退出登录", size = 15f, color = Ink.soft) }
    if (leaving) Ask("退出登录？", "单词表会留在这台设备上，只是不再同步。", "退出", { leaving = false }) { sync.signOut() }
}
