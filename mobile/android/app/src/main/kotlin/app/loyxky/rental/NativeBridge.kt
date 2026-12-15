package app.loyxky.rental

import android.content.Context
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform channels between Dart and the native enforcement layer.
 *   MethodChannel "loyxky/native" : commands + Device Owner helpers
 *   EventChannel  "loyxky/events" : 1 Hz ticks (in-process only), reminders, expiry
 */
object NativeBridge {
    const val METHODS = "loyxky/native"
    const val EVENTS = "loyxky/events"

    fun attach(ctx: Context, engine: FlutterEngine) {
        val app = ctx.applicationContext
        val messenger = engine.dartExecutor.binaryMessenger
        MethodChannel(messenger, METHODS).setMethodCallHandler { call, result ->
            try {
                result.success(handle(app, call))
            } catch (e: Exception) {
                result.error("LOYXKY_NATIVE", e.message, null)
            }
        }
        EventChannel(messenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                RentalController.sink = events
                events.success(RentalController.snapshot() + ("type" to "state"))
            }

            override fun onCancel(arguments: Any?) {
                RentalController.sink = null
            }
        })
    }

    @Suppress("UNCHECKED_CAST")
    private fun handle(app: Context, call: MethodCall): Any? {
        RentalController.init(app)
        return when (call.method) {
            "getState" -> RentalController.snapshot()
            "applyCommand" -> RentalController.applyCommand(call.arguments as Map<String, Any?>)
            "setUtang" -> {
                RentalController.setUtang(call.argument<Number>("utang")?.toDouble() ?: 0.0)
                null
            }
            "drainPendingEvents" -> RentalController.drainPendingEvents()
            "ensureService" -> {
                RentalService.start(app)
                null
            }
            "isDeviceOwner" -> KioskManager.isDeviceOwner(app)
            "applyHardening" -> KioskManager.applyHardening(app, call.argument<Boolean>("blockUsbDebugging") ?: false)
            "removeHardening" -> KioskManager.removeHardening(app, call.argument<Boolean>("releaseDeviceOwner") ?: false)
            "protections" -> KioskManager.protections(app)
            "testAlarm" -> {
                AlarmController.test(app, (call.argument<Number>("ms")?.toLong()) ?: 5_000L)
                null
            }
            "stopTestAlarm" -> {
                if (!RentalController.state.alarmActive) AlarmController.stop(app)
                null
            }
            "showLockScreen" -> {
                RentalController.launchLockScreen()
                null
            }
            "bringToFront" -> {
                RentalController.bringToFront()
                null
            }
            "requestBatteryExemption" -> RentalController.activity?.let { KioskManager.requestBatteryExemption(it); true } ?: false
            "openExactAlarmSettings" -> RentalController.activity?.let { KioskManager.openExactAlarmSettings(it); true } ?: false
            "openDndAccessSettings" -> RentalController.activity?.let { KioskManager.openDndAccessSettings(it); true } ?: false
            "appInfo" -> {
                val pi = app.packageManager.getPackageInfo(app.packageName, 0)
                mapOf(
                    "versionName" to (pi.versionName ?: "1.0.0"),
                    "sdkInt" to Build.VERSION.SDK_INT,
                    "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
                )
            }
            else -> throw IllegalArgumentException("Unknown method ${call.method}")
        }
    }
}
