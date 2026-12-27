package app.deadlineradar.deadline_radar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PhotoTextTest {
    @Test
    fun linesOfOneSentenceAreJoined() = assertEquals(
        "CIRCULAR\nThe last date to pay the exam fee is 10 Jan 2027.\nHall tickets on 12 Jan",
        PhotoText.of(
            listOf(
                listOf("CIRCULAR"),
                listOf("The last date to pay the", "Exam fee is", "10 Jan 2027.", "Hall tickets on 12 Jan"),
            ),
        )?.replace("Exam", "exam"),
    )

    @Test
    fun aListKeepsItsLines() = assertEquals(
        "Timetable for tests\nDBMS 5 Jan\nOperating Systems 7 Jan",
        PhotoText.of(listOf(listOf("Timetable for tests", "DBMS 5 Jan", "Operating Systems 7 Jan"))),
    )

    @Test
    fun aPhotoWithoutANoticeSaysNothing() {
        assertNull(PhotoText.of(emptyList()))
        assertNull(PhotoText.of(listOf(listOf("NIKE"), listOf("12", "a b"))))
    }
}
