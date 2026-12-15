package app.loyxky.rental

import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

/**
 * FlutterFragmentActivity (required by local_auth) attached to the cached engine.
 * #7 Kiosk: while LOCKED or PAUSED → lock task pinning + keep screen on + show over keyguard.
 * #8 Volume-down / mute are swallowed while the "Bayad!" alarm is sounding.
 */
class MainActivity : FlutterFragmentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        EngineHolder.ensure(this)
        RentalController.init(this)
        super.onCreate(savedInstanceState)
        RentalController.attachActivity(this)
        RentalService.start(this)
    }

    override fun getCachedEngineId(): String = EngineHolder.ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onResume() {
        super.onResume()
        RentalController.attachActivity(this)
        applyKiosk(RentalController.state)
    }

    override fun onDestroy() {
        RentalController.detachActivity(this)
        super.onDestroy()
    }

    fun applyKiosk(s: RentalState) {
        if (isFinishing || isDestroyed) return
        if (s.isLockedLike) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
            } else {
                @Suppress("DEPRECATION")
                window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
            }
            KioskManager.enterLockTask(this)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(false)
                setTurnScreenOn(false)
            } else {
                @Suppress("DEPRECATION")
                window.clearFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
            }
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

    /** Without Device Owner, Home can still leave the pinned screen: bounce straight back. */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (RentalController.state.isLockedLike && !KioskManager.inLockTask(this)) {
            RentalController.launchLockScreen(400L)
        }
    }
}
