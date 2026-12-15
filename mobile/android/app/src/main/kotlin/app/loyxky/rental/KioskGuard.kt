package app.loyxky.rental

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.Context
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Kiosk enforcement for rental phones that are NOT Device Owner (Device Owner uses the
 * silent, unbreakable lock task instead).
 *
 * Whenever the phone should be locked (no session running) but HULAM KO! is not on
 * screen, e.g. the renter pressed Home or opened another app:
 *   1. a full-screen overlay covers everything (needs "Display over other apps"), and
 *   2. the lock screen is brought back to the front every ~1.5 s.
 *
 * Without Device Owner this is best effort: the notification shade stays reachable.
 * Device Owner is the only fully locked setup (docs/DEVICE_OWNER_SETUP.md).
 */
object KioskGuard {
    private const val TAG = "LoyxkyKioskGuard"

    /** MainActivity between onStart and onStop. */
    @Volatile
    var activityVisible = false

    private var overlay: View? = null
    private var title: TextView? = null
    private var clock: TextView? = null
    private var detail: TextView? = null
    private var lastLaunch = 0L

    /** Called every second by the service, on screen-on / unlock, and when the app leaves the screen. */
    fun update(ctx: Context) {
        val app = ctx.applicationContext
        val enforce = RentalController.kioskWanted() && !activityVisible && interactive(app)
        if (!enforce) {
            hide(app)
            return
        }
        if (!KioskManager.isDeviceOwner(app)) show(app)
        refreshText()
        val now = SystemClock.elapsedRealtime()
        if (now - lastLaunch >= 1_500L) {
            lastLaunch = now
            RentalController.launchLockScreen()
        }
    }

    fun hide(ctx: Context) {
        val v = overlay ?: return
        overlay = null
        title = null
        clock = null
        detail = null
        runCatching { ctx.applicationContext.getSystemService(WindowManager::class.java).removeView(v) }
    }

    private fun interactive(ctx: Context): Boolean {
        val pm = ctx.getSystemService(PowerManager::class.java)
        val km = ctx.getSystemService(KeyguardManager::class.java)
        // Screen off or still on the system lock screen: nothing to cover yet.
        return pm.isInteractive && !km.isKeyguardLocked
    }

    private fun show(app: Context) {
        if (overlay != null || !KioskManager.canDrawOverlays(app)) return
        val view = build(app)
        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.OPAQUE,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        try {
            app.getSystemService(WindowManager::class.java).addView(view, lp)
            overlay = view
            view.requestFocus()
        } catch (e: Exception) {
            Log.w(TAG, "Overlay failed: ${e.message}")
        }
    }

    private fun refreshText() {
        val s = RentalController.state
        val rem = s.remainingMs(SystemClock.elapsedRealtime())
        when (s.status) {
            RentalState.PAUSED -> {
                title?.text = "Paused"
                clock?.text = Notifier.clock(rem, false)
                clock?.visibility = View.VISIBLE
                detail?.text = "Time left is frozen. Only the owner can resume it."
            }
            RentalState.LOCKED -> {
                title?.text = if (s.lockReason == "REMOTE") "Locked by the owner" else "Time's up"
                clock?.text = "00:00:00"
                clock?.visibility = View.VISIBLE
                detail?.text = "Bayad, bayad! Pay the owner to keep using this phone."
            }
            else -> {
                title?.text = "This phone is locked"
                clock?.visibility = View.GONE
                detail?.text = "No session yet. Ask the owner to start your rental time."
            }
        }
    }

    @SuppressLint("SetTextI18n", "ClickableViewAccessibility")
    private fun build(ctx: Context): View {
        val dp = ctx.resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()

        val root = FrameLayout(ctx).apply {
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(0xFF12141B.toInt(), 0xFF0A0B10.toInt(), 0xFF07080B.toInt()),
            )
            isClickable = true // swallow every touch: nothing underneath can be used
            isFocusable = true
            isFocusableInTouchMode = true
            setOnKeyListener { _, keyCode, _ -> keyCode == KeyEvent.KEYCODE_BACK }
        }
        val col = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(px(32), 0, px(32), 0)
        }
        col.addView(
            ImageView(ctx).apply {
                setImageResource(R.drawable.splash_logo)
                adjustViewBounds = true
                scaleType = ImageView.ScaleType.FIT_CENTER
            },
            LinearLayout.LayoutParams(px(112), px(131)),
        )
        col.addView(
            TextView(ctx).apply {
                text = "HULAM KO!"
                textSize = 12f
                letterSpacing = 0.24f
                setTextColor(0xFF71717A.toInt())
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                gravity = Gravity.CENTER
            },
            LinearLayout.LayoutParams(-2, -2).apply { topMargin = px(18) },
        )
        title = TextView(ctx).apply {
            textSize = 26f
            setTextColor(0xFFFAFAFA.toInt())
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            gravity = Gravity.CENTER
        }
        col.addView(title, LinearLayout.LayoutParams(-2, -2).apply { topMargin = px(10) })
        clock = TextView(ctx).apply {
            textSize = 44f
            setTextColor(0xFFFAFAFA.toInt())
            typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
            fontFeatureSettings = "tnum"
            gravity = Gravity.CENTER
        }
        col.addView(clock, LinearLayout.LayoutParams(-2, -2).apply { topMargin = px(6) })
        detail = TextView(ctx).apply {
            textSize = 15f
            setTextColor(0xFFA1A1AA.toInt())
            gravity = Gravity.CENTER
            setLineSpacing(0f, 1.25f)
        }
        col.addView(detail, LinearLayout.LayoutParams(-2, -2).apply { topMargin = px(10) })
        col.addView(
            TextView(ctx).apply {
                text = "Open HULAM KO!"
                textSize = 15f
                setTextColor(0xFF0A0B10.toInt())
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                gravity = Gravity.CENTER
                background = GradientDrawable().apply {
                    cornerRadius = px(14).toFloat()
                    setColor(0xFFFAFAFA.toInt())
                }
                setPadding(px(28), px(14), px(28), px(14))
                setOnClickListener {
                    lastLaunch = SystemClock.elapsedRealtime()
                    RentalController.launchLockScreen()
                }
            },
            LinearLayout.LayoutParams(-2, -2).apply { topMargin = px(28) },
        )
        root.addView(col, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER))
        refreshText()
        return root
    }
}
