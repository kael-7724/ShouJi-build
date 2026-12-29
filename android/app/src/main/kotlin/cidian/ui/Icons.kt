package cidian.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

private fun icon(path: String) = lazy {
    ImageVector.Builder(defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
        .addPath(addPathNodes(path), stroke = SolidColor(Color.Black), strokeLineWidth = 1.7f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round).build()
}

/** A page with one half dark: the half that gets covered. */
private fun half(dark: String) = lazy {
    ImageVector.Builder(defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
        .addPath(addPathNodes("M5 5h14a2.5 2.5 0 0 1 2.5 2.5v9a2.5 2.5 0 0 1 -2.5 2.5H5a2.5 2.5 0 0 1 -2.5 -2.5v-9A2.5 2.5 0 0 1 5 5z"), stroke = SolidColor(Color.Black), strokeLineWidth = 1.7f, strokeLineJoin = StrokeJoin.Round)
        .addPath(addPathNodes(dark), fill = SolidColor(Color.Black)).build()
}

/** Written by android/tools/icons.mjs from lucide (ISC licence). */
object Icons {
    val book by icon("M12 5v16M20.001 19A2 2 0 0 0 22 17V5a2 2 0 0 0 -1.999 -2L16 3.002A5 5 0 0 0 12 5a5 5 0 0 0 -4 -2H4a2 2 0 0 0 -2 2v12a2 2 0 0 0 1.999 2H8a5 5 0 0 1 4 2 5 5 0 0 1 4 -2z")
    val person by icon("M19 21v-2a4 4 0 0 0 -4 -4H9a4 4 0 0 0 -4 4v2M8 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0")
    val coverLeft by half("M12 5H5a2.5 2.5 0 0 0 -2.5 2.5v9A2.5 2.5 0 0 0 5 19h7z")
    val coverRight by half("M12 5h7a2.5 2.5 0 0 1 2.5 2.5v9A2.5 2.5 0 0 1 19 19h-7z")
    val coverTop by half("M2.5 12V7.500A2.5 2.5 0 0 1 5 5h14a2.5 2.5 0 0 1 2.5 2.500V12z")
    val coverBottom by half("M2.5 12v4.500A2.5 2.5 0 0 0 5 19h14a2.5 2.5 0 0 0 2.5 -2.500V12z")
    val plus by icon("M5 12h14M12 5v14")
    val trash by icon("M10 11v6M14 11v6M19 6v14a2 2 0 0 1 -2 2H7a2 2 0 0 1 -2 -2V6M3 6h18M8 6V4a2 2 0 0 1 2 -2h4a2 2 0 0 1 2 2v2")
    val speaker by icon("M11 4.702a.705 .705 0 0 0 -1.203 -.498L6.413 7.587A1.4 1.4 0 0 1 5.416 8H3a1 1 0 0 0 -1 1v6a1 1 0 0 0 1 1h2.416a1.4 1.4 0 0 1 .997 .413l3.383 3.384A.705 .705 0 0 0 11 19.298zM16 9a5 5 0 0 1 0 6M19.364 18.364a9 9 0 0 0 0 -12.728")
    val copy by icon("M10 8h10a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-10a2 2 0 0 1 -2 -2v-10a2 2 0 0 1 2 -2zM4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2")
    val more by icon("M11 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0M18 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0M4 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0")
    val close by icon("M18 6 6 18M6 6l12 12")
    val go by icon("M5 12h14M12 5l7 7-7 7")
    val back by icon("M12 19l-7-7 7-7M19 12H5")
    val paste by icon("M11 14h10M16 4h2a2 2 0 0 1 2 2v1.344M17 18l4-4-4-4M8 4H6a2 2 0 0 0 -2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 1.793 -1.113M9 2h6a1 1 0 0 1 1 1v2a1 1 0 0 1 -1 1h-6a1 1 0 0 1 -1 -1v-2a1 1 0 0 1 1 -1z")
    val chevron by icon("M9 18l6-6-6-6")
    val search by icon("M21 21l-4.34-4.34M3 11a8 8 0 1 0 16 0a8 8 0 1 0 -16 0")
    val check by icon("M20 6 9 17l-5-5")
    val pencil by icon("M21.174 6.812a1 1 0 0 0 -3.986 -3.987L3.842 16.174a2 2 0 0 0 -.5 .83l-1.321 4.352a.5 .5 0 0 0 .623 .622l4.353-1.32a2 2 0 0 0 .83 -.497zM15 5l4 4")
    val choose by icon("M13 5h8M13 12h8M13 19h8M3 17l2 2 4-4M3 7l2 2 4-4")
    val shuffle by icon("M18 14l4 4-4 4M18 2l4 4-4 4M2 18h1.973a4 4 0 0 0 3.3 -1.7l5.454-8.6a4 4 0 0 1 3.3 -1.7H22M2 6h1.972a4 4 0 0 1 3.6 2.2M22 18h-6.041a4 4 0 0 1 -3.3 -1.8l-.359-.45")
    /** The app's own letter, as on the launch screen of the iPhone app. */
    val mark by lazy { ImageVector.Builder(defaultWidth = 100.dp, defaultHeight = 100.dp, viewportWidth = 1024f, viewportHeight = 1024f).addPath(addPathNodes(MARK), pathFillType = PathFillType.EvenOdd, fill = SolidColor(Color.Black)).build() }
}
private const val MARK = "M110 0H500C800 0 1024 200 1024 512C1024 824 800 1024 500 1024H110C40 1024 0 984 0 914V110C0 40 40 0 110 0ZM430 285C405 285 385 305 385 330V694C385 719 405 739 430 739H482C635 739 735 650 735 512C735 374 635 285 482 285Z"
