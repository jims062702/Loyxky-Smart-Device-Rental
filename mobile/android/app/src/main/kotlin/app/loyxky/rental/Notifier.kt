package app.loyxky.rental

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import java.util.Locale

/**
 * Sticky live countdown (ongoing, re-spawned if dismissed), 10m / 5m reminders, and
 * the full-screen lock alert. Android 14+ lets users swipe away ongoing notifications,
 * EXCEPT for Device Owner apps; we also re-post on dismiss and on every tick.
 */
object Notifier {
    const val CH_LIVE = "loyxky_live"
    const val CH_REMIND = "loyxky_reminder"
    const val CH_URGENT = "loyxky_urgent"
    const val CH_LOCK = "loyxky_lock"
    const val ID_LIVE = 7001
    const val ID_REMIND = 7002
    const val ID_LOCK = 7003

    const val REMIND_10 = "10 minutos na lang ang nabilin sa imong oras!"
    const val REMIND_5 = "5 minutos na lang! Palihug pag-extend o i-uli na ang unit."

    private var lastLiveText: String? = null

    fun createChannels(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val alarmAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        nm.createNotificationChannels(
            listOf(
                NotificationChannel(CH_LIVE, "Rental countdown", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Remaining rental time (rental phones only)"
                    setShowBadge(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setSound(null, null)
                    enableVibration(false)
                },
                NotificationChannel(CH_REMIND, "10-minute reminder", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Chime when 10 minutes remain"
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION), alarmAttrs)
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 250, 150, 250)
                },
                NotificationChannel(CH_URGENT, "5-minute urgent alert", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Urgent alert + vibration when 5 minutes remain"
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION), alarmAttrs)
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 600, 200, 600, 200, 900)
                    enableLights(true)
                    lightColor = Color.RED
                },
                NotificationChannel(CH_LOCK, "Unit locked", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Shown full-screen when the unit locks"
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setSound(null, null) // the alarm itself plays on STREAM_ALARM
                },
            ),
        )
    }

    fun clock(totalMs: Long, compact: Boolean): String {
        val s = (totalMs + 999) / 1000 // round up so 00:00 only shows at expiry
        val h = s / 3600
        val m = (s % 3600) / 60
        val sec = s % 60
        return if (compact && h == 0L) String.format(Locale.US, "%02d:%02d", m, sec)
        else String.format(Locale.US, "%02d:%02d:%02d", h, m, sec)
    }

    fun peso(v: Double): String =
        if (v % 1.0 == 0.0) "₱${v.toLong()}" else String.format(Locale.US, "₱%.2f", v)

    private fun liveText(s: RentalState): Pair<String, String> {
        val rem = s.remainingMs(SystemClock.elapsedRealtime())
        return when (s.status) {
            RentalState.ACTIVE ->
                if (s.isTest) "TEST MODE: ${clock(rem, true)} left" to "1-minute owner test • locks with the alarm when it ends"
                else "${clock(rem, false)} left" + (if (s.utang > 0) " • Utang ${peso(s.utang)}" else "") to
                    (s.renterName?.takeIf { it.isNotBlank() } ?: "Walk-in")
            RentalState.PAUSED -> "Paused • ${clock(rem, false)} left" to "Time is frozen. Only the owner can resume it."
            RentalState.LOCKED -> "Locked — Bayad, bayad!" to
                (if (s.lockReason == "REMOTE") "Locked by the owner." else "Time is up.") + " Pay the owner to continue."
            else -> "Phone locked" to "No session yet. Ask the owner to start your rental time."
        }
    }

    private fun openApp(ctx: Context): PendingIntent = PendingIntent.getActivity(
        ctx,
        1,
        Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun buildLive(ctx: Context, s: RentalState): Notification {
        val (title, text) = liveText(s)
        // If the user swipes it away anyway, re-post it immediately.
        val respawn = PendingIntent.getBroadcast(
            ctx,
            2,
            Intent(ctx, InternalReceiver::class.java).setAction(InternalReceiver.ACTION_RESPAWN),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(ctx, CH_LIVE)
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setShowWhen(false)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setColor(if (s.status == RentalState.LOCKED) Color.RED else Color.parseColor("#14B8A6"))
            .setContentIntent(openApp(ctx))
            .setDeleteIntent(respawn)
            .build()
            .apply { flags = flags or Notification.FLAG_NO_CLEAR or Notification.FLAG_ONGOING_EVENT }
    }

    /** Re-posts only when the text changed (once per second while ACTIVE), or when forced. */
    fun updateLive(ctx: Context, s: RentalState, force: Boolean = false) {
        if (!RentalController.isRentalUnit) return // owner's phone: never a permanent notification
        val text = liveText(s).first
        if (!force && text == lastLiveText) return
        lastLiveText = text
        try {
            ctx.getSystemService(NotificationManager::class.java).notify(ID_LIVE, buildLive(ctx, s))
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS not granted yet (granted automatically under Device Owner).
        }
    }

    fun reminder(ctx: Context, s: RentalState, urgent: Boolean) {
        val prefix = if (s.isTest) "[TEST] " else ""
        val body = prefix + if (urgent) REMIND_5 else REMIND_10
        val n = NotificationCompat.Builder(ctx, if (urgent) CH_URGENT else CH_REMIND)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(if (urgent) "⚠ 5 minutos na lang!" else "⏰ 10 minutos na lang!")
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setColor(if (urgent) Color.RED else Color.parseColor("#F59E0B"))
            .setAutoCancel(true)
            .setContentIntent(openApp(ctx))
            .build()
        try {
            ctx.getSystemService(NotificationManager::class.java).notify(ID_REMIND, n)
        } catch (_: SecurityException) {
        }
    }

    /** Full-screen intent: wakes the screen onto the lock UI even if the activity launch was blocked. */
    fun lockAlert(ctx: Context, s: RentalState) {
        val fullScreen = PendingIntent.getActivity(
            ctx,
            3,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = NotificationCompat.Builder(ctx, CH_LOCK)
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentTitle("Locked — Bayad, bayad, bayad, bayad!")
            .setContentText(if (s.lockReason == "REMOTE") "Locked by the owner." else "Nahuman na ang imong oras.")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setFullScreenIntent(fullScreen, true)
            .setColor(Color.RED)
            .build()
        try {
            ctx.getSystemService(NotificationManager::class.java).notify(ID_LOCK, n)
        } catch (_: SecurityException) {
        }
    }

    /** Admin mode / owner signed the phone out: remove every rental notification. */
    fun cancelAll(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        listOf(ID_LIVE, ID_REMIND, ID_LOCK).forEach { runCatching { nm.cancel(it) } }
        lastLiveText = null
    }

    fun cancelLockAlert(ctx: Context) {
        ctx.getSystemService(NotificationManager::class.java).cancel(ID_LOCK)
    }
}
