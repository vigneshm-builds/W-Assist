import app.deadlineradar.deadline_radar.Alarm
import app.deadlineradar.deadline_radar.Said
import app.deadlineradar.deadline_radar.Wake
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WakeTest {
    private fun wake(from: String = "", word: String = "", app: String = "com.whatsapp") =
        Wake("1", app, from, word, rings = true, vibrates = false, since = 0)

    @Test
    fun aPersonIsFoundByTheNameInTheContacts() {
        val priya = wake(from = "priya")
        assertTrue(priya.isMeant("Priya", "Hi", isGroup = false))
        assertTrue(priya.isMeant("Priya \uD83C\uDF38 EEE", "Hi", isGroup = false))
        assertFalse(priya.isMeant("Priyanka", "Hi", isGroup = false))
        assertFalse(priya.isMeant("Ravi", "Priya is here", isGroup = false))
    }

    @Test
    fun aGroupNeedsItsWholeName() {
        assertFalse(wake(from = "Amma").isMeant("Amma family", "Hi", isGroup = true))
        assertTrue(wake(from = "amma family").isMeant("Amma Family \uD83C\uDFE1", "Hi", isGroup = true))
    }

    @Test
    fun wordsAreFoundAtTheStartOfAWordAndBothMustFit() {
        val placement = wake(from = "Placement", word = "interview")
        assertTrue(placement.isMeant("Placement Cell", "Interviews tomorrow", isGroup = false))
        assertFalse(placement.isMeant("Placement Cell", "Lunch tomorrow", isGroup = false))
        assertFalse(placement.isMeant("Library", "Interview books", isGroup = false))
        assertTrue(wake(word = "urgent").isMeant("Anyone", "URGENT: call me", isGroup = false))
        assertFalse(wake(word = "urgent").isMeant("Anyone", "insurgent", isGroup = false))
    }

    @Test
    fun namesInTamilAndOfOneSignWork() {
        assertTrue(wake(from = "அம்மா").isMeant("அம்மா", "", isGroup = false))
        assertFalse(wake(from = "அம்மா").isMeant("அப்பா", "", isGroup = false))
        assertTrue(wake(from = "\u2764").isMeant("\u2764", "", isGroup = false))
        assertFalse(wake(from = "\u2764").isMeant("Ravi", "", isGroup = false))
    }

    @Test
    fun aMailShownAgainTheNextDayDoesNotCallAgain() {
        val hour = 60 * Alarm.MINUTE
        assertEquals(5 * hour, Said.sent(5 * hour, 30 * hour))
        assertEquals("without a time of its own", 30 * hour, Said.sent(0, 30 * hour))
        val mail = Said("Placement Cell", "Interview", false, 5 * hour, "m")
        val rule = wake(from = "Placement")
        assertEquals(listOf("1:m"), rule.new(listOf(mail), emptySet()))
        assertEquals(emptyList<String>(), rule.new(listOf(mail), setOf("1:m")))
        assertEquals("older than the choice", emptyList<String>(), rule.copy(since = 6 * hour).new(listOf(mail), emptySet()))
    }

    @Test
    fun aDeletedMessageDoesNotCallAgain() {
        val known = wake(from = "Priya").new(listOf(Said("Priya", "Hi", false, 7, "t7")), emptySet())
        val deleted = Said("Priya", "This message was deleted", false, 7, "t7")
        assertEquals(emptyList<String>(), wake(from = "Priya").new(listOf(deleted), known))
    }

    @Test
    fun whatIsRemovedDoesNotRingOnceMore() {
        val gone = wake(from = "Priya").alarm("WhatsApp", false, 5)
        val stays = wake(from = "Ravi").copy(id = "2").alarm("WhatsApp", false, 5)
        val deadline = Alarm("os", "cse", "OS record", "Due today", 0, true)
        assertEquals(listOf(stays, deadline), Wake.still(listOf(gone, stays, deadline), setOf("2")))
    }

    @Test
    fun nothingChosenNeverCalls() = assertFalse(wake().isMeant("Priya", "Hi", isGroup = false))

    @Test
    fun bothKindsOfWhatsAppAreOne() {
        assertTrue(wake().isOf("com.whatsapp.w4b"))
        assertFalse(wake().isOf("com.google.android.gm"))
    }

    @Test
    fun itIsQuietForFiveMinutesAfterItCalled() {
        assertTrue(Wake.isQuiet(1000, 1000 + 4 * Alarm.MINUTE))
        assertFalse(Wake.isQuiet(1000, 1000 + 5 * Alarm.MINUTE))
        assertFalse("the clock was set back", Wake.isQuiet(9_000_000, 1000))
    }

    @Test
    fun theAlarmNamesThePersonAndNeverTheMessageAndOutlivesTheList() {
        val alarm = wake(from = "Priya").alarm("WhatsApp", isMail = false, now = 5)
        assertEquals("Priya", alarm.title)
        assertEquals("New message in WhatsApp", alarm.body)
        assertTrue(alarm.rings && !alarm.vibrates)
        assertEquals(listOf(alarm), Alarm.still(listOf(alarm), emptySet(), emptySet()))
    }
}
