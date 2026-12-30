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
 * reminders and sees whether reading still works.
 */
class DailyCheck : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in actions) return
        plan(context)
        Alarms.plan(context)
        NextWidget.draw(context)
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
        private val actions = setOf(
            DAILY, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED,
        )

        fun plan(context: Context) {
            val alarm = PendingIntent.getBroadcast(
                context, 0, Intent(context, DailyCheck::class.java).setAction(DAILY),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).setInexactRepeating(
                AlarmManager.RTC_WAKEUP, System.currentTimeMillis() + AlarmManager.INTERVAL_HALF_DAY,
                AlarmManager.INTERVAL_DAY, alarm,
            )
        }
    }
}
