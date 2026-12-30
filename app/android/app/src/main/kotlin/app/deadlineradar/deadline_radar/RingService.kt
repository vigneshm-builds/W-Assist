package app.deadlineradar.deadline_radar

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator

/** Rings and vibrates until the student stops it, for a minute at most. */
class RingService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var awake: PowerManager.WakeLock? = null
    private val unanswered = Runnable {
        val now = System.currentTimeMillis()
        val (more, missed) = ringing.partition { it.unanswered(now) != null }
        if (more.isNotEmpty()) Alarms.add(this, more.mapNotNull { it.unanswered(now) })
        missed.filter { it.round > 0 }.forEach { tell(this, it, "Missed alarm") }
        end()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            RING -> ring(Alarms.fromJson(intent.getStringExtra(ALARMS)!!))
            AGAIN -> {
                val now = System.currentTimeMillis()
                Alarms.add(this, ringing.filter { it.round > 0 }.map { it.again(now) })
                end()
            }
            KEEP -> if (ringing.isEmpty()) {
                end()
            } else {
                getSystemService(NotificationManager::class.java).notify(ID, notice())
                onChanged?.invoke()
            }
            else -> end()
        }
        return START_NOT_STICKY
    }

    private fun ring(alarms: List<Alarm>) {
        ringing = (alarms + ringing).distinctBy { it.deadline }
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notice(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED)
        } else {
            startForeground(ID, notice())
        }
        if (awake == null) {
            awake = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "deadline_radar:ring").apply { acquire(LIMIT + 10_000) }
        }
        // On a call it only vibrates.
        val mode = (getSystemService(Context.AUDIO_SERVICE) as AudioManager).mode
        val isOnCall = mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION
        if (isOnCall || ringing.any { it.vibrates }) vibrate()
        if (ringing.any { it.rings } && !isOnCall && player == null) player = play()
        main.removeCallbacks(unanswered)
        main.postDelayed(unanswered, LIMIT)
        onChanged?.invoke()
    }

    /** The alarm sound of the phone at its alarm volume, also when it is silent. */
    private fun play(): MediaPlayer? {
        val sounds = listOf(RingtoneManager.TYPE_ALARM, RingtoneManager.TYPE_RINGTONE, RingtoneManager.TYPE_NOTIFICATION)
        for (sound in sounds.mapNotNull(RingtoneManager::getDefaultUri)) {
            val player = MediaPlayer()
            try {
                player.setAudioAttributes(attributes())
                player.setDataSource(this, sound)
                player.isLooping = true
                player.prepare()
                player.start()
                return player
            } catch (_: Exception) {
                player.release()
            }
        }
        return null
    }

    private fun attributes() = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()

    @Suppress("DEPRECATION")
    private fun vibrate() {
        val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        val beat = longArrayOf(0, 600, 300, 600, 900)
        when {
            Build.VERSION.SDK_INT >= 33 -> vibrator.vibrate(
                VibrationEffect.createWaveform(beat, 0), VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM),
            )
            Build.VERSION.SDK_INT >= 26 -> vibrator.vibrate(VibrationEffect.createWaveform(beat, 0), attributes())
            else -> vibrator.vibrate(beat, 0, attributes())
        }
    }

    private fun notice(): Notification {
        val screen = PendingIntent.getActivity(
            this, 901, Intent(this, RingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notice = builder(this).setContentTitle(Alarm.title(ringing)).setContentText(ringing.first().body)
            .setCategory(Notification.CATEGORY_ALARM).setOngoing(true).setContentIntent(screen)
            .setFullScreenIntent(screen, true).addAction(button("Stop", STOP))
        if (ringing.any { it.round > 0 }) notice.addAction(button("Again in 10 minutes", AGAIN))
        return notice.build()
    }

    @Suppress("DEPRECATION")
    private fun button(text: String, action: String) = Notification.Action.Builder(
        0, text,
        PendingIntent.getService(
            this, 0, Intent(this, RingService::class.java).setAction(action), PendingIntent.FLAG_IMMUTABLE,
        ),
    ).build()

    private fun end() {
        ringing = emptyList()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        onChanged?.invoke()
    }

    override fun onDestroy() {
        main.removeCallbacks(unanswered)
        player?.release()
        player = null
        (getSystemService(Context.VIBRATOR_SERVICE) as Vibrator).cancel()
        awake?.takeIf { it.isHeld }?.release()
        awake = null
        super.onDestroy()
    }

    companion object {
        private const val LIMIT = 60_000L
        private const val ID = 902
        private const val CHANNEL = "alarm"
        private const val ALARMS = "alarms"
        private const val RING = "ring"
        private const val KEEP = "keep"
        const val STOP = "stop"
        const val AGAIN = "again"

        /** What rings now. Only used on the main thread. */
        var ringing: List<Alarm> = emptyList()
            private set
        var onChanged: (() -> Unit)? = null

        fun start(context: Context, alarms: List<Alarm>) {
            val intent = Intent(context, RingService::class.java).setAction(RING).putExtra(ALARMS, Alarms.toJson(alarms))
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        }

        fun tell(context: Context, action: String) {
            if (ringing.isNotEmpty()) context.startService(Intent(context, RingService::class.java).setAction(action))
        }

        /** A notification that stays, for an alarm that does not ring. */
        fun tell(context: Context, alarm: Alarm, what: String) {
            val open = PendingIntent.getActivity(
                context, alarm.deadline.hashCode(),
                Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    .apply { if (alarm.group != Wake.GROUP) putExtra(MainActivity.DEADLINE, alarm.deadline) },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            context.getSystemService(NotificationManager::class.java).notify(
                "missed", alarm.deadline.hashCode(),
                builder(context).setContentTitle("$what: ${alarm.title}").setContentText(alarm.body)
                    .setAutoCancel(true).setContentIntent(open).build(),
            )
        }

        /** Falls silent for what is done or has no alarm any more. */
        fun keepOnly(context: Context, kept: Set<String>, unknown: Set<String>) {
            keep(context, ringing.filter { it.round == 0 } + Alarm.still(ringing.filter { it.round > 0 }, kept, unknown))
        }

        fun keep(context: Context, left: List<Alarm>) {
            if (left.size == ringing.size) return
            ringing = left
            context.startService(Intent(context, RingService::class.java).setAction(KEEP))
        }

        /** Without a sound of its own: the service makes that. */
        @Suppress("DEPRECATION")
        private fun builder(context: Context): Notification.Builder {
            if (Build.VERSION.SDK_INT < 26) {
                return Notification.Builder(context).setSmallIcon(R.drawable.ic_notice).setPriority(Notification.PRIORITY_MAX)
            }
            val channel = NotificationChannel(CHANNEL, "Alarms", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "Only for the deadlines and people you chose"
            channel.setSound(null, null)
            channel.enableVibration(false)
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
            return Notification.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_notice)
        }
    }
}
