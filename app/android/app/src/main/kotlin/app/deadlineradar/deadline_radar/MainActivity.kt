package app.deadlineradar.deadline_radar

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.core.content.IntentCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

/** Hands a chat export that was shared or picked to the Dart side. */
class MainActivity : FlutterActivity() {
    private val reader = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var phone: MethodChannel? = null
    private var shared: List<Uri> = emptyList()

    /** The deadline that was tapped in the widget. */
    private var wanted: String? = null
    private var picking: MethodChannel.Result? = null

    /** A backup that waits for the student to choose its place. */
    private var toSave: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        answerPhoneCalls(flutterEngine)
        DailyCheck.plan(applicationContext)
        // Not again after a rotation or when opened from the recent apps.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
            shared = filesIn(intent)
            wanted = intent.getStringExtra(DEADLINE)
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "radar/files").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeShared" -> {
                        val files = shared
                        shared = emptyList()
                        if (files.isEmpty()) result.success(null) else read(files, result)
                    }
                    "pick" -> pick(result)
                    "save" -> {
                        toSave = call.argument<ByteArray>("bytes")
                        ask(
                            SAVE,
                            Intent(Intent.ACTION_CREATE_DOCUMENT)
                                .setType("application/json")
                                .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                            result,
                        )
                    }
                    "open" -> ask(OPEN, Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"), result)
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** From here on this app does the updates, until its engine goes. */
    private fun answerPhoneCalls(flutterEngine: FlutterEngine) {
        val calls = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PhoneCalls.CHANNEL)
        phone = calls
        calls.setMethodCallHandler { call, result ->
            when (call.method) {
                "claim" -> Updater.claim(calls, result)
                "wanted" -> {
                    result.success(wanted)
                    wanted = null
                }
                else -> PhoneCalls.answer(this, call, result)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        super.cleanUpFlutterEngine(flutterEngine)
        val gone = phone ?: return
        phone = null
        // After the engine is gone, so that never two of them write.
        Handler(Looper.getMainLooper()).post { Updater.release(applicationContext, gone) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Asked for when the app comes to the front.
        intent.getStringExtra(DEADLINE)?.let { wanted = it }
        val files = filesIn(intent)
        if (files.isEmpty()) return
        shared = files
        channel?.invokeMethod("shared", null)
    }

    override fun onDestroy() {
        reader.shutdown()
        super.onDestroy()
    }

    /** Only files another app offers: never a path into this app's own storage. */
    private fun filesIn(intent: Intent): List<Uri> = when (intent.action) {
        Intent.ACTION_SEND -> listOfNotNull(
            IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java),
        )
        Intent.ACTION_SEND_MULTIPLE -> IntentCompat.getParcelableArrayListExtra(
            intent, Intent.EXTRA_STREAM, Uri::class.java,
        ).orEmpty()
        else -> emptyList()
    }.filter { it.scheme == ContentResolver.SCHEME_CONTENT }

    private fun pick(result: MethodChannel.Result) = ask(
        PICK,
        Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").putExtra(
            Intent.EXTRA_MIME_TYPES,
            arrayOf("text/*", "application/zip", "application/x-zip-compressed", "application/octet-stream"),
        ),
        result,
    )

    /** Lets the student choose a file or a place. */
    private fun ask(code: Int, intent: Intent, result: MethodChannel.Result) {
        picking?.success(null)
        picking = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent.addCategory(Intent.CATEGORY_OPENABLE), code)
        } catch (e: ActivityNotFoundException) {
            picking = null
            result.error("no_files", "This phone has no app to choose files with.", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode !in listOf(PICK, SAVE, OPEN)) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = picking ?: return
        picking = null
        val bytes = toSave
        toSave = null
        val file = data?.data
        when {
            resultCode != Activity.RESULT_OK || file == null -> result.success(null)
            requestCode == PICK -> read(listOf(file), result)
            requestCode == OPEN -> work(result, "The file could not be opened.") {
                contentResolver.openInputStream(file)!!.use(::textOf)
            }
            else -> work(result, "The backup could not be saved. Try another place.") {
                // "wt" also empties a longer file that is written over.
                contentResolver.openOutputStream(file, "wt")!!.use { it.write(bytes!!) }
                true
            }
        }
    }

    private fun work(result: MethodChannel.Result, failed: String, work: () -> Any) = reader.execute {
        val answer = runCatching(work)
        runOnUiThread {
            if (answer.isSuccess) result.success(answer.getOrNull()) else result.error("failed", failed, null)
        }
    }

    private fun read(files: List<Uri>, result: MethodChannel.Result) = reader.execute {
        val answer = try {
            Result.success(files.firstNotNullOfOrNull(::chatIn))
        } catch (e: Exception) {
            Result.failure(e)
        }
        runOnUiThread {
            val chat = answer.getOrNull()
            when {
                chat != null -> result.success(chat)
                answer.isSuccess -> result.error("no_chat", "There is no chat text in this file.", null)
                answer.exceptionOrNull() is NoText -> result.error("no_text", "No text could be read in this photo.", null)
                answer.exceptionOrNull() is TooLarge -> result.error("too_large", "This file is too large to be a chat.", null)
                else -> result.error("unreadable", "The file could not be opened. Try exporting the chat again.", null)
            }
        }
    }

    /** The name and text of a chat, or null when the file is something else. */
    private fun chatIn(file: Uri): Map<String, Any>? {
        val name = contentResolver.query(file, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "chat.txt"
        val stream = contentResolver.openInputStream(file) ?: return null
        BufferedInputStream(stream).use { input ->
            input.mark(4)
            val isZip = input.read() == 'P'.code && input.read() == 'K'.code
            input.reset()
            if (!isZip) {
                val isText = name.endsWith(".txt", ignoreCase = true) ||
                    contentResolver.getType(file)?.startsWith("text/") == true
                if (isText) return mapOf("name" to name, "bytes" to textOf(input))
                if (contentResolver.getType(file)?.startsWith("image/") != true) return null
                val said = PhotoReader.read(this, file) ?: throw NoText()
                return mapOf("name" to name, "bytes" to said.toByteArray(), "isPhoto" to true)
            }
            // The media in the zip is passed over without being kept.
            val zip = ZipInputStream(input)
            while (true) {
                val entry = zip.nextEntry ?: return null
                if (!entry.isDirectory && entry.name.endsWith(".txt", ignoreCase = true)) {
                    val base = name.replace(Regex("\\.zip$", RegexOption.IGNORE_CASE), "") + ".txt"
                    return mapOf("name" to base, "bytes" to textOf(zip))
                }
            }
        }
    }

    private fun textOf(input: InputStream): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(64 * 1024)
        while (true) {
            val n = input.read(buffer)
            if (n < 0) return out.toByteArray()
            out.write(buffer, 0, n)
            if (out.size() > MOST_BYTES) throw TooLarge()
        }
    }

    private class TooLarge : Exception()

    private class NoText : Exception()

    companion object {
        const val DEADLINE = "deadline"
        private const val PICK = 1
        private const val SAVE = 2
        private const val OPEN = 3
        private const val MOST_BYTES = 40 * 1024 * 1024
    }
}
