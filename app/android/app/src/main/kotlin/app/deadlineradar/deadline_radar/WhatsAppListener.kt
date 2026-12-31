package app.deadlineradar.deadline_radar

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.concurrent.Executors

/**
 * Keeps what the chosen groups, mail accounts and other apps say. All others are
 * dropped here, unread, unless the student turned the history on.
 */
class WhatsAppListener : NotificationListenerService() {
    override fun onListenerConnected() {
        running = this
        readAll()
    }

    override fun onListenerDisconnected() {
        if (running === this) running = null
    }

    override fun onDestroy() {
        if (running === this) running = null
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        history { keep(sbn) }
        if (sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) {
            // Some apps send only the line of a group.
            later.postDelayed({
                if (running === this && isAlone(sbn)) history { keep(sbn, isLoneSummary = true) }
            }, 5000)
        }
        wake(sbn, isLoneSummary = false)
        if (read(sbn, isSettled = false)) Updater.start(this)
        // The mails of a summary may come after it. Without any it is read itself.
        if (sbn.packageName in MailNotice.APPS && sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) {
            later.removeCallbacksAndMessages(sbn.key)
            later.postAtTime({
                if (running === this) {
                    if (!hasMails(sbn)) wake(sbn, isLoneSummary = true)
                    if (read(sbn, isSettled = true)) Updater.start(this)
                }
            }, sbn.key, SystemClock.uptimeMillis() + 5000)
        }
    }

    /** Whatever goes wrong here, the message is still read. */
    private fun history(work: History.() -> Unit) = try {
        History.of(this).work()
    } catch (e: RuntimeException) {
        Log.i("DeadlineRadar", "history: ${e.javaClass.simpleName}")
        Unit
    }

    /** Still there, with no notification beside it. */
    private fun isAlone(summary: StatusBarNotification): Boolean = try {
        activeNotifications.orEmpty().any { it.key == summary.key } && !hasMails(summary)
    } catch (_: SecurityException) {
        false
    }

    /** Whatever goes wrong here, the message is still read. */
    private fun wake(sbn: StatusBarNotification, isLoneSummary: Boolean) = try {
        Waking.hear(this, sbn, isLoneSummary)
    } catch (e: RuntimeException) {
        Log.i("DeadlineRadar", "not compared: ${e.javaClass.simpleName}")
        Unit
    }

    /** "Done" on a reminder is stored without the app. The widget has to learn of it. */
    override fun onNotificationRemoved(sbn: StatusBarNotification, ranking: RankingMap?, reason: Int) {
        history { removed(sbn, reason) }
        val isReminder = sbn.packageName == packageName && sbn.id ushr 28 == 0
        if (!isReminder || reason != REASON_APP_CANCEL || !NextWidget.isUsed(this)) return
        later.removeCallbacksAndMessages(packageName)
        later.postAtTime({ Updater.start(this) }, packageName, SystemClock.uptimeMillis() + 3000)
    }

    private val later = Handler(Looper.getMainLooper())

    private fun hasMails(summary: StatusBarNotification): Boolean = try {
        activeNotifications.orEmpty().any {
            it.packageName == summary.packageName && it.groupKey == summary.groupKey &&
                it.notification.flags and Notification.FLAG_GROUP_SUMMARY == 0
        }
    } catch (_: SecurityException) {
        true
    }

    /** What is in the status bar, for it may have come while this was off. */
    private fun readAll() {
        val waiting = try {
            activeNotifications.orEmpty()
        } catch (_: SecurityException) {
            return
        }
        history {
            compare(waiting.map { it.key }.toSet())
            for (sbn in waiting) keep(sbn)
        }
        if (waiting.count { read(it, isSettled = true) } > 0) Updater.start(this)
    }

