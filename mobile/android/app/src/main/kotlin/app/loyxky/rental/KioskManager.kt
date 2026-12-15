package app.loyxky.rental

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.UserManager
import android.provider.Settings
import android.util.Log

/**
 * Device Owner policies (set once with:
 *   adb shell dpm set-device-owner app.loyxky.rental/.LoyxkyDeviceAdminReceiver)
 *
 *  #2 DISALLOW_CONFIG_DATE_TIME + auto time       → no clock tampering
 *  #3 setUserControlDisabledPackages + uninstall  → no force-stop / clear-data / uninstall
 *     DISALLOW_APPS_CONTROL                        → no Clear cache / Clear storage / Force stop for ANY app
 *  #5 DISALLOW_SAFE_BOOT                          → no safe mode
 *  #6 DISALLOW_FACTORY_RESET                      → no factory reset
 *  #7 setLockTaskPackages + startLockTask         → silent kiosk whenever no session is running
 *
 * Without Device Owner (best effort, see KioskGuard):
 *  - Device Admin (owner taps "Activate" once): Android itself greys out Force stop and Clear
 *    storage for an active admin app, and uninstalling first needs the admin turned off.
 *  - "Display over other apps": full-screen overlay + bounce back to the lock screen.
 *  - startLockTask is NOT used: without Device Owner it only shows the escapable
 *    "App is pinned / No, thanks" prompt.
 */
object KioskManager {
    private const val TAG = "LoyxkyKiosk"

    // Shown by Android itself on "Blocked by your admin" screens (uninstall, factory reset, force stop).
    // Android has no way to put a password box on those screens: removal happens only inside
    // LOYXKY (Owner → Remove protection), behind the protection password the admin sets.
    private const val SHORT_SUPPORT = "Protected by HULAM KO! Only the owner can remove this app or reset this phone."
    private const val LONG_SUPPORT = "This rental phone is protected by HULAM KO! Uninstalling the app, factory reset and " +
        "safe mode are turned off. Only the owner can turn them back on, with the protection password."

    fun admin(ctx: Context) = ComponentName(ctx, LoyxkyDeviceAdminReceiver::class.java)
    private fun dpm(ctx: Context) = ctx.getSystemService(DevicePolicyManager::class.java)

    fun isDeviceOwner(ctx: Context): Boolean = dpm(ctx).isDeviceOwnerApp(ctx.packageName)

    fun isLockTaskPermitted(ctx: Context): Boolean = dpm(ctx).isLockTaskPermitted(ctx.packageName)

    /** Device Admin (also true for Device Owner): Android blocks Force stop / Clear storage / plain uninstall. */
    fun isAdminActive(ctx: Context): Boolean = dpm(ctx).isAdminActive(admin(ctx))

    fun canDrawOverlays(ctx: Context): Boolean = Settings.canDrawOverlays(ctx)

    /** Kiosk without Device Owner can still be left via the notification shade, so it is "best effort". */
    fun lockNowIfAdmin(ctx: Context) {
        if (isAdminActive(ctx)) runCatching { dpm(ctx).lockNow() }
    }

