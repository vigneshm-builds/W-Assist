package app.deadlineradar.deadline_radar

/** Finds the mail in the notification of a mail app. Their layouts differ. */
object MailNotice {
    val APPS = listOf(
        "com.google.android.gm",
        "com.microsoft.office.outlook",
        "com.yahoo.mobile.client.android.mail",
        "com.samsung.android.email.provider",
    )

    /** Stands for a mail with a one-time code, whose words are never kept. */
    const val CODE = "\u0000code"

    /** [text] is the subject, then the preview on the next lines. */
    data class Mail(val sender: String, val text: String)

    private val address = Regex("""[\w.+%-]+@[\w-]+(?:\.[\w-]+)+""")

    /** "5 new messages" and what the app says about its own work. */
    private val noMail = Regex(
        """^\W*(?:\d+\+? (?:new|more|unread)?\s*(?:messages?|e-?mails?|mails?|conversations?)""" +
            """|(?:sending|syncing|checking|downloading|updating|connecting)""" +
            """(?: (?:for )?(?:new )?(?:messages?|e-?mails?|mails?|inbox|account|attachments?))?""" +
            """|(?:message|e-?mail|mail) (?:sent|not sent|deleted|archived)""" +
            """|couldn.t (?:send|sync)(?: (?:the )?(?:message|e-?mail|mail|account))?)\W*$""",
        RegexOption.IGNORE_CASE,
    )

    fun saysNothing(text: String) = noMail.matches(text)

    private const val NAMES = "otp|one[- ]?time (?:password|passcode|pin|code)|" +
        "(?:verification|security|login|log[- ]in|sign[- ]?in|authentication) code"
    private val codeSubject = Regex(
        """\b(?:$NAMES|new (?:sign|log)[- ]?in|(?:sign|log)[- ]?in (?:attempt|alert|from)|""" +
            """verify your (?:e-?mail|account|identity)|(?:reset|change) your password|password reset)\b""",
        RegexOption.IGNORE_CASE,
    )
    private val codeText = Regex(
        """\b(?:$NAMES)\b[^.\n]{0,40}?\b\d{4,8}\b|\b\d{4,8}\b (?:is|as) (?:your|the) [^.\n]{0,40}?\b(?:$NAMES|code|password)\b""",
        RegexOption.IGNORE_CASE,
    )

    /** A code too, unless it opens a meeting or belongs to a booking. */
    private val otherCode = Regex("""\b(?:passcode|(?:access|confirmation) code)\b[^.\n]{0,40}?\b\d{4,8}\b""", RegexOption.IGNORE_CASE)
    private val hasUse = Regex(
        """\b(?:meet(?:ing)?|zoom|teams|webex|join|interview|test|exam|assessment|class|webinar|booking|pnr|ticket|order|appointment)\b""",
        RegexOption.IGNORE_CASE,
    )

    fun read(title: String?, text: String?, big: String?, lines: List<String>): List<Mail> {
        val sender = title.orEmpty().trim()
        val short = text.orEmpty().trim()
        val long = big.orEmpty().trim()
        val listed = lines.mapNotNull(::ofLine)
        if (listed.isNotEmpty()) return listed
        if (sender.isEmpty() || noMail.matches(sender) || noMail.matches(short)) return emptyList()
        val subject = short.lineSequence().first().trim()
        val rest = when {
            long.isEmpty() || long == short -> short.substringAfter('\n', "")
            subject.isNotEmpty() && long.startsWith(subject) -> long.substring(subject.length)
            else -> if (subject.isEmpty()) long.substringAfter('\n', "") else long
        }.trim()
        val first = subject.ifEmpty { long.lineSequence().first().trim() }
        if (first.isEmpty()) return emptyList()
        return listOf(Mail(sender, if (rest.isEmpty()) first else "$first\n$rest"))
    }

    /** "Sender  Subject", as the lines of several mails in one notification. */
    private fun ofLine(line: String): Mail? {
        val parts = line.trim().split(Regex("""\s{2,}|\t|: | [-\u2013\u2014] """), 2).map { it.trim() }
        if (parts.size < 2 || parts.any { it.isEmpty() } || noMail.matches(line)) return null
        return Mail(parts[0], parts[1])
    }

    /** The address the mail came to, from wherever the app shows it. */
    fun account(hints: List<String?>): String =
        hints.firstNotNullOfOrNull { hint -> hint?.let(address::find)?.value }?.lowercase().orEmpty()

    fun isCode(mail: Mail): Boolean {
        val subject = mail.text.substringBefore('\n')
        return codeSubject.containsMatchIn(subject) || codeText.containsMatchIn(mail.text) ||
            otherCode.containsMatchIn(mail.text) && !hasUse.containsMatchIn(mail.text)
    }
}
