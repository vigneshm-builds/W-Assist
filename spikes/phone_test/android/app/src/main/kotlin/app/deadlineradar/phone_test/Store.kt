package app.deadlineradar.phone_test

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/** What was read, and a log of what happened when. Private to the app. */
class Store private constructor(context: Context) :
    SQLiteOpenHelper(context, "test.db", null, 1) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            "CREATE TABLE message (id INTEGER PRIMARY KEY, sender TEXT NOT NULL, " +
                "text TEXT NOT NULL, sent INTEGER NOT NULL, UNIQUE (sender, text, sent))"
        )
        db.execSQL("CREATE TABLE log (id INTEGER PRIMARY KEY, at INTEGER NOT NULL, what TEXT NOT NULL)")
        db.execSQL("CREATE TABLE setting (name TEXT PRIMARY KEY, value TEXT NOT NULL)")
    }

    override fun onUpgrade(db: SQLiteDatabase, from: Int, to: Int) = Unit

    /** False when the message is there already. */
    fun add(sender: String, text: String, sent: Long): Boolean {
        val values = ContentValues().apply {
            put("sender", sender)
            put("text", text)
            put("sent", sent)
        }
        return writableDatabase.insertWithOnConflict(
            "message", null, values, SQLiteDatabase.CONFLICT_IGNORE
        ) != -1L
    }

    fun messages(): List<Map<String, Any>> = rows("SELECT id, sender, text, sent FROM message ORDER BY sent, id") {
        mapOf("id" to it.getLong(0), "sender" to it.getString(1), "text" to it.getString(2), "sent" to it.getLong(3))
    }

    fun log(what: String) {
        writableDatabase.insert("log", null, ContentValues().apply {
            put("at", System.currentTimeMillis())
            put("what", what)
        })
    }

    fun logs(): List<Map<String, Any>> = rows("SELECT at, what FROM log ORDER BY id DESC LIMIT 200") {
        mapOf("at" to it.getLong(0), "what" to it.getString(1))
    }

    var group: String
        get() = rows("SELECT value FROM setting WHERE name = 'group'") { it.getString(0) }.firstOrNull() ?: ""
        set(value) {
            writableDatabase.insertWithOnConflict("setting", null, ContentValues().apply {
                put("name", "group")
                put("value", value)
            }, SQLiteDatabase.CONFLICT_REPLACE)
        }

    fun clear() {
        writableDatabase.delete("message", null, null)
        writableDatabase.delete("log", null, null)
    }

    private fun <T> rows(sql: String, read: (android.database.Cursor) -> T): List<T> =
        readableDatabase.rawQuery(sql, null).use { cursor ->
            buildList { while (cursor.moveToNext()) add(read(cursor)) }
        }

    companion object {
        @Volatile private var instance: Store? = null

        fun of(context: Context): Store = instance ?: synchronized(this) {
            instance ?: Store(context.applicationContext).also { instance = it }
        }
    }
}
