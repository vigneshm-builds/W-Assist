package app.deadlineradar.deadline_radar

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Has the Dart side work out the list again: in the app when it is there, or
 * else in an engine without a screen. Never both, for they would undo each
 * other's work. Only used on the main thread.
 */
object Updater {
    private const val LIMIT = 120_000L
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var isDue = false
    private var quiet: MethodChannel? = null
    private var screen: MethodChannel? = null
    private var claiming: Pair<MethodChannel, MethodChannel.Result>? = null
    private val whenDone = mutableListOf<() -> Unit>()

    fun start(context: Context, onDone: () -> Unit = {}) {
        val app = context.applicationContext
        val open = screen
        when {
            open != null -> {
                wakeLock(app).acquire(30_000)
                open.invokeMethod("changed", null)
                onDone()
            }
            engine != null || claiming != null -> {
                isDue = true
                whenDone += onDone
            }
            else -> {
                whenDone += onDone
                run(app)
            }
        }
    }

    /** The app asks to do the updates itself. Answered once no other runs. */
    fun claim(channel: MethodChannel, result: MethodChannel.Result) {
        if (engine == null) {
            screen = channel
            result.success(null)
        } else {
            claiming?.second?.success(null)
            claiming = channel to result
            quiet?.invokeMethod("hurry", null)
        }
    }

    /** The app is gone. */
    fun release(context: Context, channel: MethodChannel) {
        if (claiming?.first === channel) claiming = null
        if (screen === channel) screen = null
        // Something may have come in that it did not get to.
        if (Inbox.of(context).heard().isNotEmpty()) start(context)
    }

    private fun wakeLock(app: Context) = (app.getSystemService(Context.POWER_SERVICE) as PowerManager)
        .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "radar:update")
        .apply { setReferenceCounted(false) }

    private fun run(app: Context) {
        isDue = false
        val lock = wakeLock(app)
        lock.acquire(LIMIT)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)
        val started = FlutterEngine(app)
        engine = started

        fun finish() {
            if (engine !== started) return
            engine = null
            quiet = null
            started.destroy()
            val claim = claiming
            claiming = null
            if (claim != null) {
                // It reads all that is waiting when it starts.
                screen = claim.first
                claim.second.success(null)
            }
            val done = whenDone.toList()
            whenDone.clear()
            done.forEach { it() }
            if (isDue && claim == null) run(app) else if (lock.isHeld) lock.release()
        }

        val channel = MethodChannel(started.dartExecutor.binaryMessenger, PhoneCalls.CHANNEL)
        quiet = channel
        channel.setMethodCallHandler { call, result ->
            if (call.method == "finished") {
                result.success(null)
                main.post(::finish)
            } else {
                PhoneCalls.answer(app, call, result)
            }
        }
        started.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "updateInBackground"),
        )
        main.postDelayed(::finish, LIMIT)
    }
}
