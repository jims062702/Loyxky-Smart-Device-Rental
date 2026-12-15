package app.loyxky.rental

import android.app.Application
import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * Starts the enforcement layer and ONE long-lived Flutter engine at process start
 * (app open, boot, exact-alarm wake). The engine is cached and never destroyed with
 * the activity, so the Dart Firestore listener keeps receiving admin commands while
 * the renter is using other apps (the foreground service keeps the process alive).
 */
class LoyxkyApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        EngineHolder.ensure(this)
        RentalController.init(this)
        // Rental phones only. The owner's phone (admin) gets no service and no permanent notification.
        if (RentalController.isRentalUnit) {
            KioskManager.applyHardening(this)
            RentalService.start(this)
        }
    }
}

object EngineHolder {
    const val ENGINE_ID = "loyxky_main_engine"

    @Synchronized
    fun ensure(ctx: Context): FlutterEngine {
        FlutterEngineCache.getInstance().get(ENGINE_ID)?.let { return it }
        val engine = FlutterEngine(ctx.applicationContext) // plugins auto-registered
        NativeBridge.attach(ctx.applicationContext, engine)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
        return engine
    }
}
