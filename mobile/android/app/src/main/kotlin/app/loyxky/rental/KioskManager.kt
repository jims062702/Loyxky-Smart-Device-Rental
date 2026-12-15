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
 *  #5 DISALLOW_SAFE_BOOT                          → no safe mode
 *  #6 DISALLOW_FACTORY_RESET                      → no factory reset
 *  #7 setLockTaskPackages + startLockTask         → kiosk pinning while LOCKED / PAUSED
 */
object KioskManager {
    private const val TAG = "LoyxkyKiosk"

    fun admin(ctx: Context) = ComponentName(ctx, LoyxkyDeviceAdminReceiver::class.java)
    private fun dpm(ctx: Context) = ctx.getSystemService(DevicePolicyManager::class.java)

    fun isDeviceOwner(ctx: Context): Boolean = dpm(ctx).isDeviceOwnerApp(ctx.packageName)

    fun isLockTaskPermitted(ctx: Context): Boolean = dpm(ctx).isLockTaskPermitted(ctx.packageName)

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
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            attempt("userControl") { dpm.setUserControlDisabledPackages(admin, listOf(pkg)) }
        } else {
            attempt("appsControl") { dpm.addUserRestriction(admin, UserManager.DISALLOW_APPS_CONTROL) }
        }
        if (blockUsbDebugging) attempt("debugging") { dpm.addUserRestriction(admin, UserManager.DISALLOW_DEBUGGING_FEATURES) }
        // Runtime permissions granted silently (no renter-facing prompts).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            attempt("postNotifications") {
                dpm.setPermissionGrantState(admin, pkg, Manifest.permission.POST_NOTIFICATIONS, DevicePolicyManager.PERMISSION_GRANT_STATE_GRANTED)
            }
        }
        return protections(ctx)
    }

    /** Owner-only (PIN) decommission: lifts every policy and releases Device Owner. */
    @SuppressLint("NewApi")
    fun removeHardening(ctx: Context, releaseDeviceOwner: Boolean): Map<String, Boolean> {
        if (!isDeviceOwner(ctx)) return protections(ctx)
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
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) runCatching { dpm.setUserControlDisabledPackages(admin, emptyList()) }
        runCatching { dpm.setLockTaskPackages(admin, emptyArray()) }
        if (releaseDeviceOwner) runCatching { @Suppress("DEPRECATION") dpm.clearDeviceOwnerApp(pkg) }
        return protections(ctx)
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
            "userControlDisabled" to (userControl || r(UserManager.DISALLOW_APPS_CONTROL)),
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
