package app.deadlineradar.deadline_radar

import android.app.Notification
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.Build
import android.os.Bundle
import android.service.notification.StatusBarNotification

/**
 * The notifications of all apps, once the student turned it on. Apart from the
 * inbox: no deadline is looked for in here, and it empties itself.
 */
class History private constructor(private val context: Context) :
    SQLiteOpenHelper(context, "history.db", null, 1) {

    override fun onCreate(db: SQLiteDatabase) {
        // One line for each message. What the student deleted keeps its mark, or it would come again.
        db.execSQL(
            "CREATE TABLE past (id INTEGER PRIMARY KEY AUTOINCREMENT, mark TEXT NOT NULL UNIQUE, tag TEXT NOT NULL, " +
                "app TEXT NOT NULL, label TEXT NOT NULL, title TEXT, text TEXT, at INTEGER NOT NULL, state INTEGER NOT NULL)",
        )
        db.execSQL("CREATE INDEX past_at ON past (at)")
        db.execSQL("CREATE INDEX past_tag ON past (tag, state)")
    }

    override fun onUpgrade(db: SQLiteDatabase, from: Int, to: Int) = Unit

    private val choice = context.getSharedPreferences("history", Context.MODE_PRIVATE)
    val isOn get() = choice.getBoolean("on", false)
    private val days get() = choice.getInt("days", 7)
    private val off: Set<String> get() = choice.getStringSet("off", null).orEmpty()

    fun state(): Map<String, Any?> = mapOf(
        "on" to isOn, "days" to days, "off" to off.toList(),
        "first" to if (!isOn) null else readableDatabase.rawQuery("SELECT min(at) FROM past WHERE text IS NOT NULL", null)
            .use { if (it.moveToNext() && !it.isNull(0)) it.getLong(0) else null },
    )

    /** Turning it off deletes all of it. */
    fun choose(on: Boolean, days: Int, off: Set<String>) {
        choice.edit().putBoolean("on", on).putInt("days", days).putStringSet("off", off).commit()
        if (on) tidy() else empty()
    }

    fun forget() {
        choice.edit().clear().commit()
        empty()
    }

    private fun empty() {
        writableDatabase.delete("past", null, null)
        writableDatabase.execSQL("VACUUM")
    }

    /** Deletes what is older than the student wants. */
    fun tidy() {
        writableDatabase.delete("past", "at < ?", arrayOf(Past.limit(System.currentTimeMillis(), days).toString()))
        writableDatabase.execSQL("DELETE FROM past WHERE id <= (SELECT max(id) FROM past) - $MOST")
    }

    private class Line(val title: String, val text: String, val at: Long, val isMessage: Boolean)

    /** [isLoneSummary]: the line of a group that has nothing else in it. */
    fun keep(sbn: StatusBarNotification, isLoneSummary: Boolean = false) {
        val app = sbn.packageName
        if (!isOn || app == context.packageName || app in off || sbn.isOngoing) return
        val notification = sbn.notification
        val extras = notification.extras
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0 && !isLoneSummary) return
        if (OtherNotice.isRunning(notification.category) || extras.getInt(Notification.EXTRA_PROGRESS_MAX) > 0) return
        if (extras.containsKey(Notification.EXTRA_MEDIA_SESSION)) return
        val now = System.currentTimeMillis()
        val label = label(app)
        val old = Past.limit(now, days)
        val db = writableDatabase
        db.beginTransaction()
        try {
            for (line in lines(sbn, label)) {
                if (line.at < old) continue
                if (!line.isMessage && isAgain(db, sbn, line, now)) continue
                add(db, sbn.key, app, label, line, now)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        tidy()
    }

    private fun add(db: SQLiteDatabase, tag: String, app: String, label: String, line: Line, now: Long) {
        val isCode = Past.hasCode(line.title, line.text)
        val mark = Inbox.mark(listOf(app, line.title, line.text, line.at))
        val row = ContentValues().apply {
            put("mark", mark)
            put("tag", tag)
            put("app", app)
            put("label", label)
            put("title", if (isCode && Past.hasCode(line.title, "code")) label else line.title)
            put("text", if (isCode) MailNotice.CODE else line.text)
            put("at", minOf(line.at, now))
            put("state", Past.WAITING)
        }
        if (db.insertWithOnConflict("past", null, row, SQLiteDatabase.CONFLICT_IGNORE) != -1L) return
        // Shown once more, as WhatsApp does with what was not read yet.
        db.execSQL("UPDATE past SET state = ?, tag = ? WHERE mark = ? AND state != ?", arrayOf<Any>(Past.WAITING, tag, mark, Past.OPENED))
    }

    /** The same notification with the same words, or one that only counts on. */
    private fun isAgain(db: SQLiteDatabase, sbn: StatusBarNotification, line: Line, now: Long): Boolean {
        val isQuiet = sbn.notification.flags and Notification.FLAG_ONLY_ALERT_ONCE != 0
        val isCode = Past.hasCode(line.title, line.text)
        val words = if (isCode) MailNotice.CODE else line.text
        return db.rawQuery(
            "SELECT id, title, text, state, at FROM past WHERE tag = ? ORDER BY id DESC LIMIT 1", arrayOf(sbn.key),
        ).use {
            if (!it.moveToNext() || it.isNull(2)) return@use false
            val isWaiting = it.getInt(3) == Past.WAITING
            val isSame = it.getString(2) == words && (isCode || it.getString(1) == line.title)
            if (isSame && now - it.getLong(4) < AGAIN) {
                if (!isWaiting && it.getInt(3) != Past.OPENED) set(db, it.getLong(0), Past.WAITING)
                return@use true
            }
            if (!isWaiting) return@use false
            if (isQuiet && !isCode) {
                db.update(
                    "past", ContentValues().apply { put("title", line.title); put("text", line.text) },
                    "id = ?", arrayOf(it.getString(0)),
                )
                return@use true
            }
            // The new words took the place of the old ones.
            set(db, it.getLong(0), Past.TAKEN_BACK)
            false
        }
    }

    private fun set(db: SQLiteDatabase, id: Long, state: Int) =
        db.execSQL("UPDATE past SET state = ? WHERE id = ?", arrayOf<Any>(state, id))

    @Suppress("DEPRECATION")
    private fun lines(sbn: StatusBarNotification, label: String): List<Line> {
        val extras = sbn.notification.extras
        fun text(key: String) = extras.getCharSequence(key)?.toString()?.trim().orEmpty()
        val title = text(Notification.EXTRA_TITLE)
        val held = extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.filterIsInstance<Bundle>().orEmpty()
        if (held.isNotEmpty()) {
            val isGroup = extras.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION)
            val chat = GroupName.withoutCount(
                text(Notification.EXTRA_CONVERSATION_TITLE).ifEmpty { if (isGroup) title.substringBefore(": ") else title },
            ).ifEmpty { label }
            // Without a sender it is the student's own answer.
            return held.mapNotNull {
                val sender = sender(it) ?: return@mapNotNull null
                val words = it.getCharSequence("text")?.toString()?.trim().orEmpty()
                if (words.isEmpty()) return@mapNotNull null
                val said = if (isGroup || sender.toString() != chat && chat != label) "$sender: $words" else words
                Line(chat.take(200), said.take(2000), it.getLong("time"), isMessage = true)
            }
        }
        val rows = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.map { it.toString() }.orEmpty()
        val body = Past.body(text(Notification.EXTRA_TEXT), text(Notification.EXTRA_BIG_TEXT), rows)
        if (body.isEmpty() && (title.isEmpty() || title == label)) return emptyList()
        if (MailNotice.saysNothing(body) || body.isEmpty() && MailNotice.saysNothing(title)) return emptyList()
        return listOf(Line(title.ifEmpty { label }.take(200), body, Said.sent(sbn.notification.`when`, sbn.postTime), isMessage = false))
    }

    @Suppress("DEPRECATION")
    private fun sender(message: Bundle): CharSequence? =
        message.getCharSequence("sender") ?: if (Build.VERSION.SDK_INT < 28) {
            null
        } else {
            message.getParcelable<android.app.Person>("sender_person")?.name
        }

    /** Why the line of a group went, for its notifications go with it. */
    private val groups = mutableMapOf<String, Int>()

    fun removed(sbn: StatusBarNotification, reason: Int) {
        if (!isOn) return
        if (sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) {
            if (groups.size > 100) groups.clear()
            groups[sbn.groupKey] = reason
        }
        end(sbn.key, Past.stateFor(reason, groups[sbn.groupKey]) ?: return)
    }

    private fun end(tag: String, state: Int) = writableDatabase.execSQL(
        "UPDATE past SET state = ? WHERE tag = ? AND state = ?", arrayOf<Any>(state, tag, Past.WAITING),
    )

    /** The listener was off for a while. Only [shown] is still in the status bar. */
    fun compare(shown: Set<String>) {
        if (!isOn) return
        val waiting = readableDatabase.rawQuery(
            "SELECT DISTINCT tag FROM past WHERE state = ${Past.WAITING}", null,
        ).use { buildList { while (it.moveToNext()) add(it.getString(0)) } }
        for (tag in waiting) if (tag !in shown) end(tag, Past.UNKNOWN)
    }

    fun between(from: Long, to: Long): List<Map<String, Any>> = read(
        "at >= ? AND at < ?", arrayOf(from.toString(), to.toString()), 5000,
    )

    fun find(words: String): List<Map<String, Any>> {
        val like = "%" + words.replace(Regex("""[\\%_]""")) { "\\" + it.value } + "%"
        return read("""(title LIKE ? ESCAPE '\' OR text LIKE ? ESCAPE '\' OR label LIKE ? ESCAPE '\')""", arrayOf(like, like, like), 300)
    }

    private fun read(where: String, args: Array<String>, most: Int): List<Map<String, Any>> = readableDatabase.rawQuery(
        "SELECT id, tag, app, label, title, text, at, state FROM past WHERE text IS NOT NULL AND at >= " +
            "${Past.limit(System.currentTimeMillis(), days)} AND $where ORDER BY at DESC, id DESC LIMIT $most",
        args,
    ).use { rows -> buildList { while (rows.moveToNext()) add(row(rows)) } }

    private fun row(r: Cursor): Map<String, Any> = mapOf(
        "id" to r.getLong(0), "tag" to r.getString(1), "app" to r.getString(2), "label" to r.getString(3),
        "title" to r.getString(4), "text" to r.getString(5), "at" to r.getLong(6), "state" to r.getInt(7),
    )

    fun delete(ids: List<Long>) {
        for (id in ids) writableDatabase.execSQL("UPDATE past SET title = NULL, text = NULL WHERE id = ?", arrayOf<Any>(id))
    }

    private val labels = mutableMapOf<String, String>()

    private fun label(app: String): String = labels.getOrPut(app) {
        try {
            context.packageManager.getApplicationLabel(context.packageManager.getApplicationInfo(app, 0)).toString()
        } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
            app.substringAfterLast('.').replaceFirstChar { it.uppercase() }
        }
    }

    companion object {
        private const val AGAIN = 30L * 60 * 1000
        private const val MOST = 20_000
        private var only: History? = null

        fun of(context: Context): History =
            only ?: History(context.applicationContext).also { only = it }
    }
}
