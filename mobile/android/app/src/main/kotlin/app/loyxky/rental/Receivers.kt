package app.loyxky.rental

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.admin.DeviceAdminReceiver
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/**
 * Device Owner / Device Admin entry point. Hardening is applied as soon as the app becomes Device Owner.
 * Without Device Owner, an active Device Admin makes Android block Force stop and Clear storage, and
 * uninstalling first needs the admin turned off: that attempt is interrupted here (screen locks, the
 * lock screen comes back) unless the owner opened owner mode with the PIN.
 */
class LoyxkyDeviceAdminReceiver : DeviceAdminReceiver() {
    override fun onEnabled(context: Context, intent: Intent) {
        super.onEnabled(context, intent)
        RentalController.init(context)
        KioskManager.applyHardening(context)
        RentalController.emitState()
    }

    override fun onDisableRequested(context: Context, intent: Intent): CharSequence {
        RentalController.init(context)
        if (RentalController.isRentalUnit && RentalController.maintenanceMs == 0L) {
            KioskManager.lockNowIfAdmin(context)
            RentalController.launchLockScreen(400L)
        }
        return "HULAM KO! protects this rental phone. Only the owner can turn this off: open HULAM KO!, " +
            "tap Owner, then Remove protection (needs the protection password)."
    }

    override fun onDisabled(context: Context, intent: Intent) {
        super.onDisabled(context, intent)
        RentalController.init(context)
        RentalController.emitState()
    }
}

/**
 * #4 Boot persistence: on BOOT_COMPLETED restore the persisted countdown / lock,
 * restart the foreground service and auto-launch LOYXKY (straight into the lock
 * screen if the unit was LOCKED or PAUSED).
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Log.i("LoyxkyBoot", "Restoring rental state after ${intent.action}")
        RentalController.init(context) // reconciles elapsedRealtime after reboot
        // The owner's own phone (admin): nothing to restore, no service, no auto-launch.
        if (!RentalController.isRentalUnit && !RentalController.roleUnknown) return
        EngineHolder.ensure(context) // Dart side: Firestore sync resumes (and decides the role if unknown)
        if (!RentalController.isRentalUnit) return
        KioskManager.applyHardening(context)
        RentalService.start(context)
        if (RentalController.kioskWanted()) {
            RentalController.launchLockScreen()
        } else {
            val launch = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            runCatching { context.startActivity(launch) }
        }
    }
}

/** Exact-alarm wake-ups (10m / 5m / 00:00 while dozing) and sticky-notification re-spawn. */
class InternalReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        RentalController.init(context)
        if (!RentalController.isRentalUnit) return
        when (intent.action) {
            ACTION_WAKE -> {
                RentalService.start(context)
                RentalController.tick()
            }
            ACTION_RESPAWN -> {
                if (RentalService.running) Notifier.updateLive(context, RentalController.state, force = true)
                else RentalService.start(context, RentalService.ACTION_REPOST)
            }
        }
    }

    companion object {
        const val ACTION_WAKE = "app.loyxky.rental.WAKE"
        const val ACTION_RESPAWN = "app.loyxky.rental.RESPAWN"
    }
}

/** Schedules the next milestone (10m reminder, 5m reminder, or 00:00) with an exact alarm. */
object WakeScheduler {
    fun schedule(ctx: Context, s: RentalState, c: Clock) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val pi = PendingIntent.getBroadcast(
            ctx,
            11,
            Intent(ctx, InternalReceiver::class.java).setAction(InternalReceiver.ACTION_WAKE),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        if (s.status != RentalState.ACTIVE) {
            am.cancel(pi)
            return
        }
        val rem = s.remainingMs(c.elapsed)
        val (r10, r5) = RentalEngine.thresholds(s.isTest)
        val next = listOfNotNull(
            (rem - r10).takeIf { !s.remind10Fired && it > 0 },
            (rem - r5).takeIf { !s.remind5Fired && it > 0 },
            rem,
        ).minOrNull()?.coerceAtLeast(500L) ?: return
        val at = c.elapsed + next
        try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()) {
                am.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, pi)
            }
        } catch (e: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, pi)
        }
    }
}
