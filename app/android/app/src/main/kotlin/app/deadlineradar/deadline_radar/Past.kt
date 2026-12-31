package app.deadlineradar.deadline_radar

/** The rules of the notification history, without Android. */
object Past {
    const val WAITING = 0
    const val OPENED = 1
    const val SWEPT = 2
    const val TAKEN_BACK = 3

    /** Gone while the listener was off, so nobody knows how. */
    const val UNKNOWN = 4

    // From NotificationListenerService.
    private const val CLICK = 1
    private const val CANCEL = 2
    private const val CANCEL_ALL = 3
    private const val WITH_GROUP = 12
    private const val SNOOZED = 18

    /**
     * What became of a notification that Android removed for [reason], in a
     * group whose own line was removed for [groupReason]. Null when it comes back.
     */
    fun stateFor(reason: Int, groupReason: Int? = null): Int? = when (reason) {
        CLICK -> OPENED
        CANCEL, CANCEL_ALL -> SWEPT
        SNOOZED -> null
        WITH_GROUP -> if (groupReason == null || groupReason == WITH_GROUP) TAKEN_BACK else stateFor(groupReason)
        else -> TAKEN_BACK
    }

    private val number = Regex("""\b(?:[A-Z]{1,3}-)?\d(?:[ -]?\d){3,7}\b""")
    private val codeWord = Regex(
        """\b(?:otp|codes?|passcode|password|pin|tan|verif\w*|2fa|authenticat\w*)\b""", RegexOption.IGNORE_CASE,
    )
    private val otherUse = Regex(
        """\b(?:meet(?:ing)?|zoom|teams|webex|exam|test|class|course|subject|pnr|ticket|pin ?code|room|coupon|promo|off)\b""",
        RegexOption.IGNORE_CASE,
    )

    /** Whether it looks like a one-time code. When in doubt it does: such a line is not kept. */
    fun hasCode(title: String, text: String): Boolean {
        val all = "$title\n$text"
        if (MailNotice.isCode(MailNotice.Mail(title, all)) || MailNotice.isCode(MailNotice.Mail(title, text))) return true
        return number.containsMatchIn(all) && codeWord.containsMatchIn(all) && !otherUse.containsMatchIn(all)
    }

    /** The longest of what the notification holds. */
    fun body(text: String, big: String, lines: List<String>): String =
        listOf(text, big, lines.joinToString("\n")).map { it.trim() }.maxBy { it.length }.take(2000)

    /** Everything sent before this is deleted. */
    fun limit(now: Long, days: Int) = now - days * 24L * 60 * 60 * 1000
}
