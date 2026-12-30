package app.deadlineradar.deadline_radar

import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/** One deadline of the widget. [minute] is after midnight, or null without a time. */
data class Next(val id: String, val title: String, val day: LocalDate, val minute: Int?, val isSure: Boolean) {
    /** The moment it is over. */
    val end: LocalDateTime
        get() = if (minute == null) day.plusDays(1).atStartOfDay() else day.atStartOfDay().plusMinutes(minute.toLong())
}

/** What the widget says, worked out when it is drawn: "tomorrow" is another day by then. */
object NextRows {
    private val date = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH)

    fun ahead(all: List<Next>, now: LocalDateTime): List<Next> = all.filter { it.end.isAfter(now) }.sortedBy { it.end }

    fun due(next: Next, now: LocalDateTime): String {
        val today = now.toLocalDate()
        val day = when (next.day) {
            today -> "Today"
            today.plusDays(1) -> "Tomorrow"
            else -> next.day.format(date)
        }
        val time = next.minute?.let { ", ${time(it)}" }.orEmpty()
        return "$day$time${if (next.isSure) "" else ", not certain"}"
    }

    private fun time(minute: Int): String {
        val hour = minute / 60
        val rest = if (minute % 60 == 0) "" else ":%02d".format(minute % 60)
        return "${if (hour % 12 == 0) 12 else hour % 12}$rest ${if (hour < 12) "am" else "pm"}"
    }

    fun month(day: LocalDate): String = day.format(DateTimeFormatter.ofPattern("MMM", Locale.ENGLISH))

    /** When what it says changes by itself: at midnight, or when one is over. */
    fun changesAt(all: List<Next>, now: LocalDateTime): LocalDateTime =
        (ahead(all, now).map { it.end } + now.toLocalDate().plusDays(1).atStartOfDay()).min()

    /** How many rows fit into [height] dp, below the heading. */
    fun rowsIn(height: Int): Int = ((height - 44) / 48).coerceIn(1, 5)
}
