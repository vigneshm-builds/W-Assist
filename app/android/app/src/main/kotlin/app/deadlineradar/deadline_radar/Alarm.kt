package app.deadlineradar.deadline_radar

/** One time at which the phone rings or vibrates until the student stops it. */
data class Alarm(
    val deadline: String,
    val group: String,
    val title: String,
    val body: String,
    val at: Long,
    val rings: Boolean,
    /** 0 when it is only tried, 1 the first time, 2 when nobody stopped that. */
    val round: Int = 1,
    val vibrates: Boolean = true,
) {
    /** What follows when nobody stopped it for a minute: once more, then no more. */
    fun unanswered(now: Long): Alarm? = if (round == 1) copy(at = now + 5 * MINUTE, round = 2) else null

    fun again(now: Long): Alarm = copy(at = now + 10 * MINUTE, round = 1)

    /** Too long ago to ring now, as when the phone was off. */
    fun isOver(now: Long) = now - at > 60 * MINUTE

    companion object {
        const val MINUTE = 60_000L

        /** Of [old], what still counts when [kept] are the deadlines with an alarm
         *  and nothing is known now of the groups in [unknown]. A call for a
         *  person has no deadline and stays. */
        fun still(old: List<Alarm>, kept: Set<String>, unknown: Set<String>) =
            old.filter { it.deadline in kept || it.group in unknown || it.group == Wake.GROUP }

        fun title(ringing: List<Alarm>) =
            ringing.first().title + if (ringing.size > 1) " and ${ringing.size - 1} more" else ""
    }
}
