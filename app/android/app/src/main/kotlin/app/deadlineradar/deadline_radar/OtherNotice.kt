package app.deadlineradar.deadline_radar

/** Finds what an app that is neither WhatsApp nor a mail app says. */
object OtherNotice {
    /** Of these only chats matter. Their other notifications are likes and calls. */
    val CHAT_APPS = setOf(
        "com.instagram.android",
        "org.telegram.messenger",
        "org.telegram.messenger.web",
        "com.facebook.orca",
        "org.thoughtcrime.securesms",
        "com.snapchat.android",
        "com.discord",
    )

    /** Kinds of notifications that tell how something runs, not what to do. */
    private val running = setOf("transport", "progress", "service", "call", "alarm", "navigation", "sys", "stopwatch", "location_sharing", "workout")

    fun isRunning(category: String?) = category in running

    fun chatId(app: String, name: String) = "chat:$app:$name"

    /** The name of the chat that a title names, or null. */
    fun chatName(title: String?): String? = title?.let(GroupName::withoutCount)?.takeIf { it.isNotEmpty() }

    /** What it says, from the app called [label]. Null when that is nothing. */
    fun read(label: String, title: String?, text: String?, big: String?): MailNotice.Mail? {
        val short = text.orEmpty().trim()
        val long = big.orEmpty().trim()
        val body = if (long.length > short.length) long else short
        val head = title.orEmpty().trim()
        if (body.isEmpty() || MailNotice.saysNothing(short) || MailNotice.saysNothing(head)) return null
        return MailNotice.Mail(label, if (head.isEmpty() || head == label) body else "$head\n$body")
    }
}
