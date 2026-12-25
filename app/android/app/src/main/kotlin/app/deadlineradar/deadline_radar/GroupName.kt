package app.deadlineradar.deadline_radar

/** Finds the group that the title of a notification names. */
object GroupName {
    /** "CSE-B (3 messages)" without the count. */
    fun withoutCount(title: String) = title.replace(Regex("""\s*\(\d+ \p{L}[^()]*\)$"""), "").trim()

    /**
     * The id of the chosen group. WhatsApp may write "CSE-B", "CSE-B (3
     * messages)" or "CSE-B: Priya", and the name of an export has "_" where the
     * group has a sign that files cannot have. [seen] are the exact names of
     * groups, and [hasSender] says that the title may end with a person.
     */
    fun find(title: String, chosen: Map<String, String>, seen: List<String>, hasSender: Boolean): String? {
        val short = withoutCount(title)
        val names = linkedSetOf(title, short)
        if (hasSender) for (name in listOf(title, short)) {
            var end = name.lastIndexOf(": ")
            while (end > 0) {
                names += withoutCount(name.substring(0, end))
                end = name.lastIndexOf(": ", end - 1)
            }
        }
        for (name in names) {
            chosen.entries.firstOrNull { it.value.trim() == name }?.let { return it.key }
        }
        for (name in names) {
            val plain = plain(name)
            if (plain.isEmpty()) continue
            chosen.entries.firstOrNull { plain(it.value) == plain && it.value.trim() !in seen }?.let { return it.key }
        }
        return null
    }

    private fun plain(name: String) = name.filter { it.isLetterOrDigit() }.lowercase()
}
