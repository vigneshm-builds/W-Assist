package app.deadlineradar.phone_test

import android.app.Notification
import android.os.Bundle
import android.os.Parcelable
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/** Saves the messages of the chosen group and has them read. */
class WhatsAppListener : NotificationListenerService() {

    override fun onListenerConnected() {
        val store = Store.of(this)
        store.log("Listener connected")
        // What arrived while the listener was off is still in the status bar.
        activeNotifications?.forEach(::read)
        Updater.start(this, "listener connected")
    }

    override fun onListenerDisconnected() {
        Store.of(this).log("Listener DISCONNECTED")
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (read(sbn)) Updater.start(this, "new message")
    }

    /** True when it held a new message of the chosen group. */
    @Suppress("DEPRECATION")
    private fun read(sbn: StatusBarNotification): Boolean {
        if (sbn.packageName != "com.whatsapp" && sbn.packageName != "com.whatsapp.w4b") return false
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        val extras = notification.extras
        val store = Store.of(this)
        val title = (extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
            ?: extras.getCharSequence(Notification.EXTRA_TITLE))?.toString() ?: return false
        val group = store.group
        // WhatsApp may write "CSE-B (3 messages)" or "CSE-B: Priya".
        if (group.isEmpty() || !title.trim().startsWith(group, ignoreCase = true)) return false

        val held = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            ?.filterIsInstance<Bundle>().orEmpty()
        var added = 0
        for (message in held) {
            val text = message.getCharSequence("text")?.toString() ?: continue
            val person = message.getParcelable<Parcelable>("sender_person")
            val sender = (person as? android.app.Person)?.name?.toString()
                ?: message.getCharSequence("sender")?.toString() ?: "?"
            if (store.add(sender, text, message.getLong("time"))) added++
        }
        if (held.isEmpty()) {
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
            if (text != null && store.add(title, text, sbn.postTime)) added++
        }
        store.log("Notification: ${held.size} messages inside, $added new")
        return added > 0
    }
}
