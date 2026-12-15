package app.loyxky.rental

import android.app.ActivityOptions
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.EventChannel
import org.json.JSONObject
import java.lang.ref.WeakReference

/**
 * Single owner of the rental state on the phone. Everything runs on the main thread
 * (service ticker, MethodChannel calls, AlarmManager receiver), so no locking needed.
 *
 *  Dart (Firestore sync + UI) ──applyCommand──▶ RentalController ──▶ RentalStore (persist)
 *                                                  │ tick() every 1 s from RentalService
 *                                                  ├─▶ Notifier (sticky countdown, reminders)
 *                                                  ├─▶ AlarmController (max-volume "Bayad!")
 *                                                  ├─▶ MainActivity.applyKiosk (lock task)
 *                                                  ├─▶ KioskGuard (overlay + bounce-back without Device Owner)
 *                                                  └─▶ EventChannel → Dart (ticks / expired)
 *
 * Kiosk rule (rental phones only): the phone is locked to HULAM KO! whenever no session is
 * running (AVAILABLE, PAUSED, LOCKED). Only ACTIVE frees it. The owner can open it for a
 * few minutes (owner mode) with the PIN; it locks again by itself.
 */
object RentalController {
    private const val TAG = "LoyxkyRental"
    private lateinit var app: Context
    private lateinit var store: RentalStore
    private lateinit var rolePrefs: android.content.SharedPreferences
    private const val KEY_RENTAL_UNIT = "rentalUnit"
    private val main = Handler(Looper.getMainLooper())
    private var lastCheckpoint = 0L

    var state = RentalState()
        private set
    var sink: EventChannel.EventSink? = null
    private var activityRef: WeakReference<MainActivity>? = null
    val activity: MainActivity? get() = activityRef?.get()

    val initialized get() = ::app.isInitialized

    fun init(ctx: Context) {
        if (initialized) return
        app = ctx.applicationContext
        store = RentalStore(app)
        rolePrefs = app.getSharedPreferences("loyxky_native_role", Context.MODE_PRIVATE)
        Notifier.createChannels(app)
        state = RentalEngine.reconcileBoot(store.load(), clock())
        store.save(state)
        // Upgrade from a version without the role flag: a phone with a session is a rental phone.
        if (!rolePrefs.contains(KEY_RENTAL_UNIT) && state.status != RentalState.AVAILABLE) {
            rolePrefs.edit().putBoolean(KEY_RENTAL_UNIT, true).commit()
        }
        if (state.alarmActive) AlarmController.start(app)
        WakeScheduler.schedule(app, state, clock())
    }

    fun clock() = Clock(SystemClock.elapsedRealtime(), System.currentTimeMillis(), bootCount())

    private fun bootCount(): Int = try {
        Settings.Global.getInt(app.contentResolver, Settings.Global.BOOT_COUNT)
    } catch (e: Exception) {
        -1
    }

    fun snapshot(): Map<String, Any?> = state.toMap(SystemClock.elapsedRealtime()) + mapOf(
        "rentalUnit" to isRentalUnit,
        "kiosk" to kioskWanted(),
        "maintenanceMs" to maintenanceMs,
        "alarmTesting" to AlarmController.isTesting,
    )

    // ------------------------------------------------------------ role + kiosk

    /** Signed in as a rental phone. The owner's own phone (admin) never runs the service or the kiosk. */
    val isRentalUnit: Boolean get() = initialized && rolePrefs.getBoolean(KEY_RENTAL_UNIT, false)

    /** Role never decided yet (fresh install or upgrade): Dart decides on first sign-in. */
    val roleUnknown: Boolean get() = initialized && !rolePrefs.contains(KEY_RENTAL_UNIT)

    private var maintenanceUntil = 0L
    val maintenanceMs: Long get() = (maintenanceUntil - SystemClock.elapsedRealtime()).coerceAtLeast(0L)

    /** Locked to the app: rental phone, no running session, and not in owner mode. */
    fun kioskWanted(s: RentalState = state): Boolean =
        isRentalUnit && s.status != RentalState.ACTIVE && maintenanceMs == 0L

    fun setRentalUnit(on: Boolean) {
        val changed = rolePrefs.getBoolean(KEY_RENTAL_UNIT, false) != on || !rolePrefs.contains(KEY_RENTAL_UNIT)
        rolePrefs.edit().putBoolean(KEY_RENTAL_UNIT, on).commit()
        if (on) {
            RentalService.start(app)
            if (changed) {
                Notifier.updateLive(app, state, force = true)
                activity?.let { a -> main.post { a.applyKiosk() } }
            }
            emit("state")
            return
        }
        // Owner's phone (admin) or a phone the owner signed out: no session, no kiosk, no notification.
        maintenanceUntil = 0L
        if (state.status != RentalState.AVAILABLE || state.alarmActive) {
            val c = clock()
            commit(RentalState(anchorElapsed = c.elapsed, anchorWall = c.wall, anchorBoot = c.boot), c)
        }
        AlarmController.stop(app)
        RentalService.stop(app)
        Notifier.cancelAll(app)
        KioskGuard.hide(app)
        activity?.let { a -> main.post { a.applyKiosk() } }
        emit("state")
    }

    /** Owner mode: Home, other apps and Settings (incl. managing apps) open for [minutes]. */
    fun startMaintenance(minutes: Long) {
        if (!isRentalUnit) return
        val ms = minutes.coerceIn(1L, 60L) * 60_000L
        maintenanceUntil = SystemClock.elapsedRealtime() + ms
        KioskManager.unlockAppControl(app, minutes)
        KioskGuard.hide(app)
        activity?.let { a -> main.post { a.applyKiosk() } }
        emit("state")
    }

