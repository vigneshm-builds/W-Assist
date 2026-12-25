import app.deadlineradar.deadline_radar.GroupName
import org.junit.Assert.assertEquals
import org.junit.Test

class GroupNameTest {
    private val chosen = mapOf("1" to "CSE-B", "2" to "CSE", "3" to "OS_DBMS 2027", "4" to "Notes: Sem 3", "5" to "🎓🎓")

    @Test
    fun findsTheGroup() {
        for ((title, id) in listOf(
            "CSE-B" to "1", "CSE-B (3 messages)" to "1", "CSE-B: Priya" to "1", "CSE-B (2 messages): Priya" to "1",
            "CSE" to "2", "CSE: Priya" to "2", "OS/DBMS 2027" to "3", "Notes: Sem 3" to "4", "Notes: Sem 3: Arun" to "4",
            "🎓🎓" to "5", "CSE-B Hostel" to null, "CSE-C" to null, "Priya" to null, "🎉" to null, "Notes: Priya" to null, "CSE (2023)" to null,
        )) assertEquals(title, id, GroupName.find(title, chosen, emptyList(), hasSender = true))
    }

    @Test
    fun keepsOtherGroupsApart() {
        assertEquals(null, GroupName.find("CSE-B: Lab", chosen, emptyList(), hasSender = false))
        // "CSE-B" is a group of its own, so "CSE B" is another.
        assertEquals(null, GroupName.find("CSE B", chosen, listOf("CSE-B", "CSE B"), hasSender = false))
    }
}
