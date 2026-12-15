package app.loyxky.rental

import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

/**
 * FlutterFragmentActivity (required by local_auth) attached to the cached engine.
 * #7 Kiosk (rental phones): whenever no session is running (AVAILABLE / PAUSED / LOCKED)
 *    the phone stays on HULAM KO!.
 *      - Device Owner: silent lock task (no Home, no Recents, no notification shade).
 *      - Otherwise: KioskGuard (overlay + bounce back). startLockTask is NOT called, because
 *        without Device Owner it only shows the "App is pinned / No, thanks" prompt.
 * #8 Volume-down / mute are swallowed while the "Bayad!" alarm is sounding.
 */
class MainActivity : FlutterFragmentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        EngineHolder.ensure(this)
        RentalController.init(this)
        super.onCreate(savedInstanceState)
        RentalController.attachActivity(this)
        if (RentalController.isRentalUnit) RentalService.start(this)
    }

    override fun getCachedEngineId(): String = EngineHolder.ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onStart() {
        super.onStart()
        KioskGuard.activityVisible = true
        KioskGuard.hide(this)
    }

    override fun onResume() {
        super.onResume()
        RentalController.attachActivity(this)
        applyKiosk()
    }

    override fun onStop() {
        super.onStop()
        KioskGuard.activityVisible = false
        // Left the app while the phone should be locked (Home, Recents, another app): cover + come back.
        if (!isChangingConfigurations && RentalController.kioskWanted()) KioskGuard.update(this)
    }

    override fun onDestroy() {
        RentalController.detachActivity(this)
        super.onDestroy()
    }

    fun applyKiosk() {
        if (isFinishing || isDestroyed) return
        val s = RentalController.state
        // LOCKED / PAUSED: wake the screen and show over the system lock screen.
        if (RentalController.isRentalUnit && s.isLockedLike) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
            } else {
                @Suppress("DEPRECATION")
                window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
            }
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(false)
                setTurnScreenOn(false)
            } else {
                @Suppress("DEPRECATION")
                window.clearFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
            }
        }
        if (RentalController.kioskWanted() && KioskManager.isLockTaskPermitted(this)) {
            KioskManager.enterLockTask(this)
        } else {
            KioskManager.exitLockTask(this)
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (AlarmController.isActive &&
            (event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || event.keyCode == KeyEvent.KEYCODE_VOLUME_MUTE)
        ) {
            AlarmController.enforce(this)
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    /** Without Device Owner, Home can still leave the app: bounce straight back. */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (RentalController.kioskWanted() && !KioskManager.inLockTask(this)) {
            RentalController.launchLockScreen(300L)
        }
    }
}