    /** Ends owner mode now (button, timer, any status change, or a new rental). */
    fun endMaintenance() {
        if (maintenanceUntil == 0L) return
        maintenanceUntil = 0L
        KioskManager.relockAppControl(app)
        activity?.let { a -> main.post { a.applyKiosk() } }
        if (kioskWanted()) launchLockScreen()
        emit("state")
    }

    // ------------------------------------------------------------ inputs

    /** Admin command from Firestore, or an owner action entered on the phone (PIN / biometrics). */
    fun applyCommand(cmd: Map<String, Any?>): Map<String, Any?> {
        val c = clock()
        val (next, effects) = RentalEngine.apply(state, cmd, c)
        commit(next, c)
        handleEffects(effects, next)
        return snapshot()
    }

    fun setUtang(utang: Double) {
        if (utang == state.utang) return
        state = state.copy(utang = utang)
        store.save(state)
        Notifier.updateLive(app, state, force = true)
    }

    /** Called every second by RentalService and by exact-alarm wake-ups. */
    fun tick() {
        if (!initialized) return
        val c = clock()
        val (ticked, effects) = RentalEngine.tick(state, c)
        var next = ticked
        // Checkpoint the anchor every 15 s (bounds what a clock change + reboot could gain).
        if (next.status == RentalState.ACTIVE && c.elapsed - lastCheckpoint >= 15_000L) {
            next = RentalEngine.reanchor(next, c)
            lastCheckpoint = c.elapsed
        }
        if (next != state) {
            val anchorOnly = next.copy(
                remainingMsAtAnchor = state.remainingMsAtAnchor,
                anchorElapsed = state.anchorElapsed,
                anchorWall = state.anchorWall,
                anchorBoot = state.anchorBoot,
            ) == state
            if (anchorOnly) {
                state = next
                store.save(next) // silent local checkpoint, nothing else changes
            } else {
                commit(next, c)
            }
        }
        handleEffects(effects, next)
        if (maintenanceUntil != 0L && maintenanceMs == 0L) endMaintenance()
        if (state.alarmActive) AlarmController.enforce(app)
        Notifier.updateLive(app, state)
        KioskGuard.update(app)
        emit("tick")
    }

    // ------------------------------------------------------------ transitions

    private fun commit(next: RentalState, c: Clock) {
        val before = state
        state = next
        store.save(next)
        if (before.alarmActive != next.alarmActive) {
            if (next.alarmActive) AlarmController.start(app) else AlarmController.stop(app)
        }
        if (before.status != next.status) {
            if (maintenanceUntil != 0L) {
                maintenanceUntil = 0L
                KioskManager.relockAppControl(app)
            }
            activity?.let { a -> main.post { a.applyKiosk() } }
            if (kioskWanted(next)) launchLockScreen()
            if (next.status == RentalState.LOCKED) Notifier.lockAlert(app, next) else Notifier.cancelLockAlert(app)
        }
        Notifier.updateLive(app, next, force = true)
        WakeScheduler.schedule(app, next, c)
        emit("state")
    }

    private fun handleEffects(effects: List<Effect>, s: RentalState) {
        for (e in effects) when (e) {
            Effect.REMIND_10 -> {
                Notifier.reminder(app, s, urgent = false)
                emit("reminder", mapOf("minutes" to 10))
            }
            Effect.REMIND_5 -> {
                Notifier.reminder(app, s, urgent = true)
                emit("reminder", mapOf("minutes" to 5))
            }
            Effect.EXPIRED -> {
                store.addPendingEvent(
                    JSONObject()
                        .put("type", "EXPIRED")
                        .put("sessionId", s.sessionId ?: JSONObject.NULL)
                        .put("renterId", s.renterId ?: JSONObject.NULL)
                        .put("renterName", s.renterName ?: JSONObject.NULL)
                        .put("isTestSession", s.isTest)
                        .put("atWallMs", System.currentTimeMillis()),
                )
                emit("expired")
            }
            Effect.TEST_ALARM -> {
                AlarmController.test(app, 5_000L)
                emit("state")
            }
        }
    }

    fun drainPendingEvents(): List<Map<String, Any?>> = store.drainPendingEvents()

    // ------------------------------------------------------------ activity / kiosk

    fun attachActivity(a: MainActivity) {
        activityRef = WeakReference(a)
    }

    fun detachActivity(a: MainActivity) {
        if (activityRef?.get() === a) activityRef = null
    }

    /**
     * Bring the app (lock screen) to the front. Device Owner is exempt from background-launch limits;
     * without it, the "Display over other apps" permission + KioskGuard's overlay allow it.
     */
    fun launchLockScreen(delayMs: Long = 0L) {
        main.postDelayed({
            if (!kioskWanted()) return@postDelayed
            val i = Intent(app, MainActivity::class.java).addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
            val opts = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && KioskManager.isLockTaskPermitted(app)) {
                ActivityOptions.makeBasic().setLockTaskEnabled(true).toBundle()
            } else {
                null
            }
            try {
                app.startActivity(i, opts)
            } catch (e: Exception) {
                Log.w(TAG, "Could not launch lock screen: ${e.message}")
            }
        }, delayMs)
    }

    /** Opens LOYXKY (no kiosk) so the owner sees the "Setup Owner Unlock" screen. */
    fun bringToFront() {
        main.post {
            val i = Intent(app, MainActivity::class.java).addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
            try {
                app.startActivity(i)
            } catch (e: Exception) {
                Log.w(TAG, "Could not bring app to front: ${e.message}")
            }
        }
    }

    fun emitState() = emit("state")

    private fun emit(type: String, extra: Map<String, Any?> = emptyMap()) {
        val s = sink ?: return
        try {
            s.success(snapshot() + extra + ("type" to type))
        } catch (e: Exception) {
            Log.w(TAG, "emit failed: ${e.message}")
        }
    }
}
