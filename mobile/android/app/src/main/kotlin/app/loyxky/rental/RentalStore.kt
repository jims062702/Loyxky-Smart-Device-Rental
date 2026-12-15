package app.loyxky.rental

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * #1 Offline immunity: the whole rental state lives on the phone (SharedPreferences),
 * so the countdown and lock keep working with Wi-Fi/mobile data OFF and across reboots.
 */
class RentalStore(context: Context) {
    private val prefs = context.getSharedPreferences("loyxky_native_state", Context.MODE_PRIVATE)

    fun load(): RentalState = RentalState(
        status = prefs.getString("status", RentalState.AVAILABLE) ?: RentalState.AVAILABLE,
        remainingMsAtAnchor = prefs.getLong("remainingMsAtAnchor", 0L),
        anchorElapsed = prefs.getLong("anchorElapsed", 0L),
        anchorWall = prefs.getLong("anchorWall", 0L),
        anchorBoot = prefs.getInt("anchorBoot", -1),
        sessionId = prefs.getString("sessionId", null),
        renterId = prefs.getString("renterId", null),
        renterName = prefs.getString("renterName", null),
        isTest = prefs.getBoolean("isTest", false),
        alarmActive = prefs.getBoolean("alarmActive", false),
        lockReason = prefs.getString("lockReason", null),
        remind10Fired = prefs.getBoolean("remind10Fired", true),
        remind5Fired = prefs.getBoolean("remind5Fired", true),
        utang = java.lang.Double.longBitsToDouble(prefs.getLong("utangBits", 0L)),
    )

    /** commit() (synchronous) so a crash or power loss right after a transition cannot lose it. */
    fun save(s: RentalState) {
        prefs.edit()
            .putString("status", s.status)
            .putLong("remainingMsAtAnchor", s.remainingMsAtAnchor)
            .putLong("anchorElapsed", s.anchorElapsed)
            .putLong("anchorWall", s.anchorWall)
            .putInt("anchorBoot", s.anchorBoot)
            .putString("sessionId", s.sessionId)
            .putString("renterId", s.renterId)
            .putString("renterName", s.renterName)
            .putBoolean("isTest", s.isTest)
            .putBoolean("alarmActive", s.alarmActive)
            .putString("lockReason", s.lockReason)
            .putBoolean("remind10Fired", s.remind10Fired)
            .putBoolean("remind5Fired", s.remind5Fired)
            .putLong("utangBits", java.lang.Double.doubleToRawLongBits(s.utang))
            .commit()
    }

    /** Device-side events (e.g. auto-lock at 00:00) waiting for Dart to sync to Firestore. */
    fun addPendingEvent(e: JSONObject) {
        val arr = JSONArray(prefs.getString("pendingEvents", "[]"))
        arr.put(e)
        prefs.edit().putString("pendingEvents", arr.toString()).commit()
    }

    fun drainPendingEvents(): List<Map<String, Any?>> {
        val arr = JSONArray(prefs.getString("pendingEvents", "[]"))
        prefs.edit().putString("pendingEvents", "[]").commit()
        return (0 until arr.length()).map { i ->
            val o = arr.getJSONObject(i)
            o.keys().asSequence().associateWith { k -> o.opt(k).takeUnless { it == JSONObject.NULL } }
        }
    }
}
