package app.deadlineradar.deadline_radar

import android.app.Notification
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.service.notification.StatusBarNotification
import java.time.Instant
import java.time.ZoneId
import org.json.JSONArray

/**
 * Compares each notification with what the student chose to be woken for. Of a
 * message only a mark is kept, so that it calls once. Only used on the main thread.
 */
object Waking {
    fun set(context: Context, json: String) {
        if (json == store(context).getString(RULES, null)) return
        store(context).edit().putString(RULES, json).commit()
        Alarms.keepWakes(context, rules(context).map { it.id }.toSet())
    }

    fun forget(context: Context) = store(context).edit().clear().apply()

    /** [isLoneSummary]: a summary of a mail app that has no mails beside it. */
    fun hear(context: Context, sbn: StatusBarNotification, isLoneSummary: Boolean) {
        val rules = rules(context).filter { it.isOf(sbn.packageName) }
        if (rules.isEmpty() || sbn.isOngoing) return
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0 && !isLoneSummary) return
        if (OtherNotice.isRunning(notification.category)) return
        val now = System.currentTimeMillis()
        val store = store(context)
        val known = store.getString(MARKS, "").orEmpty().split(' ').filter { it.isNotEmpty() }
        val marks = known.toMutableList()
        val calls = mutableListOf<Alarm>()
        val change = store.edit()
        val said = said(sbn)
        for (rule in rules) {
            val new = rule.new(said, marks)
            if (new.isEmpty()) continue
            marks += new
            if (Wake.isQuiet(store.getLong(RANG + rule.id, 0), now)) continue
            change.putLong(RANG + rule.id, now)
            calls += rule.alarm(label(context, sbn.packageName), sbn.packageName in MailNotice.APPS, now)
        }
        if (marks.size == known.size) return
        change.putString(MARKS, marks.takeLast(300).joinToString(" ")).commit()
        if (calls.isNotEmpty()) Alarms.call(context, calls)
    }

    @Suppress("DEPRECATION")
    private fun said(sbn: StatusBarNotification): List<Said> {
        val extras = sbn.notification.extras
        fun text(key: String) = extras.getCharSequence(key)?.toString()?.trim().orEmpty()
        val sent = Said.sent(sbn.notification.`when`, sbn.postTime)
        val day = Instant.ofEpochMilli(sent).atZone(ZoneId.systemDefault()).toLocalDate()
        if (sbn.packageName in MailNotice.APPS) {
            val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.map { it.toString() }.orEmpty()
            return MailNotice.read(text(Notification.EXTRA_TITLE), text(Notification.EXTRA_TEXT), text(Notification.EXTRA_BIG_TEXT), lines)
                .map { Said(it.sender, it.text, false, sent, mark(it.sender, it.text.take(80), day)) }
        }
        val isGroup = extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION)
        val chat = text(Notification.EXTRA_CONVERSATION_TITLE)
        val title = text(Notification.EXTRA_TITLE)
        val name = GroupName.withoutCount(chat.ifEmpty { if (isGroup) title.substringBefore(": ") else title })
        val held = extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.filterIsInstance<Bundle>().orEmpty()
        if (held.isEmpty()) {
            val words = text(Notification.EXTRA_BIG_TEXT).ifEmpty { text(Notification.EXTRA_TEXT) }
            return listOf(Said(name, "$title $words", isGroup, sent, mark(name, words, day)))
        }
        // Without a sender it is the student's own answer.
        return held.filter { sender(it) != null }.map {
            val words = it.getCharSequence("text")?.toString().orEmpty()
            val time = it.getLong("time")
            // Not by its words: it can be changed or deleted later.
            Said(name, words, isGroup, time, mark(name, time))
        }
    }

    @Suppress("DEPRECATION")
    private fun sender(message: Bundle): CharSequence? =
        message.getCharSequence("sender") ?: if (Build.VERSION.SDK_INT < 28) {
            null
        } else {
            message.getParcelable<android.app.Person>("sender_person")?.name
        }

    private fun mark(vararg parts: Any) = Inbox.mark(parts.toList()).take(16)

    private fun label(context: Context, app: String): String = try {
        context.packageManager.getApplicationLabel(context.packageManager.getApplicationInfo(app, 0)).toString()
    } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
        "an app"
    }

    private fun rules(context: Context): List<Wake> {
        val all = JSONArray(store(context).getString(RULES, null) ?: return emptyList())
        return List(all.length()) { i ->
            val r = all.getJSONObject(i)
            Wake(
                r.getString("id"), r.getString("app"), r.getString("from"), r.getString("word"),
                rings = r.getString("how") != "vibrate", vibrates = r.getString("how") != "ring", since = r.getLong("since"),
            )
        }
    }

    private fun store(context: Context) = context.getSharedPreferences("wake", Context.MODE_PRIVATE)

    private const val RULES = "rules"
    private const val MARKS = "marks"
    private const val RANG = "rang:"
}