    /** True when it held a new message of a chosen group. */
    @Suppress("DEPRECATION")
    private fun read(sbn: StatusBarNotification, isSettled: Boolean): Boolean {
        if (sbn.packageName in MailNotice.APPS) return readMail(sbn, isSettled)
        if (sbn.packageName != "com.whatsapp" && sbn.packageName != "com.whatsapp.w4b") return readOther(sbn)
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        val extras = notification.extras
        val conversation = extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
        val title = (conversation
            ?: extras.getCharSequence(Notification.EXTRA_TITLE))?.toString()?.trim() ?: return false
        val inbox = Inbox.of(this)
        // WhatsApp as a whole is turned off: not even the names are kept.
        if ("com.whatsapp" in inbox.mailOff) return false
        if (extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION)) {
            inbox.sawGroup(GroupName.withoutCount(title))
        }
        val groups = inbox.chosen.filterKeys { !it.startsWith("chat:") }
        val group = GroupName.find(title, groups, inbox.groupNames(), hasSender = conversation == null) ?: return false

        val held = extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.filterIsInstance<Bundle>().orEmpty()
        var isNew = false
        for (message in held) {
            val text = message.getCharSequence("text")?.toString() ?: continue
            val sender = personIn(message) ?: message.getCharSequence("sender")?.toString() ?: "You"
            if (inbox.add(group, sender, text, message.getLong("time"))) isNew = true
        }
        readPhotos(sbn, group, held)
        if (held.isEmpty()) {
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: return false
            val sender = title.substringAfterLast(": ", "").ifEmpty { "?" }
            isNew = inbox.add(group, sender, text, sbn.postTime)
        }
        return isNew
    }

    /** The photos that were read since the app started. */
    private val donePhotos = mutableSetOf<String>()

    /**
     * Reads the photos that WhatsApp shows in its notification. What they say is
     * kept as one more message of the same person.
     */
    @Suppress("DEPRECATION")
    private fun readPhotos(sbn: StatusBarNotification, group: String, held: List<Bundle>) {
        val photos = held.filter { it.getString("type")?.startsWith("image/") == true }
            .mapNotNull { message -> message.getParcelable<Uri>("uri")?.let { message to it } }
        for ((message, photo) in photos) {
            keep(group, message, "$photo ${message.getLong("time")}") { PhotoReader.read(this, photo) }
        }
        val picture = sbn.notification.extras.get(Notification.EXTRA_PICTURE) as? Bitmap
        val last = held.lastOrNull()
        if (photos.isEmpty() && picture != null && last != null) {
            keep(group, last, "picture ${last.getLong("time")}") { PhotoReader.read(picture) }
        }
        // How many, never what: to see whether this phone's WhatsApp shows them.
        val sign = held.count { it.getCharSequence("text")?.contains("\uD83D\uDCF7") == true }
        if (sign > 0) Log.i("DeadlineRadar", "photos: $sign said, ${photos.size} shown, picture ${picture != null}")
    }

    private fun keep(group: String, message: Bundle, mark: String, read: () -> String?) {
        if (!donePhotos.add("$group $mark")) return
        val sender = personIn(message) ?: message.getCharSequence("sender")?.toString() ?: "You"
        val time = message.getLong("time")
        photoWork.execute {
            // A photo that cannot be opened is left: the message says there is one.
            val text = try {
                read()
            } catch (e: Exception) {
                Log.i("DeadlineRadar", "photo not read: ${e.javaClass.simpleName}")
                null
            } ?: return@execute
            if (Inbox.of(this).add(group, sender, text, time)) later.post { Updater.start(this) }
        }
    }

    /** True when it held something new of another app that is read. */
    @Suppress("DEPRECATION")
    private fun readOther(sbn: StatusBarNotification): Boolean {
        val inbox = Inbox.of(this)
        val app = sbn.packageName
        if (app == packageName || app !in inbox.mailApps || sbn.isOngoing) return false
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        if (OtherNotice.isRunning(notification.category)) return false
        val extras = notification.extras
        if (extras.getInt(Notification.EXTRA_PROGRESS_MAX) > 0) return false
        fun said(key: String) = extras.getCharSequence(key)?.toString()
        val held = extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.filterIsInstance<Bundle>().orEmpty()
        val isChat = held.isNotEmpty() || notification.category == Notification.CATEGORY_MESSAGE
        if (!isChat) {
            if (app in OtherNotice.CHAT_APPS) return false
            val group = "mail:$app:"
            if (group in inbox.mailOff) return false
            val label = packageManager.getApplicationLabel(packageManager.getApplicationInfo(app, 0)).toString()
            val told = OtherNotice.read(
                label, said(Notification.EXTRA_TITLE), said(Notification.EXTRA_TEXT), said(Notification.EXTRA_BIG_TEXT),
            ) ?: return false
            val isCode = MailNotice.isCode(told)
            return inbox.addMail(group, told, sbn.postTime, isCode) && !isCode
        }
        val name = OtherNotice.chatName(said(Notification.EXTRA_CONVERSATION_TITLE) ?: said(Notification.EXTRA_TITLE)) ?: return false
        val chat = OtherNotice.chatId(app, name)
        // Only the name, so that the student can choose it.
        inbox.sawGroup(chat)
        if (chat !in inbox.chosen) return false
        var isNew = false
        fun keep(sender: String, text: String, sent: Long) {
            if (!MailNotice.isCode(MailNotice.Mail(sender, text)) && inbox.add(chat, sender, text, sent)) isNew = true
        }
        for (message in held) {
            val text = message.getCharSequence("text")?.toString() ?: continue
            keep(personIn(message) ?: message.getCharSequence("sender")?.toString() ?: "You", text, message.getLong("time"))
        }
        if (held.isEmpty()) said(Notification.EXTRA_TEXT)?.let { keep(name, it, sbn.postTime) }
        return isNew
    }

    /** True when it held a new mail of an account that is read. */
    private fun readMail(sbn: StatusBarNotification, isSettled: Boolean): Boolean {
        val inbox = Inbox.of(this)
        if (sbn.packageName !in inbox.mailApps) return false
        val notification = sbn.notification
        if (sbn.isOngoing) return false
        // Each mail has a notification of its own beside the summary, mostly.
        val isSummary = notification.flags and Notification.FLAG_GROUP_SUMMARY != 0
        if (isSummary && (!isSettled || hasMails(sbn))) return false
        val extras = notification.extras
        fun said(key: String) = extras.getCharSequence(key)?.toString()
        val account = MailNotice.account(
            listOf(
                said(Notification.EXTRA_SUB_TEXT), said(Notification.EXTRA_SUMMARY_TEXT), said(Notification.EXTRA_INFO_TEXT),
                sbn.groupKey, notification.channelId, sbn.tag,
            ),
        )
        val group = "mail:${sbn.packageName}:$account"
        if (group in inbox.mailOff) return false
        val mails = MailNotice.read(
            said(Notification.EXTRA_TITLE), said(Notification.EXTRA_TEXT), said(Notification.EXTRA_BIG_TEXT),
            extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.map { it.toString() }.orEmpty(),
        )
        val sent = notification.`when`.takeIf { it > 0 && it <= sbn.postTime } ?: sbn.postTime
        var isNew = false
        for (mail in mails) {
            val isCode = MailNotice.isCode(mail)
            if (inbox.addMail(group, mail, sent, isCode) && !isCode) isNew = true
        }
        return isNew
    }

    /** Android has persons since version 9. */
    @Suppress("DEPRECATION")
    private fun personIn(message: Bundle): String? =
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            null
        } else {
            message.getParcelable<android.app.Person>("sender_person")?.name?.toString()
        }

    companion object {
        private var running: WhatsAppListener? = null

        /** One at a time, for each takes much memory. */
        private val photoWork = Executors.newSingleThreadExecutor()

        val isListening get() = running != null

        /** For a group that was chosen just now. */
        fun readAgain() {
            running?.readAll()
        }

        fun restart(context: Context) =
            requestRebind(ComponentName(context, WhatsAppListener::class.java))
    }
}
