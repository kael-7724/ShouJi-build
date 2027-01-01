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
    val cards by icon("M7 2h10M5 6h14M5 10h14a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2H5a2 2 0 0 1 -2 -2v-8a2 2 0 0 1 2 -2z")
    /** Letters that dance, or stand still. */
    val lively by icon("M9.937 15.500A2 2 0 0 0 8.500 14.063l-6.135 -1.582a.5 .5 0 0 1 0 -.962L8.500 9.936A2 2 0 0 0 9.937 8.500l1.582 -6.135a.5 .5 0 0 1 .963 0L14.063 8.500A2 2 0 0 0 15.500 9.937l6.135 1.581a.5 .5 0 0 1 0 .964L15.500 14.063a2 2 0 0 0 -1.437 1.437l-1.582 6.135a.5 .5 0 0 1 -.963 0zM20 3v4M22 5h-4M4 17v2M5 18H3")
    val undo by icon("M9 14 4 9l5-5M4 9h10.5a5.5 5.5 0 0 1 0 11H11")
    val reset by icon("M3 12a9 9 0 1 0 9 -9a9.750 9.750 0 0 0 -6.740 2.740L3 8M3 3v5h5")
    val swap by icon("M8 3 4 7l4 4M4 7h16M16 21l4-4-4-4M20 17H4")
    val circle by icon("M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0")
    /** The app's own letter, as on the launch screen of the iPhone app. */
    val mark by lazy { ImageVector.Builder(defaultWidth = 100.dp, defaultHeight = 100.dp, viewportWidth = 100f, viewportHeight = 100f).addPath(addPathNodes(MARK), pathFillType = PathFillType.EvenOdd, fill = SolidColor(Color.Black)).build() }
}
private const val MARK = "M7.303 100C4.694 98.057 2.245 95.901 0 93.555L-0 8.223C0.314 7.908 0.631 7.597 0.952 7.29C3.798 4.562 6.914 2.127 10.231 0L92.646 0C93.463 0.564 94.262 1.154 95.042 1.772C96.818 3.18 98.491 4.729 100 6.415V47.317C98.311 48.879 96.415 50.216 94.384 51.294C91.914 52.605 89.246 53.533 86.511 54.121C83.771 54.71 80.963 54.96 78.159 54.973C75.312 54.986 72.469 54.756 69.689 54.133C64.241 52.912 59.036 50.182 55.515 45.831C54.653 44.766 53.892 43.603 53.296 42.378C52.682 41.115 52.243 39.785 51.713 38.458C51.223 37.234 50.657 36.013 49.784 35.093C48.926 34.188 47.773 33.575 46.527 33.336C45.254 33.092 43.885 33.237 42.615 33.633C41.295 34.044 40.082 34.725 39.103 35.653C38.165 36.544 37.442 37.663 37.016 38.882C36.567 40.168 36.449 41.566 36.512 42.946C36.639 45.731 37.507 48.442 38.816 50.889C40.154 53.39 41.954 55.615 43.976 57.607C47.97 61.541 52.828 64.565 58.059 66.584C63.296 68.605 68.906 69.62 74.5 69.8C77.3 69.89 80.096 69.772 82.917 69.613C83.045 69.605 83.174 69.598 83.302 69.591C85.974 69.438 88.662 69.285 91.232 69.87C93.9 70.477 96.44 71.879 98.42 73.811C98.996 74.372 99.524 74.978 100 75.621V93.803C99.414 94.682 98.766 95.524 98.081 96.332C96.968 97.646 95.759 98.867 94.473 100H7.303Z"
