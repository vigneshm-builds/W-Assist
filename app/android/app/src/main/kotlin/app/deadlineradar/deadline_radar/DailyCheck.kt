package app.deadlineradar.deadline_radar

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper

/**
 * Once a day, and after a restart, an update or a new time zone: sets the next
 * reminders and sees whether reading still works. Every half hour it also looks
 * for a new version of the app, when the phone is awake anyway.
 */
class DailyCheck : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in actions) return
        if (intent.action != LOOK) {
            plan(context)
            Alarms.plan(context)
            NextWidget.draw(context)
        }
        val history = History.of(context)
        try {
            if (history.isOn) history.tidy()
        } catch (_: RuntimeException) {
            // Tried again in half an hour.
        }
        val pending = goAsync()
        var isOpen = true
        val finish = {
            if (isOpen) {
                isOpen = false
                pending.finish()
            }
        }
        // Android allows a receiver about ten seconds.
        Handler(Looper.getMainLooper()).postDelayed(finish, 9_000)
        Updater.start(context, finish)
    }

    companion object {
        private const val DAILY = "app.deadlineradar.deadline_radar.DAILY"
        private const val LOOK = "app.deadlineradar.deadline_radar.LOOK"
        private const val LOOK_EVERY = AlarmManager.INTERVAL_HALF_HOUR
        private val actions = setOf(
            DAILY, LOOK, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED,
        )

        fun plan(context: Context) {
            fun alarm(action: String) = PendingIntent.getBroadcast(
                context, 0, Intent(context, DailyCheck::class.java).setAction(action),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val now = System.currentTimeMillis()
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            alarms.setInexactRepeating(
                AlarmManager.RTC_WAKEUP, now + AlarmManager.INTERVAL_HALF_DAY, AlarmManager.INTERVAL_DAY, alarm(DAILY),
            )
            alarms.setInexactRepeating(AlarmManager.RTC, now + LOOK_EVERY, LOOK_EVERY, alarm(LOOK))
        }
    }
}
