package app.deadlineradar.phone_test

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Runs the Dart side without a screen. One run at a time. */
object Updater {
    private const val LIMIT = 60_000L
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var isDue = false

    fun start(context: Context, why: String) {
        val app = context.applicationContext
        main.post { run(app, why) }
    }

    private fun run(app: Context, why: String) {
        if (engine != null) {
            isDue = true
            return
        }
        val store = Store.of(app)
        val began = System.currentTimeMillis()
        val lock = (app.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "radar:update")
        lock.acquire(LIMIT)

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)
        val started = FlutterEngine(app)
        engine = started

        fun finish(result: String) {
            if (engine !== started) return
            store.log("Update ($why): $result, ${System.currentTimeMillis() - began} ms")
            engine = null
            started.destroy()
            if (lock.isHeld) lock.release()
            if (isDue) {
                isDue = false
                run(app, "more messages")
            }
        }

        MethodChannel(started.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "finished") {
                result.success(null)
                main.post { finish(call.arguments as String) }
            } else {
                answer(app, call, result)
            }
        }
        started.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "updateInBackground")
        )
        main.postDelayed({ finish("STOPPED after a minute") }, LIMIT)
    }

    const val CHANNEL = "radar"

    /** What both the screen and the background run can ask. */
    fun answer(context: Context, call: MethodCall, result: MethodChannel.Result) {
        val store = Store.of(context)
        when (call.method) {
            "messages" -> result.success(store.messages())
            "logs" -> result.success(store.logs())
            "log" -> result.success(store.log(call.arguments as String))
            "group" -> result.success(store.group)
            "setGroup" -> {
                store.group = (call.arguments as String).trim()
                result.success(null)
            }
            "clear" -> result.success(store.clear())
            else -> result.notImplemented()
        }
    }
}
