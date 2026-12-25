import app.deadlineradar.deadline_radar.MailNotice
import app.deadlineradar.deadline_radar.MailNotice.Mail
import org.junit.Assert.assertEquals
import org.junit.Test

class MailNoticeTest {
    private fun read(title: String?, text: String?, big: String? = null, lines: List<String> = emptyList()) =
        MailNotice.read(title, text, big, lines)

    @Test
    fun findsTheMailInEachLayout() {
        val mail = listOf(Mail("College Office", "Exam fee\nPay before 12 Jan."))
        assertEquals(mail, read("College Office", "Exam fee", "Exam fee\nPay before 12 Jan."))
        assertEquals(mail, read("College Office", "Exam fee", "Pay before 12 Jan."))
        assertEquals(mail, read("College Office", "Exam fee\nPay before 12 Jan."))
        assertEquals(mail, read("College Office", null, "Exam fee\nPay before 12 Jan."))
        assertEquals(mail, read("College Office", "Exam fee", "Exam fee Pay before 12 Jan."))
        assertEquals(listOf(Mail("College Office", "Exam fee")), read("College Office", "Exam fee"))
        assertEquals(
            listOf(Mail("College Office", "Exam fee"), Mail("Zoho", "Interview: round 2")),
            read("2 new messages", "a@b.com", null, listOf("College Office  Exam fee", "Zoho  Interview: round 2", "+3 more")),
        )
    }

    @Test
    fun skipsWhatIsNoMail() {
        assertEquals(emptyList<Mail>(), read("5 new messages", "a@b.com"))
        assertEquals(emptyList<Mail>(), read("Gmail", "Sending message..."))
        assertEquals(emptyList<Mail>(), read(null, "Exam fee"))
        assertEquals(emptyList<Mail>(), read("College Office", null))
        assertEquals(emptyList<Mail>(), read("Gmail", "Checking for new mail…"))
        assertEquals(1, read("Exam Cell", "Updating the exam schedule: maths moved to 5 Jan").size)
        assertEquals(1, read("Exam Cell", "Exam fee", null, listOf("no separator")).size)
        assertEquals(1, read("5 new exam rules", "Read them").size)
    }

    @Test
    fun findsTheAccount() {
        assertEquals("me.two@college.edu", MailNotice.account(listOf(null, "Inbox", "Me.Two@college.edu")))
        assertEquals("a@b.com", MailNotice.account(listOf("0|com.google.android.gm|g:a@b.com:inbox")))
        assertEquals("", MailNotice.account(listOf(null, "Work")))
    }

    @Test
    fun knowsCodes() {
        for (text in listOf(
            "Your OTP\nUse it to log in", "Login\n482913 is your verification code", "Bank\nYour access code is 482913", "Bank\nOTP for the payment is 4821",
            "New sign-in on Windows\nWas it you?", "Verify your email address", "Reset your password",
        )) assertEquals(text, true, MailNotice.isCode(Mail("X", text)))
        for (text in listOf(
            "Electricity bill\nRs 1240 due on 12 Jan. Never share your OTP with anyone.", "Exam fee\nPay 1500 before 12 Jan",
            "Source code review\nDue 12 Jan 2027", "Interview\nThe meeting id is 48213377",
            "Interview with TCS\nJoin Zoom, Passcode: 123456", "Your booking\nConfirmation code 482913",
        )) assertEquals(text, false, MailNotice.isCode(Mail("X", text)))
    }
}
