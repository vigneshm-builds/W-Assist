package app.deadlineradar.deadline_radar

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/** Keeps the messages of the chosen groups and mail accounts. All others are dropped here, unread. */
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
        if (read(sbn, isSettled = false)) Updater.start(this)
        // The mails of a summary may come after it. Without any it is read itself.
        if (sbn.packageName in MailNotice.APPS && sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) {
            later.removeCallbacksAndMessages(sbn.key)
            later.postAtTime({ if (running === this && read(sbn, isSettled = true)) Updater.start(this) }, sbn.key, SystemClock.uptimeMillis() + 5000)
        }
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
        if (waiting.count { read(it, isSettled = true) } > 0) Updater.start(this)
    }

    /** True when it held a new message of a chosen group. */
    @Suppress("DEPRECATION")
    private fun read(sbn: StatusBarNotification, isSettled: Boolean): Boolean {
        if (sbn.packageName in MailNotice.APPS) return readMail(sbn, isSettled)
        if (sbn.packageName != "com.whatsapp" && sbn.packageName != "com.whatsapp.w4b") return false
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        val extras = notification.extras
        val conversation = extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
        val title = (conversation
            ?: extras.getCharSequence(Notification.EXTRA_TITLE))?.toString()?.trim() ?: return false
        val inbox = Inbox.of(this)
        if (extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION)) {
            inbox.sawGroup(GroupName.withoutCount(title))
        }
        val group = GroupName.find(title, inbox.chosen, inbox.groupNames(), hasSender = conversation == null) ?: return false

        val held = extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.filterIsInstance<Bundle>().orEmpty()
        var isNew = false
        for (message in held) {
            val text = message.getCharSequence("text")?.toString() ?: continue
            val sender = personIn(message) ?: message.getCharSequence("sender")?.toString() ?: "You"
            if (inbox.add(group, sender, text, message.getLong("time"))) isNew = true
        }
        if (held.isEmpty()) {
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: return false
            val sender = title.substringAfterLast(": ", "").ifEmpty { "?" }
            isNew = inbox.add(group, sender, text, sbn.postTime)
        }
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

        val isListening get() = running != null

        /** For a group that was chosen just now. */
        fun readAgain() {
            running?.readAll()
        }

        fun restart(context: Context) =
            requestRebind(ComponentName(context, WhatsAppListener::class.java))
    }
}
