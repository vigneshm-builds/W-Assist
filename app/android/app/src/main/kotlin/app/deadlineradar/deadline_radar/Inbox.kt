package app.deadlineradar.deadline_radar

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.security.MessageDigest
import java.time.Instant
import java.time.ZoneId

/**
 * Messages of the chosen groups and mail accounts, kept until the Dart side has stored them.
 * Only used on the main thread.
 */
class Inbox private constructor(context: Context) :
    SQLiteOpenHelper(context, "inbox.db", null, 2) {

    override fun onCreate(db: SQLiteDatabase) {
        // The mark tells that a message was here: WhatsApp repeats the last
        // ones in each notification. Its text goes once Dart has stored it.
        db.execSQL(
            "CREATE TABLE heard (seq INTEGER PRIMARY KEY AUTOINCREMENT, mark TEXT NOT NULL UNIQUE, " +
                "grp TEXT NOT NULL, sender TEXT, text TEXT, sent INTEGER NOT NULL)",
        )
        db.execSQL("CREATE TABLE chosen (id TEXT PRIMARY KEY, name TEXT NOT NULL)")
        db.execSQL("CREATE TABLE group_name (name TEXT PRIMARY KEY)")
        createMail(db)
    }

    override fun onUpgrade(db: SQLiteDatabase, from: Int, to: Int) {
        if (from < 2) createMail(db)
    }

    /** The mail apps to read, and the accounts in them that are not read. */
    private fun createMail(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE mail_app (id TEXT PRIMARY KEY)")
        db.execSQL("CREATE TABLE mail_off (id TEXT PRIMARY KEY)")
    }

    /** False when it was here before. */
    fun add(group: String, sender: String, text: String, sent: Long): Boolean =
        insert(listOf(group, sender, text, sent), group, sender, text, sent)

    /** A mail can be shown again later that day, so only the day counts. */
    fun addMail(group: String, mail: MailNotice.Mail, sent: Long, isCode: Boolean): Boolean =
        insert(
            listOf(
                group, mail.sender, mail.text,
                Instant.ofEpochMilli(sent).atZone(ZoneId.systemDefault()).toLocalDate(),
            ),
            group,
            if (isCode) "" else mail.sender, if (isCode) MailNotice.CODE else mail.text, sent,
        )

    private fun insert(same: List<Any>, group: String, sender: String, text: String, sent: Long): Boolean {
        val mark = mark(same)
        val row = ContentValues().apply {
            put("mark", mark)
            put("grp", group)
            put("sender", sender)
            put("text", text)
            put("sent", sent)
        }
        return writableDatabase.insertWithOnConflict("heard", null, row, SQLiteDatabase.CONFLICT_IGNORE) != -1L
    }

    fun heard(): List<Map<String, Any>> = readableDatabase.rawQuery(
        "SELECT seq, grp, sender, text, sent FROM heard WHERE text IS NOT NULL ORDER BY seq", null,
    ).use { rows ->
        buildList {
            while (rows.moveToNext()) {
                add(
                    mapOf(
                        "seq" to rows.getLong(0), "group" to rows.getString(1), "sender" to rows.getString(2),
                        "text" to rows.getString(3), "sent" to rows.getLong(4),
                    ),
                )
            }
        }
    }

    fun taken(seq: Long) {
        writableDatabase.execSQL("UPDATE heard SET sender = NULL, text = NULL WHERE seq <= ?", arrayOf(seq))
        writableDatabase.execSQL(
            "DELETE FROM heard WHERE text IS NULL AND sent < ?",
            arrayOf(System.currentTimeMillis() - KEPT),
        )
    }

    var chosen: Map<String, String>
        get() = readableDatabase.rawQuery("SELECT id, name FROM chosen", null).use { rows ->
            buildMap { while (rows.moveToNext()) put(rows.getString(0), rows.getString(1)) }
        }
        set(groups) {
            val db = writableDatabase
            db.beginTransaction()
            try {
                db.delete("chosen", null, null)
                for ((id, name) in groups) {
                    db.insert("chosen", null, ContentValues().apply { put("id", id); put("name", name) })
                }
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
        }

    var mailApps: Set<String>
        get() = ids("mail_app")
        set(ids) = setIds("mail_app", ids)

    var mailOff: Set<String>
        get() = ids("mail_off")
        set(ids) = setIds("mail_off", ids)

    private fun ids(table: String): Set<String> =
        readableDatabase.rawQuery("SELECT id FROM $table", null).use { rows ->
            buildSet { while (rows.moveToNext()) add(rows.getString(0)) }
        }

    private fun setIds(table: String, ids: Set<String>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete(table, null, null)
            for (id in ids) db.insert(table, null, ContentValues().apply { put("id", id) })
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun sawGroup(name: String) {
        writableDatabase.insertWithOnConflict(
            "group_name", null, ContentValues().apply { put("name", name) }, SQLiteDatabase.CONFLICT_IGNORE,
        )
    }

    fun groupNames(): List<String> =
        readableDatabase.rawQuery("SELECT name FROM group_name ORDER BY name COLLATE NOCASE", null).use { rows ->
            buildList { while (rows.moveToNext()) add(rows.getString(0)) }
        }

    fun forget() {
        for (table in listOf("heard", "chosen", "group_name", "mail_app", "mail_off")) writableDatabase.delete(table, null, null)
        writableDatabase.execSQL("VACUUM")
    }

    companion object {
        private const val KEPT = 30L * 24 * 60 * 60 * 1000
        private var only: Inbox? = null

        /** Tells the same message again, without its text. */
        fun mark(same: List<Any>) = MessageDigest.getInstance("SHA-256")
            .digest(same.joinToString("\u0000").toByteArray())
            .joinToString("") { "%02x".format(it) }

        fun of(context: Context): Inbox =
            only ?: Inbox(context.applicationContext).also { only = it }
    }
}
