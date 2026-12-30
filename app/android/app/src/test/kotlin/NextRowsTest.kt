package app.deadlineradar.deadline_radar

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class NextRowsTest {
    private val monday = LocalDate.of(2027, 1, 4)
    private fun next(day: Long, minute: Int? = null, isSure: Boolean = true) =
        Next("$day", "x", monday.plusDays(day), minute, isSure)

    private fun at(hour: Int, minute: Int = 0): LocalDateTime = monday.atTime(hour, minute)

    @Test
    fun saysTheDayAsItIsWhenDrawn() {
        assertEquals("Today, 5 pm", NextRows.due(next(0, 17 * 60), at(9)))
        assertEquals("Tomorrow", NextRows.due(next(1), at(23, 59)))
        assertEquals("Today", NextRows.due(next(1), at(0).plusDays(1)))
        assertEquals("Fri 8 Jan, 12:05 am", NextRows.due(next(4, 5), at(9)))
        assertEquals("Fri 8 Jan, 12 pm, not certain", NextRows.due(next(4, 720, isSure = false), at(9)))
    }

    @Test
    fun leavesOutWhatIsOver() {
        val all = listOf(next(3), next(0), next(0, 9 * 60), next(0, 17 * 60), next(-1))
        assertEquals(listOf(17 * 60, null, null), NextRows.ahead(all, at(9)).map { it.minute })
        assertEquals(listOf(monday, monday.plusDays(3)), NextRows.ahead(all, at(17)).map { it.day })
    }

    @Test
    fun isDrawnAgainWhenItChanges() {
        val all = listOf(next(0, 17 * 60), next(2))
        assertEquals(at(17), NextRows.changesAt(all, at(9)))
        assertEquals(at(0).plusDays(1), NextRows.changesAt(all, at(17)))
        assertEquals(at(0).plusDays(1), NextRows.changesAt(emptyList(), at(17)))
    }

    @Test
    fun showsAsManyAsFit() {
        assertEquals(listOf(1, 1, 3, 5, 5), listOf(40, 110, 190, 290, 900).map(NextRows::rowsIn))
    }
}
