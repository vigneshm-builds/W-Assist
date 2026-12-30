package app.deadlineradar.deadline_radar

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/**
 * The alarms the student set. Android is told of the next one only; when it
 * goes off, of the one after it.
 */
object Alarms {
    /** Set from the list of deadlines. */
    private const val PLANNED = "planned"

    /** "Again in 10 minutes", and those nobody stopped. */
    private const val AGAIN = "again"

    fun set(context: Context, planned: List<Alarm>, kept: Set<String>, unknown: Set<String>) {
        write(context, PLANNED, planned + read(context, PLANNED).filter { it.group in unknown })
        write(context, AGAIN, Alarm.still(read(context, AGAIN), kept, unknown))
        doneFile(context).delete()
        RingService.keepOnly(context, kept, unknown)
        plan(context)
    }

    fun add(context: Context, alarms: List<Alarm>) {
        write(context, AGAIN, read(context, AGAIN) + alarms)
        plan(context)
    }

    /** Rings now, but as an alarm: from the background nothing else may ring. */
    fun call(context: Context, alarms: List<Alarm>) {
        val new = alarms.map { it.deadline }.toSet()
        write(context, AGAIN, read(context, AGAIN).filter { it.deadline !in new } + alarms)
        plan(context)
    }

    /** Nobody is called any more for what is not in [ids]. */
    fun keepWakes(context: Context, ids: Set<String>) {
        write(context, AGAIN, Wake.still(read(context, AGAIN), ids))
        RingService.keep(context, Wake.still(RingService.ringing, ids))
        plan(context)
    }

    /** The alarms whose time has come. They are not kept any longer. */
    fun take(context: Context): List<Alarm> {
        val now = System.currentTimeMillis()
        val due = mutableListOf<Alarm>()
        for (list in listOf(PLANNED, AGAIN)) {
            val (over, ahead) = read(context, list).partition { it.at <= now + 1000 }
            due += over
            write(context, list, ahead)
        }
        plan(context)
        // Written by "Done" on a reminder while the app was closed.
        val done = doneFile(context).takeIf { it.exists() }?.readLines().orEmpty().toSet()
        return due.filter { !it.isOver(now) && it.deadline !in done }.distinctBy { it.deadline }
    }

    fun plan(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val ring = PendingIntent.getBroadcast(
            context, 0, Intent(context, AlarmReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val next = (read(context, PLANNED) + read(context, AGAIN)).minOfOrNull { it.at } ?: return manager.cancel(ring)
        if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
            val open = PendingIntent.getActivity(
                context, 900, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(next, open), ring)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, ring)
        }
    }

    fun forget(context: Context) {
        store(context).edit().clear().apply()
        doneFile(context).delete()
        RingService.keepOnly(context, emptySet(), emptySet())
        plan(context)
    }

    fun toJson(alarms: List<Alarm>) = JSONArray(
        alarms.map {
            JSONObject().put("deadline", it.deadline).put("group", it.group).put("title", it.title)
                .put("body", it.body).put("at", it.at).put("rings", it.rings).put("round", it.round)
                .put("vibrates", it.vibrates)
        },
    ).toString()

    fun fromJson(json: String): List<Alarm> {
        val all = JSONArray(json)
        return List(all.length()) { i ->
            val a = all.getJSONObject(i)
            Alarm(
                a.getString("deadline"), a.getString("group"), a.getString("title"), a.getString("body"),
                a.getLong("at"), a.getBoolean("rings"), a.optInt("round", 1), a.optBoolean("vibrates", true),
            )
        }
    }

    private fun read(context: Context, list: String) = fromJson(store(context).getString(list, null) ?: "[]")

    /** At once on the disk: the process can end right after an alarm. */
    private fun write(context: Context, list: String, alarms: List<Alarm>) {
        store(context).edit().putString(list, toJson(alarms)).commit()
    }

    private fun store(context: Context) = context.getSharedPreferences("alarms", Context.MODE_PRIVATE)

    /** Next to the database, where the Dart side writes it. See data/alerts.dart. */
    private fun doneFile(context: Context): File = context.getDatabasePath("done-alarms")
}

/** The time of an alarm has come. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val due = Alarms.take(context)
        if (due.isEmpty()) return
        try {
            RingService.start(context, due)
        } catch (_: IllegalStateException) {
            // Without exact alarms Android 12 may not let it ring from here.
            due.forEach { RingService.tell(context, it, "Alarm") }
        }
    }
}
