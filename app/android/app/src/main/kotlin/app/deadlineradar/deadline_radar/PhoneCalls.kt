package app.deadlineradar.deadline_radar

import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/** What the Dart side can ask, with or without a screen. */
object PhoneCalls {
    const val CHANNEL = "radar/phone"

    private val slow = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) = slow.execute {
        val found = runCatching(work)
        main.post { found.fold(result::success) { result.error("failed", it.message, null) } }
    }

    /** The apps the student can open, by name. */
    private fun apps(context: Context): List<Map<String, String>> {
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        return context.packageManager.queryIntentActivities(launcher, 0)
            .map { it.activityInfo.applicationInfo }
            .filter { it.packageName != context.packageName }
            .distinctBy { it.packageName }
            .map { mapOf("id" to it.packageName, "name" to context.packageManager.getApplicationLabel(it).toString()) }
            .sortedBy { it.getValue("name").lowercase() }
    }

    private fun icon(context: Context, app: String): ByteArray? {
        val drawable = try {
            context.packageManager.getApplicationIcon(app)
        } catch (_: PackageManager.NameNotFoundException) {
            return null
        }
        val picture = Bitmap.createBitmap(ICON, ICON, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, ICON, ICON)
        drawable.draw(Canvas(picture))
        return ByteArrayOutputStream().also { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }

    private const val ICON = 126

    fun answer(context: Context, call: MethodCall, result: MethodChannel.Result) {
        val inbox = Inbox.of(context)
        when (call.method) {
            "heard" -> result.success(inbox.heard())
            "taken" -> {
                inbox.taken((call.arguments as Number).toLong())
                result.success(null)
            }
            "setGroups" -> {
                @Suppress("UNCHECKED_CAST")
                val groups = call.arguments as Map<String, String>
                val isNew = !inbox.chosen.keys.containsAll(groups.keys)
                inbox.chosen = groups
                result.success(null)
                if (isNew) WhatsAppListener.readAgain()
            }
            "setMail" -> {
                val apps = call.argument<List<String>>("apps")!!.toSet()
                val off = call.argument<List<String>>("off")!!.toSet()
                val isNew = !inbox.mailApps.containsAll(apps) || !off.containsAll(inbox.mailOff)
                inbox.mailApps = apps
                inbox.mailOff = off
                result.success(null)
                if (isNew) WhatsAppListener.readAgain()
            }
            "apps" -> inBackground(result) { apps(context) }
            "appIcon" -> inBackground(result) { icon(context, call.arguments as String) }
            "openApp" -> {
                context.packageManager.getLaunchIntentForPackage(call.arguments as String)?.let(context::startActivity)
                result.success(null)
            }
            "groupNames" -> result.success(inbox.groupNames())
            "state" -> result.success(
                mapOf(
                    "canRead" to canRead(context),
                    "isListening" to WhatsAppListener.isListening,
                    "isBatteryFree" to (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
                        .isIgnoringBatteryOptimizations(context.packageName),
                    "brand" to Build.MANUFACTURER,
                    "canFillScreen" to canFillScreen(context),
                    "isAlarmLoud" to ((context.getSystemService(Context.AUDIO_SERVICE) as AudioManager)
                        .getStreamVolume(AudioManager.STREAM_ALARM) > 0),
                ),
            )
            "restart" -> {
                if (canRead(context)) WhatsAppListener.restart(context)
                result.success(null)
            }
            "open" -> {
                open(context, call.arguments as String)
                result.success(null)
            }
            "forget" -> {
                inbox.forget()
                calendarFile(context).delete()
                NextWidget.forget(context)
                Alarms.forget(context)
                Waking.forget(context)
                History.of(context).forget()
                result.success(null)
            }
            "setAlarms" -> {
                Alarms.set(
                    context, Alarms.fromJson(call.argument<String>("alarms")!!),
                    call.argument<List<String>>("kept")!!.toSet(), call.argument<List<String>>("unknown")!!.toSet(),
                )
                result.success(null)
            }
            "setWakes" -> {
                Waking.set(context, call.arguments as String)
                result.success(null)
            }
            "historyState" -> result.success(History.of(context).state())
            "setHistory" -> {
                val history = History.of(context)
                val wasOn = history.isOn
                history.choose(
                    call.argument<Boolean>("on")!!, call.argument<Int>("days")!!, call.argument<List<String>>("off")!!.toSet(),
                )
                // What is in the status bar now is the start.
                if (history.isOn && !wasOn) WhatsAppListener.readAgain()
                result.success(null)
            }
            "past" -> {
                val from = call.argument<Number>("from")!!.toLong()
                val to = call.argument<Number>("to")!!.toLong()
                inBackground(result) { History.of(context).between(from, to) }
            }
            "findPast" -> inBackground(result) { History.of(context).find(call.arguments as String) }
            "deletePast" -> {
                History.of(context).delete((call.arguments as List<*>).map { (it as Number).toLong() })
                result.success(null)
            }
            "tryAlarm" -> {
                RingService.start(context, Alarms.fromJson(call.arguments as String))
                result.success(null)
            }
            "showNext" -> {
                NextWidget.show(context, call.arguments as String)
                result.success(null)
            }
            "version" -> {
                val own = context.packageManager.getPackageInfo(context.packageName, 0)
                @Suppress("DEPRECATION")
                val code = own.versionCode
                result.success(
                    mapOf("code" to code, "name" to own.versionName, "folder" to File(context.cacheDir, "update").path),
                )
            }
            "install" -> result.success(install(context, File(call.arguments as String)))
            "shareText" -> result.success(shareText(context, call.arguments as String))
            "sendCalendar" -> result.success(
                sendCalendar(context, call.argument<String>("ics")!!, call.argument<Boolean>("open")!!),
            )
            else -> result.notImplemented()
        }
    }

    /** Whether an alarm may show over the lock screen. */
    private fun canFillScreen(context: Context) = Build.VERSION.SDK_INT < 34 ||
        context.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

    private fun canRead(context: Context): Boolean {
        val own = ComponentName(context, WhatsAppListener::class.java)
        return Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
            .orEmpty().split(":").any { ComponentName.unflattenFromString(it) == own }
    }

    private fun open(context: Context, page: String) {
        val app = Uri.fromParts("package", context.packageName, null)
        val info = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
        val intent = when (page) {
            "access" -> Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
            "battery" -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            "notifications" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            "sound" -> Intent(Settings.ACTION_SOUND_SETTINGS)
            "fullScreen" -> if (Build.VERSION.SDK_INT < 34) info else Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, app)
            else -> info
        }
        try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: ActivityNotFoundException) {
            context.startActivity(info.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /** Android itself also refuses a file that has another key than this app. */
    private fun install(context: Context, file: File): String {
        val packages = context.packageManager
        val new = packages.getPackageArchiveInfo(file.path, 0)
        @Suppress("DEPRECATION")
        val isNewer = new != null && new.packageName == context.packageName &&
            new.versionCode > packages.getPackageInfo(context.packageName, 0).versionCode
        if (!isNewer) return "refused"
        val isAllowed = packages.canRequestPackageInstalls()
        val intent = if (isAllowed) {
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
            Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } else {
            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.fromParts("package", context.packageName, null))
        }
        return try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            if (isAllowed) "asked" else "allowFirst"
        } catch (_: ActivityNotFoundException) {
            "refused"
        }
    }

    private fun shareText(context: Context, text: String): Boolean = try {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun calendarFile(context: Context) = File(File(context.cacheDir, "calendar"), "deadlines.ics")

    private fun sendCalendar(context: Context, ics: String, toCalendarApp: Boolean): Boolean {
        val file = calendarFile(context)
        file.parentFile?.mkdirs()
        file.writeText(ics)
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val send = if (toCalendarApp) {
            Intent(Intent.ACTION_VIEW).setDataAndType(uri, "text/calendar")
        } else {
            Intent(Intent.ACTION_SEND).setType("text/calendar").putExtra(Intent.EXTRA_STREAM, uri)
        }
        send.clipData = ClipData.newRawUri("", uri)
        send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val intent = if (toCalendarApp) send else Intent.createChooser(send, null)
        return try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
