import app.deadlineradar.deadline_radar.Alarm
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AlarmTest {
    private val first = Alarm("os", "cse", "OS record", "Due today, 5 pm", 0, true)
    private val minute = Alarm.MINUTE

    @Test
    fun nobodyStopsItSoItRingsOnceMoreAndThenNoMore() {
        val second = first.unanswered(minute)!!
        assertEquals(6 * minute, second.at)
        assertNull(second.unanswered(second.at))
    }

    @Test
    fun aTryNeverComesBack() = assertNull(first.copy(round = 0).unanswered(0))

    @Test
    fun againRingsTenMinutesLaterAndCountsAsTheFirst() {
        val again = first.copy(round = 2).again(minute)
        assertEquals(11 * minute, again.at)
        assertEquals(1, again.round)
    }

    @Test
    fun afterAnHourOffItIsNotRungAnyMore() {
        assertFalse(first.isOver(59 * minute))
        assertTrue(first.isOver(61 * minute))
    }

    @Test
    fun whatIsDoneIsDroppedButAGroupThatCouldNotBeReadIsKept() {
        val other = first.copy(deadline = "fee", group = "mail")
        assertEquals(emptyList<Alarm>(), Alarm.still(listOf(first, other), emptySet(), emptySet()))
        assertEquals(listOf(other), Alarm.still(listOf(first, other), emptySet(), setOf("mail")))
        assertEquals(listOf(first), Alarm.still(listOf(first, other), setOf("os"), emptySet()))
    }

    @Test
    fun severalAtOnceShareATitle() =
        assertEquals("OS record and 1 more", Alarm.title(listOf(first, first.copy(deadline = "fee"))))
}
