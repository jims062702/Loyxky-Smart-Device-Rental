package app.loyxky.rental

import android.app.Service
import android.content.Context
import android.content.Intent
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
 */
class RentalService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val ticker = object : Runnable {
        override fun run() {
            RentalController.tick()
            handler.postDelayed(this, 1_000L)
        }
    }

    override fun onCreate() {
        super.onCreate()
        RentalController.init(this)
        goForeground()
        handler.post(ticker)
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        goForeground()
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
        start(applicationContext)
        if (RentalController.state.isLockedLike) RentalController.launchLockScreen(500L)
    }

    override fun onDestroy() {
        handler.removeCallbacks(ticker)
        running = false
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val ACTION_REPOST = "app.loyxky.rental.REPOST_NOTIFICATION"

        @Volatile
        var running = false
            private set

        fun start(ctx: Context, action: String? = null) {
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
