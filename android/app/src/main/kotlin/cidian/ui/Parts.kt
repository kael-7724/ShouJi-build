package cidian.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import cidian.core.Sample

/** A solid strip over the text. */
fun Modifier.covered(on: Boolean) = composed {
    val a by animateFloatAsState(if (on) 1f else 0f, tween(180), label = "cover"); val strip = Ink.track; val round = with(androidx.compose.ui.platform.LocalDensity.current) { 8.dp.toPx() }
    (if (on) Modifier.clearAndSetSemantics { } else Modifier).drawWithContent { if (a < 1f) drawContent(); if (a > 0f) drawRoundRect(strip.copy(alpha = a), cornerRadius = CornerRadius(round)) }
}

/** Hides the English or the Chinese, floating at the bottom of a page. */
@Composable fun CoverBar(cover: Cover, modifier: Modifier = Modifier, sheet: Boolean = false, flipped: Boolean = false, onChange: (Cover) -> Unit) = CoverSwitch(cover, modifier.floating(CircleShape).padding(5.dp), sheet, flipped, onChange)
/** The two buttons on their own. The dark half of the picture is the half that gets covered: left and right on the word sheet, top and bottom where the Chinese stands under the English. [flipped]: the words stand on the right. */
@Composable fun CoverSwitch(cover: Cover, modifier: Modifier = Modifier, sheet: Boolean = false, flipped: Boolean = false, onChange: (Cover) -> Unit) = Row(modifier, Arrangement.spacedBy(2.dp)) {
    for (kind in if (flipped) listOf(Cover.chinese, Cover.english) else listOf(Cover.english, Cover.chinese)) {
        val on = cover == kind; val first = kind == Cover.english; val name = if (sheet) (if (first) "盖住单词" else "盖住意思") else if (first) "盖住英文" else "盖住中文"
        Box(Modifier.size(58.dp, 40.dp).press { Haptic.tap(); onChange(if (on) Cover.none else kind) }.background(if (on) Ink.text else androidx.compose.ui.graphics.Color.Transparent, CircleShape).semantics { selected = on; contentDescription = name }, Alignment.Center) {
            Glyph(if (sheet) (if (first != flipped) Icons.coverLeft else Icons.coverRight) else if (first) Icons.coverTop else Icons.coverBottom, 23.dp, if (on) Ink.paper else Ink.text)
        }
    }
}
@Composable fun RoundButton(icon: ImageVector, label: String, faint: Boolean = false, on: Boolean = false, onClick: () -> Unit) = Box(Modifier.size(50.dp).press(onClick = onClick, scale = 0.9f).floating(CircleShape).then(if (on) Modifier.background(Ink.text, CircleShape) else Modifier).semantics { contentDescription = label; if (on) selected = true }, Alignment.Center) { Glyph(icon, 20.dp, if (on) Ink.paper else if (faint) Ink.soft.copy(alpha = 0.4f) else Ink.text) }

/** The bar at the top of a page: back, a title in the middle, and the page's own buttons. */
@Composable fun TopBar(title: String, note: String? = null, onBack: (() -> Unit)?, tag: String? = null, buttons: @Composable RowScope.() -> Unit = {}) =
    Box(Modifier.fillMaxWidth().padding(top = LocalRoom.current.top).height(56.dp).padding(horizontal = 6.dp)) {
        if (onBack != null) IconButton(Icons.back, "返回", Modifier.align(Alignment.CenterStart), size = 48.dp, onClick = onBack)
        Column(Modifier.align(Alignment.Center).padding(horizontal = 104.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            if (title.isNotEmpty()) Txt(title, size = 18f, font = Face.headline(18f), lines = 1)
            if (note != null) Txt(note, (if (tag != null) Modifier.semantics { contentDescription = "$tag $note" } else Modifier), size = 12f, color = Ink.soft, lines = 1)
        }
        Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically, content = buttons)
    }

/** One tap puts a word on the sheet, another takes it off. */
@Composable fun AddButton(shelf: Shelf, card: String) {
    val inside = card in shelf.owned
    IconButton(if (inside) Icons.check else Icons.plus, if (inside) "$card 已在单词表" else "添加 $card", color = if (inside) Ink.soft else Ink.text, size = 46.dp) { Haptic.tap(); shelf.change { if (inside) it.remove(card) else it.add(listOf(card)) } }
}

@Composable fun Rule(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(0.7.dp).background(Ink.line))
@Composable fun Caption(text: String, line: Boolean = true) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Txt(text, size = 13f, color = Ink.soft); if (line) Rule() }
@Composable fun Chip(text: String, onClick: (() -> Unit)? = null) = Box((if (onClick != null) Modifier.press(onClick = onClick) else Modifier).height(28.dp).background(Ink.tile, CircleShape).padding(horizontal = 11.dp), Alignment.Center) { Txt(text, size = 13f, weight = 500, lines = 1) }

/** The marked part in bold ink, the rest a step softer. */
@Composable fun marked(text: String, bold: SpanStyle) = buildAnnotatedString { for ((piece, on) in Sample.pieces(text)) if (on) withStyle(bold.copy(color = Ink.text)) { append(piece) } else append(piece) }

@Composable fun Menu(open: Boolean, onClose: () -> Unit, items: List<Triple<ImageVector, String, () -> Unit>>) =
    DropdownMenu(open, onClose, shape = RoundedCornerShape(18.dp), containerColor = Ink.raised) { for ((icon, name, act) in items) DropdownMenuItem({ Txt(name, size = 15f) }, { onClose(); act() }, leadingIcon = { Glyph(icon, 18.dp) }) }

@Composable fun Ask(title: String, note: String? = null, yes: String, onClose: () -> Unit, onYes: () -> Unit) = AlertDialog(onClose, containerColor = Ink.raised, shape = RoundedCornerShape(24.dp),
    title = { Txt(title, size = 18f, font = Face.song, leading = 1.45f) }, text = note?.let { { Txt(it, size = 14f, color = Ink.soft) } },
    confirmButton = { Box(Modifier.height(44.dp).press { onClose(); onYes() }.background(Ink.text, CircleShape).padding(horizontal = 20.dp), Alignment.Center) { Txt(yes, size = 15f, weight = 600, color = Ink.paper) } },
    dismissButton = { Box(Modifier.height(44.dp).press(onClick = onClose).border(1.dp, Ink.line, CircleShape).padding(horizontal = 20.dp), Alignment.Center) { Txt("取消", size = 15f) } })
