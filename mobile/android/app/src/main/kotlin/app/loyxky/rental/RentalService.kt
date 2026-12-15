package app.loyxky.rental

import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Foreground service that owns the 1-second local countdown. It keeps the process
 * (and the cached Flutter engine with its Firestore listener) alive while the renter
 * uses other apps. START_STICKY + stopWithTask=false: it comes back if killed.
 * Nothing here ever writes to Firestore.
 * Runs ONLY on rental phones (never on the owner's phone in admin mode).
 */
class RentalService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val ticker = object : Runnable {
        override fun run() {
            RentalController.tick()
            handler.postDelayed(this, 1_000L)
        }
    }

    /** Screen on / unlocked: put the lock screen back at once (no waiting for the next tick). */
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = KioskGuard.update(context)
    }

    override fun onCreate() {
        super.onCreate()
        RentalController.init(this)
        goForeground()
        if (!RentalController.isRentalUnit) {
            stopSelf()
            return
        }
        handler.post(ticker)
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        runCatching { ContextCompat.registerReceiver(this, screenReceiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED) }
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        goForeground()
        if (!RentalController.isRentalUnit) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_REPOST) Notifier.updateLive(this, RentalController.state, force = true)
        return START_STICKY
    }

    private fun goForeground() {
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
        } else {
            0
        }
        try {
            ServiceCompat.startForeground(this, Notifier.ID_LIVE, Notifier.buildLive(this, RentalController.state), type)
        } catch (e: Exception) {
            Log.e("LoyxkyRental", "startForeground failed: ${e.message}")
        }
    }

    /** Swiped away from Recents: make sure enforcement continues. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        if (!RentalController.isRentalUnit) return
        start(applicationContext)
        if (RentalController.kioskWanted()) RentalController.launchLockScreen(500L)
    }

    override fun onDestroy() {
        handler.removeCallbacks(ticker)
        if (running) runCatching { unregisterReceiver(screenReceiver) }
        running = false
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val ACTION_REPOST = "app.loyxky.rental.REPOST_NOTIFICATION"

        @Volatile
        var running = false
            private set

        fun stop(ctx: Context) {
            runCatching { ctx.stopService(Intent(ctx, RentalService::class.java)) }
        }

        /** Rental phones only: the owner's phone never gets the service or its permanent notification. */
        fun start(ctx: Context, action: String? = null) {
            if (!RentalController.isRentalUnit) return
            val i = Intent(ctx, RentalService::class.java).apply { this.action = action }
            try {
                ContextCompat.startForegroundService(ctx, i)
            } catch (e: Exception) {
                // Background-start limits (not Device Owner yet). The next activity open restarts it.
                Log.w("LoyxkyRental", "Could not start service: ${e.message}")
            }
        }
    }
}
