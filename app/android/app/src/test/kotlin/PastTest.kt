package app.deadlineradar.deadline_radar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PastTest {
    @Test
    fun aTapOpensAndASwipeSweeps() {
        assertEquals(Past.OPENED, Past.stateFor(1))
        assertEquals(Past.SWEPT, Past.stateFor(2))
        assertEquals("clear all", Past.SWEPT, Past.stateFor(3))
    }

    @Test
    fun whatTheAppRemovedIsNotCalledRead() {
        assertEquals(Past.TAKEN_BACK, Past.stateFor(8))
        assertEquals(Past.TAKEN_BACK, Past.stateFor(19))
    }

    @Test
    fun aNotificationGoesTheWayOfItsGroup() {
        assertEquals(Past.SWEPT, Past.stateFor(12, 2))
        assertEquals(Past.OPENED, Past.stateFor(12, 1))
        assertEquals(Past.TAKEN_BACK, Past.stateFor(12, 8))
        assertEquals(Past.TAKEN_BACK, Past.stateFor(12, 12))
        assertEquals(Past.TAKEN_BACK, Past.stateFor(12))
        assertEquals("its own way counts first", Past.OPENED, Past.stateFor(1, 2))
    }

    @Test
    fun aSnoozedOneComesBack() = assertNull(Past.stateFor(18))

    @Test
    fun oneTimeCodesAreFound() {
        for (text in listOf(
            "123456 is your OTP for login. Do not share it.",
            "Your OTP is 4821",
            "G-482913 is your Google verification code.",
            "Your code: 482 913",
            "Use 48291 to verify your account",
            "Dear customer, OTP for txn of Rs 500 at SHOP is 918273",
            "WhatsApp code 123-456. Don't share this code",
        )) assertTrue(text, Past.hasCode("VM-ABCDEF", text))
        assertTrue("in the title", Past.hasCode("Your code is 482913", "Tap to copy"))
    }

    @Test
    fun ordinaryMessagesAreNoCodes() {
        for (text in listOf(
            "Priya: OS record naalaiku 5 manikku submit pannunga",
            "Rs 2500 debited from your account on 05-01-2027",
            "Meeting code 482913, join by 5",
            "CS8601 exam, hall code 1204",
            "Call me when you are free",
        )) assertFalse(text, Past.hasCode("CSE-B", text))
    }

    @Test
    fun theLongestTextIsKept() {
        assertEquals("Subject\nand all of it", Past.body("Subject", "Subject\nand all of it", emptyList()))
        assertEquals("one\ntwo", Past.body("2 new", "", listOf("one", "two")))
        assertEquals(2000, Past.body("x".repeat(5000), "", emptyList()).length)
    }

    @Test
    fun theLimitIsInDays() = assertEquals(0L, Past.limit(7L * 24 * 60 * 60 * 1000, 7))
}
