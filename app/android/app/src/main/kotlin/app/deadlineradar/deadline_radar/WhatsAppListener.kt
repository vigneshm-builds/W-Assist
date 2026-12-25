package app.deadlineradar.deadline_radar

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/** Keeps the messages of the chosen groups. All others are dropped here, unread. */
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
        if (read(sbn)) Updater.start(this)
    }

    /** What is in the status bar, for it may have come while this was off. */
    private fun readAll() {
        val waiting = try {
            activeNotifications.orEmpty()
        } catch (_: SecurityException) {
            return
        }
        if (waiting.count(::read) > 0) Updater.start(this)
    }

    /** True when it held a new message of a chosen group. */
    @Suppress("DEPRECATION")
    private fun read(sbn: StatusBarNotification): Boolean {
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
