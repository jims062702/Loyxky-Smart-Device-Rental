package app.loyxky.rental

import android.app.NotificationManager
import android.content.Context
import android.database.ContentObserver
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import io.flutter.FlutterInjector
import java.io.File
import java.util.Locale

/**
 * #8 100% max alarm volume override.
 *  - Forces STREAM_ALARM to its maximum and re-asserts it on every tick and on every
 *    volume change (ContentObserver), so pressing volume-down does nothing.
 *  - MainActivity additionally swallows VOLUME_DOWN / MUTE while the alarm is active.
 *  - Loops the bundled assets/sounds/rentsound.mp3; falls back to Android TTS
 *    ("Bayad, bayad, bayad, bayad!") if the file is missing or cannot play.
 * Runs natively so it keeps sounding even if the Flutter UI is not on screen.
 */
object AlarmController {
    private const val TAG = "LoyxkyAlarm"
    const val TEXT = "Bayad, bayad, bayad, bayad!"
    private const val SOUND_FILE = "rentsound.mp3"
    private const val FLUTTER_ASSET = "assets/sounds/$SOUND_FILE"

    private val main = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var useTts = false
    private var savedVolume = -1
    private var savedFilter = -1
    private var focus: AudioFocusRequest? = null
    private var observer: ContentObserver? = null
    private var testStop: Runnable? = null

    @Volatile
    var isActive = false
        private set

    private val attrs: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    fun start(ctx: Context) {
        val app = ctx.applicationContext
        cancelTestStop()
        if (isActive) {
            enforce(app)
            return
        }
        isActive = true
        val am = app.getSystemService(AudioManager::class.java)
        if (savedVolume < 0) savedVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
        letThroughDnd(app)
        enforceVolume(app)
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
            .setAudioAttributes(attrs)
            .build()
            .also { am.requestAudioFocus(it) }
        observeVolume(app)
        ensurePlaying(app)
    }

    fun stop(ctx: Context) {
        val app = ctx.applicationContext
        cancelTestStop()
        if (!isActive) return
        isActive = false
        releasePlayer()
        tts?.stop()
        useTts = false
        observer?.let { app.contentResolver.unregisterContentObserver(it) }
        observer = null
        val am = app.getSystemService(AudioManager::class.java)
        focus?.let { am.abandonAudioFocusRequest(it) }
        focus = null
        if (savedVolume >= 0) {
            try {
                am.setStreamVolume(AudioManager.STREAM_ALARM, savedVolume, 0)
            } catch (_: SecurityException) {
            }
        }
        savedVolume = -1
        restoreDnd(app)
    }

    /** True while a "Test alarm" (not the real time-up alarm) is sounding. */
    val isTesting get() = testStop != null

    /**
     * "Test alarm": the real path (max volume + voice) for [ms], then it ALWAYS stops by itself.
     * If the real alarm is already sounding (unit locked), the test does nothing.
     */
    fun test(ctx: Context, ms: Long) {
        val app = ctx.applicationContext
        if (RentalController.state.alarmActive) return
        if (isActive && testStop == null) return // the real alarm owns the speaker
        if (!isActive) start(app)
        cancelTestStop()
        val r = Runnable {
            testStop = null
            if (!RentalController.state.alarmActive) stop(app)
        }
        testStop = r
        main.postDelayed(r, ms.coerceIn(1_000L, 15_000L))
    }

    /** Stops a running test early. Never silences the real alarm. */
    fun stopTest(ctx: Context) {
        if (testStop == null || RentalController.state.alarmActive) return
        stop(ctx)
    }

    private fun cancelTestStop() {
        testStop?.let { main.removeCallbacks(it) }
        testStop = null
    }

    /** Keeps STREAM_ALARM at 100% and the sound playing. */
    fun enforce(ctx: Context) {
        if (!isActive) return
        enforceVolume(ctx)
        ensurePlaying(ctx.applicationContext)
    }

    private fun enforceVolume(ctx: Context) {
        val am = ctx.getSystemService(AudioManager::class.java)
        val max = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
        if (am.getStreamVolume(AudioManager.STREAM_ALARM) < max) {
            try {
                am.setStreamVolume(AudioManager.STREAM_ALARM, max, 0)
            } catch (e: SecurityException) {
                Log.w(TAG, "Volume blocked by Do Not Disturb: ${e.message}")
            }
        }
    }