    /** Applies every anti-tamper policy. Safe to call repeatedly (on every app start). */
    @SuppressLint("NewApi")
    fun applyHardening(ctx: Context, blockUsbDebugging: Boolean = false): Map<String, Boolean> {
        if (!isDeviceOwner(ctx)) return protections(ctx)
        val dpm = dpm(ctx)
        val admin = admin(ctx)
        val pkg = ctx.packageName
        fun attempt(name: String, block: () -> Unit) = try {
            block()
        } catch (e: Exception) {
            Log.w(TAG, "$name failed: ${e.message}")
        }

        // #7 Kiosk: only LOYXKY may pin itself; nothing (no Home/Recents/notifications) while pinned.
        attempt("lockTaskPackages") { dpm.setLockTaskPackages(admin, arrayOf(pkg)) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            attempt("lockTaskFeatures") { dpm.setLockTaskFeatures(admin, DevicePolicyManager.LOCK_TASK_FEATURE_NONE) }
        }
        // #5 #6 #2
        attempt("safeBoot") { dpm.addUserRestriction(admin, UserManager.DISALLOW_SAFE_BOOT) }
        attempt("factoryReset") { dpm.addUserRestriction(admin, UserManager.DISALLOW_FACTORY_RESET) }
        attempt("dateTime") { dpm.addUserRestriction(admin, UserManager.DISALLOW_CONFIG_DATE_TIME) }
        attempt("addUser") { dpm.addUserRestriction(admin, UserManager.DISALLOW_ADD_USER) }
        attempt("autoTime") {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) dpm.setAutoTimeEnabled(admin, true)
            else @Suppress("DEPRECATION") dpm.setAutoTimeRequired(admin, true)
        }
        // #3 Anti-uninstall / force-stop / clear-data
        attempt("uninstall") { dpm.setUninstallBlocked(admin, pkg, true) }
        attempt("supportMessage") {
            dpm.setShortSupportMessage(admin, SHORT_SUPPORT)
            dpm.setLongSupportMessage(admin, LONG_SUPPORT)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            attempt("userControl") { dpm.setUserControlDisabledPackages(admin, listOf(pkg)) }
        }
        // setUserControlDisabledPackages leaves "Clear cache" open, so app control is locked for every app:
        // no Clear cache, Clear storage, Force stop, Disable or Uninstall in Settings. Owner mode lifts it
        // for a while (unlockAppControl; this app stays covered by the two lines above); it comes back on
        // every app start, reboot, rental start and when owner mode ends.
        relock?.let(main::removeCallbacks)
        attempt("appsControl") { dpm.addUserRestriction(admin, UserManager.DISALLOW_APPS_CONTROL) }
        if (blockUsbDebugging) attempt("debugging") { dpm.addUserRestriction(admin, UserManager.DISALLOW_DEBUGGING_FEATURES) }
        // Runtime permissions granted silently (no renter-facing prompts).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            attempt("postNotifications") {
                dpm.setPermissionGrantState(admin, pkg, Manifest.permission.POST_NOTIFICATIONS, DevicePolicyManager.PERMISSION_GRANT_STATE_GRANTED)
            }
        }
        return protections(ctx)
    }

    /** Owner-only (protection password) decommission: lifts every policy and releases Device Owner / Admin. */
    @SuppressLint("NewApi")
    fun removeHardening(ctx: Context, releaseDeviceOwner: Boolean): Map<String, Boolean> {
        if (!isDeviceOwner(ctx)) {
            if (releaseDeviceOwner && isAdminActive(ctx)) runCatching { dpm(ctx).removeActiveAdmin(admin(ctx)) }
            return protections(ctx)
        }
        val dpm = dpm(ctx)
        val admin = admin(ctx)
        val pkg = ctx.packageName
        listOf(
            UserManager.DISALLOW_SAFE_BOOT,
            UserManager.DISALLOW_FACTORY_RESET,
            UserManager.DISALLOW_CONFIG_DATE_TIME,
            UserManager.DISALLOW_ADD_USER,
            UserManager.DISALLOW_APPS_CONTROL,
            UserManager.DISALLOW_DEBUGGING_FEATURES,
        ).forEach { r -> runCatching { dpm.clearUserRestriction(admin, r) } }
        runCatching { dpm.setUninstallBlocked(admin, pkg, false) }
        runCatching { dpm.setShortSupportMessage(admin, null) }
        runCatching { dpm.setLongSupportMessage(admin, null) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) runCatching { dpm.setUserControlDisabledPackages(admin, emptyList()) }
        runCatching { dpm.setLockTaskPackages(admin, emptyArray()) }
        if (releaseDeviceOwner) runCatching { @Suppress("DEPRECATION") dpm.clearDeviceOwnerApp(pkg) }
        return protections(ctx)
    }

    private val main = Handler(Looper.getMainLooper())
    private var relock: Runnable? = null

    /**
     * Owner only (protection password): lets the owner manage apps in Settings, e.g. uninstall a game a
     * renter left behind. LOYXKY itself stays protected (uninstall blocked, Device Owner). Locks again by
     * itself after [minutes], and on the next app start, reboot or rental start.
     */
    fun relockAppControl(ctx: Context) {
        relock?.let(main::removeCallbacks)
        relock = null
        if (!isDeviceOwner(ctx)) return
        runCatching { dpm(ctx).addUserRestriction(admin(ctx), UserManager.DISALLOW_APPS_CONTROL) }
    }

    fun unlockAppControl(ctx: Context, minutes: Long): Map<String, Boolean> {
        if (!isDeviceOwner(ctx)) return protections(ctx)
        val app = ctx.applicationContext
        runCatching { dpm(app).clearUserRestriction(admin(app), UserManager.DISALLOW_APPS_CONTROL) }
        relock?.let(main::removeCallbacks)
        val r = Runnable { runCatching { dpm(app).addUserRestriction(admin(app), UserManager.DISALLOW_APPS_CONTROL) } }
        relock = r
        main.postDelayed(r, minutes.coerceIn(1, 60) * 60_000)
        return protections(app)
    }

    @SuppressLint("NewApi")
    fun protections(ctx: Context): Map<String, Boolean> {
        val owner = isDeviceOwner(ctx)
        val dpm = dpm(ctx)
        val pkg = ctx.packageName
        val restrictions = if (owner) runCatching { dpm.getUserRestrictions(admin(ctx)) }.getOrNull() else null
        fun r(key: String) = restrictions?.getBoolean(key) == true
        val userControl = owner && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            runCatching { dpm.getUserControlDisabledPackages(admin(ctx)).contains(pkg) }.getOrDefault(false)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            ctx.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
        return mapOf(
            "deviceOwner" to owner,
            "deviceAdmin" to isAdminActive(ctx),
            "overlay" to canDrawOverlays(ctx),
            "userControlDisabled" to (userControl || r(UserManager.DISALLOW_APPS_CONTROL)),
            "appsControlLocked" to r(UserManager.DISALLOW_APPS_CONTROL),
            "uninstallBlocked" to (owner && runCatching { dpm.isUninstallBlocked(admin(ctx), pkg) }.getOrDefault(false)),
            "safeBootBlocked" to r(UserManager.DISALLOW_SAFE_BOOT),
            "factoryResetBlocked" to r(UserManager.DISALLOW_FACTORY_RESET),
            "dateTimeLocked" to r(UserManager.DISALLOW_CONFIG_DATE_TIME),
            "lockTaskAllowed" to isLockTaskPermitted(ctx),
            "exactAlarms" to exact,
            "batteryUnrestricted" to ctx.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(pkg),
            "dndAccess" to ctx.getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted,
        )
    }

    // ------------------------------------------------------------ lock task

    fun inLockTask(a: Activity): Boolean =
        a.getSystemService(ActivityManager::class.java).lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE

    /** With Device Owner: silent full kiosk. Without: Android "screen pinning" prompt (escapable). */
    fun enterLockTask(a: Activity) {
        if (inLockTask(a)) return
        try {
            a.startLockTask()
        } catch (e: Exception) {
            Log.w(TAG, "startLockTask failed: ${e.message}")
        }
    }

    fun exitLockTask(a: Activity) {
        if (!inLockTask(a)) return
        try {
            a.stopLockTask()
        } catch (e: Exception) {
            Log.w(TAG, "stopLockTask failed: ${e.message}")
        }
    }

    // ------------------------------------------------------------ owner setup helpers

    /** Android's "Activate device admin app?" screen (no Device Owner needed). */
    fun requestDeviceAdmin(a: Activity): Boolean = runCatching {
        a.startActivity(
            Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN)
                .putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, admin(a))
                .putExtra(
                    DevicePolicyManager.EXTRA_ADD_EXPLANATION,
                    "Blocks Force stop, Clear storage and uninstalling HULAM KO! on this rental phone. " +
                        "Only the owner can turn it off, with the protection password.",
                ),
        )
    }.isSuccess

    /** "Display over other apps": lets the lock screen cover other apps and come back by itself. */
    fun requestOverlayPermission(a: Activity): Boolean = runCatching {
        a.startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${a.packageName}")))
    }.isSuccess

    /** Opens Android's own "Uninstall LOYXKY?" dialog. Works only after removeHardening(release = true). */
    fun requestUninstall(a: Activity): Boolean = runCatching {
        a.startActivity(Intent(Intent.ACTION_DELETE, Uri.parse("package:${a.packageName}")))
    }.isSuccess

    @SuppressLint("BatteryLife")
    fun requestBatteryExemption(a: Activity) {
        runCatching {
            a.startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${a.packageName}")))
        }
    }

    fun openExactAlarmSettings(a: Activity) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            runCatching { a.startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${a.packageName}"))) }
        }
    }

    fun openDndAccessSettings(a: Activity) {
        runCatching { a.startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)) }
    }
}
