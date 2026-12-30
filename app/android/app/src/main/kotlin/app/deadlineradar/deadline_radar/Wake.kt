package app.deadlineradar.deadline_radar

/** One message in a notification. [mark] stays the same when it is shown again. */
class Said(val name: String, val text: String, val isGroup: Boolean, val time: Long, val mark: String) {
    companion object {
        /** When it was sent. Mail apps show a mail again hours later, and that is no new one. */
        fun sent(told: Long, posted: Long) = if (told in 1..posted) told else posted
    }
}

/** Whose message, or which words, call the student like an alarm. */
data class Wake(
    val id: String,
    val app: String,
    /** A person, a group or the sender of a mail. Empty for anyone. */
    val from: String,
    /** Words in the message. Empty for any message. */
    val word: String,
    val rings: Boolean,
    val vibrates: Boolean,
    /** What was sent before the student chose this does not count. */
    val since: Long,
) {
    fun isOf(app: String) = app == this.app || app in WHATSAPPS && this.app in WHATSAPPS

    /** [name] is who the notification is from, [text] what it says. */
    fun isMeant(name: String, text: String, isGroup: Boolean): Boolean {
        if (from.isBlank() && word.isBlank()) return false
        if (from.isNotBlank()) {
            // "Amma" is not the group "Amma's family", but may be "Amma home".
            val isFrom = if (isGroup) words(name) == words(from) && name.isNotBlank() else holds(name, from, isWhole = true)
            if (!isFrom) return false
        }
        return word.isBlank() || holds(text, word, isWhole = false)
    }

    /** The marks of what is new for this in [said], when [known] was heard before. */
    fun new(said: List<Said>, known: Collection<String>): List<String> = said
        .filter { it.time > since && isMeant(it.name, it.text, it.isGroup) }
        .map { "$id:${it.mark}" }.filter { it !in known }.distinct()

    fun alarm(appName: String, isMail: Boolean, now: Long) = Alarm(
        deadline = "$GROUP:$id",
        group = GROUP,
        title = from.ifBlank { "\"$word\"" },
        body = if (isMail) "New mail in $appName" else "New message in $appName",
        at = now,
        rings = rings,
        vibrates = vibrates,
    )

    companion object {
        const val GROUP = "wake"
        val WHATSAPPS = setOf("com.whatsapp", "com.whatsapp.w4b")

        /** After it called, the next messages do not call again for this long. */
        const val QUIET = 5 * Alarm.MINUTE

        /** Of [waiting], what still may ring when only the rules [ids] are left. */
        fun still(waiting: List<Alarm>, ids: Set<String>) =
            waiting.filter { it.group != GROUP || it.deadline.removePrefix("$GROUP:") in ids }

        fun isQuiet(rang: Long, now: Long) = now - rang in 0 until QUIET

        /** With the marks, or a Tamil word falls apart at each vowel sign. */
        private val gap = Regex("""[^\p{L}\p{M}\p{N}]+""")

        private fun words(text: String) = text.lowercase().split(gap).filter { it.isNotEmpty() }.joinToString(" ")

        private fun holds(text: String, part: String, isWhole: Boolean): Boolean {
            val wanted = words(part)
            // Only signs, such as a name that is one emoji.
            if (wanted.isEmpty()) return text.contains(part.trim())
            return " ${words(text)} ".contains(if (isWhole) " $wanted " else " $wanted")
        }
    }
}
