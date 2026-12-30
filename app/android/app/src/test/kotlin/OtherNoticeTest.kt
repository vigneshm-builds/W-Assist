import app.deadlineradar.deadline_radar.MailNotice
import app.deadlineradar.deadline_radar.OtherNotice
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class OtherNoticeTest {
    @Test
    fun theTitleAndTheLongestTextAreKept() = assertEquals(
        MailNotice.Mail("Classroom", "New assignment: OS record\nDue 8 Jan, 5 pm. Upload one file."),
        OtherNotice.read("Classroom", "New assignment: OS record", "Due 8 Jan", "Due 8 Jan, 5 pm. Upload one file."),
    )

    @Test
    fun theNameOfTheAppIsNotRepeated() =
        assertEquals("Fees are due on 9 Jan", OtherNotice.read("Campus", "Campus", "Fees are due on 9 Jan", null)?.text)

    @Test
    fun whatSaysNothingIsLeft() {
        assertNull(OtherNotice.read("Campus", "Campus", "3 new messages", null))
        assertNull(OtherNotice.read("Campus", "Campus", " ", null))
        assertNull(OtherNotice.read("Campus", "Syncing", "Please wait", null))
    }

    @Test
    fun aCodeIsSeenInOtherAppsToo() =
        assertTrue(MailNotice.isCode(OtherNotice.read("Bank", "Bank", "Your OTP is 482913", null)!!))

    @Test
    fun musicAndCallsAreNotRead() {
        assertTrue(OtherNotice.isRunning("transport"))
        assertTrue(OtherNotice.isRunning("call"))
        assertFalse(OtherNotice.isRunning(null))
        assertFalse(OtherNotice.isRunning("reminder"))
    }

    @Test
    fun aChatHasOneIdWhateverTheCount() = assertEquals(
        "chat:org.telegram.messenger:CSE-B",
        OtherNotice.chatId("org.telegram.messenger", OtherNotice.chatName("CSE-B (4 messages)")!!),
    )
}
