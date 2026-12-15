package app.loyxky.rental

/**
 * Pure rental state machine. Mirrors web/src/lib/engine.ts so the Android app and
 * Browser Unit Mode behave identically.
 *
 * Anti-clock-tampering (#2): remaining time is anchored to SystemClock.elapsedRealtime()
 * (monotonic, unaffected by changing the date/time). The wall clock is only used to
 * account for time while the phone was powered off, and a clock set BACKWARDS can
 * never add time (negative gaps are clamped to 0).
 */
data class RentalState(
    val status: String = AVAILABLE,
    val remainingMsAtAnchor: Long = 0L,
    val anchorElapsed: Long = 0L,
    val anchorWall: Long = 0L,
    val anchorBoot: Int = -1,
    val sessionId: String? = null,
    val renterId: String? = null,
    val renterName: String? = null,
    val isTest: Boolean = false,
    val alarmActive: Boolean = false,
    val lockReason: String? = null,
    val remind10Fired: Boolean = true,
    val remind5Fired: Boolean = true,
    val utang: Double = 0.0,
) {
    val isLockedLike get() = status == LOCKED || status == PAUSED

    fun remainingMs(nowElapsed: Long): Long =
        if (status == ACTIVE) (remainingMsAtAnchor - (nowElapsed - anchorElapsed)).coerceAtLeast(0L)
        else remainingMsAtAnchor.coerceAtLeast(0L)

    fun toMap(nowElapsed: Long): Map<String, Any?> = mapOf(
        "status" to status,
        "remainingMs" to remainingMs(nowElapsed),
        "sessionId" to sessionId,
        "renterId" to renterId,
        "renterName" to renterName,
        "isTestSession" to isTest,
        "alarmActive" to alarmActive,
        "lockReason" to lockReason,
        "utang" to utang,
    )

    companion object {
        const val AVAILABLE = "AVAILABLE"
        const val ACTIVE = "ACTIVE"
        const val PAUSED = "PAUSED"
        const val LOCKED = "LOCKED"
    }
}

enum class Effect { REMIND_10, REMIND_5, EXPIRED, TEST_ALARM }

data class Clock(val elapsed: Long, val wall: Long, val boot: Int)

object RentalEngine {
    /** 10m / 5m reminders; a 1-minute test session compresses them to 30 s / 15 s. */
    fun thresholds(isTest: Boolean): Pair<Long, Long> =
        if (isTest) 30_000L to 15_000L else 600_000L to 300_000L

    /** Freeze the current remaining time into a fresh monotonic anchor. */
    fun reanchor(s: RentalState, c: Clock, remaining: Long = s.remainingMs(c.elapsed)): RentalState =
        s.copy(remainingMsAtAnchor = remaining, anchorElapsed = c.elapsed, anchorWall = c.wall, anchorBoot = c.boot)

    fun apply(s0: RentalState, cmd: Map<String, Any?>, c: Clock): Pair<RentalState, List<Effect>> {
        val s = reanchor(s0, c)
        return when (cmd["type"] as? String) {
            "START" -> {
                val isTest = cmd["isTestSession"] as? Boolean ?: false
                val rem = ((cmd["seconds"] as? Number)?.toLong() ?: 0L).coerceAtLeast(0L) * 1000L
                val (r10, r5) = thresholds(isTest)
                RentalState(
                    status = RentalState.ACTIVE,
                    remainingMsAtAnchor = rem,
                    anchorElapsed = c.elapsed,
                    anchorWall = c.wall,
                    anchorBoot = c.boot,
                    sessionId = cmd["sessionId"] as? String,
                    renterId = cmd["renterId"] as? String,
                    renterName = cmd["renterName"] as? String,
                    isTest = isTest,
                    alarmActive = false,
                    lockReason = null,
                    remind10Fired = rem <= r10,
                    remind5Fired = rem <= r5,
                    utang = s.utang.takeIf { s.renterId == cmd["renterId"] } ?: 0.0,
                ) to emptyList()
            }
            "EXTEND" -> {
                if (s.status == RentalState.AVAILABLE) return s to emptyList()
                val add = ((cmd["addSeconds"] as? Number)?.toLong() ?: 0L).coerceAtLeast(0L) * 1000L
                val rem = s.remainingMsAtAnchor.coerceAtLeast(0L) + add
                val (r10, r5) = thresholds(s.isTest)
                s.copy(
                    // LOCKED -> ACTIVE is "Extend & Continue"; PAUSED stays paused.
                    status = if (s.status == RentalState.PAUSED) RentalState.PAUSED else RentalState.ACTIVE,
                    remainingMsAtAnchor = rem,
                    alarmActive = false,
                    lockReason = null,
                    remind10Fired = if (rem <= r10) s.remind10Fired else false,
                    remind5Fired = if (rem <= r5) s.remind5Fired else false,
                ) to emptyList()
            }
            "PAUSE" -> (if (s.status == RentalState.ACTIVE) s.copy(status = RentalState.PAUSED) else s) to emptyList()
            "RESUME" -> (if (s.status == RentalState.PAUSED) s.copy(status = RentalState.ACTIVE) else s) to emptyList()
            "LOCK" -> s.copy(status = RentalState.LOCKED, lockReason = "REMOTE", alarmActive = true) to emptyList()
            "UNLOCK_END" -> RentalState(anchorElapsed = c.elapsed, anchorWall = c.wall, anchorBoot = c.boot) to emptyList()
            "SILENCE" -> s.copy(alarmActive = false) to emptyList()
            "TEST_ALARM" -> s to listOf(Effect.TEST_ALARM)
            else -> s to emptyList()
        }
    }

    fun tick(s: RentalState, c: Clock): Pair<RentalState, List<Effect>> {
        if (s.status != RentalState.ACTIVE) return s to emptyList()
        val rem = s.remainingMs(c.elapsed)
        val (r10, r5) = thresholds(s.isTest)
        return when {
            rem <= 0L -> reanchor(s, c, 0L).copy(
                status = RentalState.LOCKED,
                lockReason = "EXPIRED",
                alarmActive = true,
                remind10Fired = true,
                remind5Fired = true,
            ) to listOf(Effect.EXPIRED)
            !s.remind5Fired && rem <= r5 -> s.copy(remind5Fired = true, remind10Fired = true) to listOf(Effect.REMIND_5)
            !s.remind10Fired && rem <= r10 -> s.copy(remind10Fired = true) to listOf(Effect.REMIND_10)
            else -> s to emptyList()
        }
    }

    /**
     * After a reboot elapsedRealtime() restarts from 0, so re-base on the wall clock.
     * Time while powered off still counts (the renter had the phone), but a clock moved
     * backwards is clamped so it can never ADD time. The anchor is checkpointed every
     * 15 s while ACTIVE, so a clock change before a reboot gains at most 15 s.
     */
    fun reconcileBoot(s: RentalState, c: Clock): RentalState {
        val rebooted = s.anchorBoot != c.boot || c.elapsed < s.anchorElapsed
        if (!rebooted) return s
        if (s.status != RentalState.ACTIVE) return s.copy(anchorElapsed = c.elapsed, anchorWall = c.wall, anchorBoot = c.boot)
        val offMs = (c.wall - s.anchorWall).coerceAtLeast(0L)
        val rem = (s.remainingMsAtAnchor - offMs).coerceAtLeast(0L)
        return s.copy(remainingMsAtAnchor = rem, anchorElapsed = c.elapsed, anchorWall = c.wall, anchorBoot = c.boot)
    }
}