    /**
     * Exactly ONE player at a time. (Before, start() and enforce() could each create a looping
     * MediaPlayer; the first one was orphaned and kept saying "bayad" after stop().)
     */
    private fun ensurePlaying(app: Context) {
        if (!isActive || useTts) return
        if (player?.isPlaying == true) return
        releasePlayer()
        if (!startPlayer(app)) {
            useTts = true
            startTts(app)
        }
    }

    private fun releasePlayer() {
        val p = player ?: return
        player = null
        try {
            p.setOnErrorListener(null)
            p.stop()
        } catch (_: Exception) {
        }
        runCatching { p.release() }
    }

    private fun startPlayer(ctx: Context): Boolean {
        val mp = MediaPlayer()
        return try {
            mp.setAudioAttributes(attrs)
            val key = runCatching { FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(FLUTTER_ASSET) }
                .getOrDefault("flutter_assets/$FLUTTER_ASSET")
            try {
                ctx.assets.openFd(key).use { afd -> mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length) }
            } catch (e: Exception) {
                // Asset stored compressed: copy it out once and play from a file. Kept in app storage, not the
                // cache, which Android may empty at any time (re-copied here if it is ever missing).
                // The file name follows the asset, so a phone upgraded from the old sound never replays it.
                val f = File(ctx.noBackupFilesDir, SOUND_FILE)
                if (!f.exists()) ctx.assets.open(key).use { input -> f.outputStream().use { input.copyTo(it) } }
                mp.setDataSource(f.absolutePath)
            }
            mp.isLooping = true
            mp.setVolume(1f, 1f)
            mp.setOnErrorListener { bad, what, extra ->
                Log.w(TAG, "MediaPlayer error $what/$extra, switching to TTS")
                if (player === bad) {
                    releasePlayer()
                    useTts = true
                    startTts(ctx)
                }
                true
            }
            mp.prepare()
            mp.start()
            player = mp
            true
        } catch (e: Exception) {
            Log.w(TAG, "Bundled alarm unavailable (${e.message}), using TTS fallback")
            runCatching { mp.release() }
            false
        }
    }

    private fun startTts(ctx: Context) {
        if (!isActive) return
        val existing = tts
        if (existing != null) {
            if (ttsReady) speak()
            return
        }
        tts = TextToSpeech(ctx.applicationContext) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            val t = tts ?: return@TextToSpeech
            if (!ttsReady) return@TextToSpeech
            t.setAudioAttributes(attrs)
            val fil = Locale("fil", "PH")
            if (t.isLanguageAvailable(fil) >= TextToSpeech.LANG_AVAILABLE) t.language = fil
            t.setSpeechRate(1.0f)
            t.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {}
                override fun onDone(utteranceId: String?) {
                    main.postDelayed({ speak() }, 250L)
                }

                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    main.postDelayed({ speak() }, 1_000L)
                }
            })
            speak()
        }
    }

    private fun speak() {
        if (!isActive || !useTts) return
        val params = Bundle().apply { putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1f) }
        tts?.speak(TEXT, TextToSpeech.QUEUE_FLUSH, params, "bayad")
    }

    private fun observeVolume(ctx: Context) {
        if (observer != null) return
        observer = object : ContentObserver(main) {
            override fun onChange(selfChange: Boolean) = enforce(ctx)
        }.also { ctx.contentResolver.registerContentObserver(Settings.System.CONTENT_URI, true, it) }
    }

    /** If the owner granted DND access, make sure "Total silence" cannot mute the alarm. */
    private fun letThroughDnd(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (!nm.isNotificationPolicyAccessGranted) return
        savedFilter = nm.currentInterruptionFilter
        if (savedFilter != NotificationManager.INTERRUPTION_FILTER_ALL) {
            nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALARMS)
        }
    }

    private fun restoreDnd(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (savedFilter > 0 && nm.isNotificationPolicyAccessGranted) nm.setInterruptionFilter(savedFilter)
        savedFilter = -1
    }
}
