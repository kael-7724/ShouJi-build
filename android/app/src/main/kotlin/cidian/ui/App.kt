package cidian.ui

import android.app.Activity
import android.app.Application
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import cidian.core.Lexicon
import kotlinx.coroutines.delay

class App : Application() {
    val shelf by lazy { Shelf(this) }
    override fun onCreate() { super.onCreate(); Face.assets = assets }
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(SystemBarStyle.auto(0, 0), SystemBarStyle.auto(0, 0))
        if (android.os.Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false
        val shelf = (application as App).shelf; shelf.open()
        setContent { Root(shelf) }
    }
    override fun onStart() { super.onStart(); (application as App).shelf.sync.watch(true) }
    override fun onStop() { super.onStop(); (application as App).shelf.finish(); (application as App).shelf.sync.watch(false) }
}

/** Where a list of words comes from. */
sealed interface Source {
    data class Unit(val id: Int) : Source
    data class Family(val id: Int) : Source
    /** The name this list goes by in what the app remembers. */
    fun name(book: Lexicon) = when (this) { is Unit -> "unit.$id"; is Family -> "family." + book.families[id].name }
    companion object {
        fun named(name: String, book: Lexicon): Source? = if (name.startsWith("unit.")) name.drop(5).toIntOrNull()?.takeIf { book.unit(it) != null }?.let(::Unit) else if (name.startsWith("family.")) book.families.indexOfFirst { it.name == name.drop(7) }.takeIf { it >= 0 }?.let(::Family) else null
    }
    fun words(book: Lexicon) = when (this) { is Unit -> book.unit(id)?.w.orEmpty(); is Family -> book.families.getOrNull(id)?.words.orEmpty() }
}
sealed interface Route {
    data object Home : Route
    data class Listing(val source: Source) : Route
    /** A word, and the list it was opened from, if any: then the neighbours are a swipe away. */
    data class Word(val index: Int, val from: Source?, val lookup: Boolean = true) : Route
    data object Study : Route
    data class Cards(val list: DrillList) : Route
    data object Import : Route
    data object Account : Route
}

@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun Root(shelf: Shelf) {
    val dark = isSystemInDarkTheme(); if (Ink.dark != dark) Ink.dark = dark
    val view = LocalView.current; Haptic.view = view
    SideEffect { (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view).run { isAppearanceLightStatusBars = !dark; isAppearanceLightNavigationBars = !dark } } }
    val scheme = (if (dark) darkColorScheme() else lightColorScheme()).copy(primary = Ink.text, onPrimary = Ink.paper, surface = Ink.raised, onSurface = Ink.text, surfaceContainer = Ink.raised, surfaceContainerHigh = Ink.raised, onSurfaceVariant = Ink.text, background = Ink.paper, outline = Ink.line)
    val density = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density, density.fontScale.coerceIn(0.85f, 1.3f))) {
        MaterialTheme(scheme) {
            BoxWithConstraints(Modifier.fillMaxSize().background(Ink.paper).semantics { testTagsAsResourceId = true }) {
                val bars = WindowInsets.statusBars.union(WindowInsets.displayCutout).asPaddingValues()
                val room = Room(maxWidth >= 840.dp, bars.calculateTopPadding(), WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding())
                CompositionLocalProvider(LocalRoom provides room) {
                    Crossfade(shelf.book, animationSpec = tween(300), label = "open") { book ->
                        if (book == null) Box(Modifier.fillMaxSize(), Alignment.Center) { Glyph(Icons.mark, 64.dp) } else Pages(shelf, book)
                    }
                    Notice(shelf)
                }
            }
        }
    }
}

@Composable
private fun Pages(shelf: Shelf, book: Lexicon) {
    val path = shelf.path; val holder = rememberSaveableStateHolder()
    BackHandler(path.size > 1) { shelf.back() }
    // The depth tells forward from back; each page keeps its scroll place until it is left for good.
    AnimatedContent(path.size to path.last(), Modifier.fillMaxSize(), transitionSpec = {
        val forward = if (targetState.first >= initialState.first) 1 else -1
        (slideInHorizontally(tween(280)) { it / 7 * forward } + fadeIn(tween(220))) togetherWith (slideOutHorizontally(tween(280)) { -it / 7 * forward } + fadeOut(tween(160)))
    }, label = "page") { (depth, route) ->
        holder.SaveableStateProvider("$depth $route") {
            Box(Modifier.fillMaxSize().background(Ink.paper)) {
                when (route) {
                    Route.Home -> Home(shelf, book)
                    is Route.Listing -> ListScreen(shelf, book, route.source)
                    is Route.Word -> WordScreen(shelf, book, route)
                    Route.Study -> StudyScreen(shelf, book)
                    is Route.Cards -> DrillScreen(shelf, book, route.list)
                    Route.Import -> ImportScreen(shelf, book)
                    Route.Account -> AccountScreen(shelf)
                }
            }
        }
    }
}

@Composable
private fun Notice(shelf: Shelf) {
    var shown by remember { mutableStateOf("") }; val text = shelf.notice
    LaunchedEffect(text) { if (text != null) { shown = text; delay(2600); shelf.notice = null } }
    Box(Modifier.fillMaxSize().padding(bottom = LocalRoom.current.bottom + 84.dp), Alignment.BottomCenter) {
        AnimatedVisibility(text != null, enter = fadeIn() + slideInVertically { it / 2 }, exit = fadeOut() + slideOutVertically { it / 2 }) { Txt(shown, Modifier.background(Ink.text, CircleShape).padding(horizontal = 18.dp, vertical = 11.dp), size = 14f, color = Ink.paper) }
    }
}
