package app.deadlineradar.deadline_radar

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

/** The next deadlines on the home screen. The Dart side says what they are. */
class NextWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = draw(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) = draw(context)

    companion object {
        private const val STORE = "widget"
        private const val NEXT = "next"

        private val rows = listOf(R.id.row_1, R.id.row_2, R.id.row_3, R.id.row_4, R.id.row_5)
        private val days = listOf(R.id.day_1, R.id.day_2, R.id.day_3, R.id.day_4, R.id.day_5)
        private val months = listOf(R.id.month_1, R.id.month_2, R.id.month_3, R.id.month_4, R.id.month_5)
        private val titles = listOf(R.id.title_1, R.id.title_2, R.id.title_3, R.id.title_4, R.id.title_5)
        private val dues = listOf(R.id.due_1, R.id.due_2, R.id.due_3, R.id.due_4, R.id.due_5)

        fun show(context: Context, json: String) {
            context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit().putString(NEXT, json).apply()
            draw(context)
        }

        fun forget(context: Context) = show(context, "[]")

        fun isUsed(context: Context): Boolean = idsOf(context).isNotEmpty()

        private fun idsOf(context: Context): IntArray =
            AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, NextWidget::class.java))

        private fun read(context: Context): List<Next> = try {
            val all = JSONArray(context.getSharedPreferences(STORE, Context.MODE_PRIVATE).getString(NEXT, "[]"))
            (0 until all.length()).map { read(all.getJSONObject(it)) }
        } catch (_: Exception) {
            emptyList()
        }

        private fun read(json: JSONObject) = Next(
            id = json.getString("id"),
            title = json.getString("title"),
            day = LocalDate.parse(json.getString("day")),
            minute = if (json.isNull("minute")) null else json.getInt("minute"),
            isSure = json.getBoolean("isSure"),
        )

        fun draw(context: Context) {
            val ids = idsOf(context)
            if (ids.isEmpty()) return
            val manager = AppWidgetManager.getInstance(context)
            val now = LocalDateTime.now()
            val all = read(context)
            val ahead = NextRows.ahead(all, now)
            for (id in ids) {
                val height = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 190)
                manager.updateAppWidget(id, view(context, ahead, NextRows.rowsIn(height), now))
            }
            val at = NextRows.changesAt(all, now).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
            val again = PendingIntent.getBroadcast(
                context, 0,
                Intent(context, NextWidget::class.java).setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            // Without waking the phone: nobody looks at it then.
            (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).set(AlarmManager.RTC, at + 1000, again)
        }

        private fun view(context: Context, ahead: List<Next>, fits: Int, now: LocalDateTime): RemoteViews {
            val view = RemoteViews(context.packageName, R.layout.next_widget)
            view.setOnClickPendingIntent(R.id.widget, open(context, 0, null))
            view.setViewVisibility(R.id.nothing, if (ahead.isEmpty()) View.VISIBLE else View.GONE)
            val more = ahead.size - fits
            view.setTextViewText(R.id.more, if (more > 0) "$more more" else "")
            for (i in rows.indices) {
                val next = ahead.getOrNull(i).takeIf { i < fits }
                view.setViewVisibility(rows[i], if (next == null) View.GONE else View.VISIBLE)
                if (next == null) continue
                val due = NextRows.due(next, now)
                view.setTextViewText(days[i], next.day.dayOfMonth.toString())
                view.setTextViewText(months[i], NextRows.month(next.day))
                view.setTextViewText(titles[i], next.title)
                view.setTextViewText(dues[i], due)
                view.setContentDescription(rows[i], "${next.title}, $due")
                view.setOnClickPendingIntent(rows[i], open(context, i + 1, next.id))
            }
            return view
        }

        private fun open(context: Context, code: Int, deadline: String?): PendingIntent = PendingIntent.getActivity(
            context, code,
            Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK).putExtra(MainActivity.DEADLINE, deadline),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
