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
 *  - Loops the bundled assets/sounds/bayad-bisaya.mp3; falls back to Android TTS
 *    ("Bayad, bayad, bayad, bayad!") if the file is missing or cannot play.
 * Runs natively so it keeps sounding even if the Flutter UI is not on screen.
 */
object AlarmController {
    private const val TAG = "LoyxkyAlarm"
    const val TEXT = "Bayad, bayad, bayad, bayad!"
    private const val FLUTTER_ASSET = "assets/sounds/bayad-bisaya.mp3"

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
        testStop?.let { main.removeCallbacks(it) }
        testStop = null
        if (isActive) {
            enforce(app)
            return
        }
        isActive = true
        val am = app.getSystemService(AudioManager::class.java)
        if (savedVolume < 0) savedVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
        letThroughDnd(app)
        enforce(app)
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
            .setAudioAttributes(attrs)
            .build()
            .also { am.requestAudioFocus(it) }
        observeVolume(app)
        useTts = !startPlayer(app)
        if (useTts) startTts(app)
    }

    fun stop(ctx: Context) {
        val app = ctx.applicationContext
        if (!isActive) return
        isActive = false
        testStop?.let { main.removeCallbacks(it) }
        testStop = null
        try {
            player?.stop()
        } catch (_: Exception) {
        }
        player?.release()
        player = null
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

    /** "Test Alarm": the real path (max volume + voice) for a few seconds. */
    fun test(ctx: Context, ms: Long) {
        if (isActive) return
        start(ctx)
        val app = ctx.applicationContext
        testStop = Runnable { if (!RentalController.state.alarmActive) stop(app) }.also { main.postDelayed(it, ms) }
    }

    /** Keeps STREAM_ALARM at 100% and the sound playing. */
    fun enforce(ctx: Context) {
        if (!isActive) return
        val am = ctx.getSystemService(AudioManager::class.java)
        val max = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
        if (am.getStreamVolume(AudioManager.STREAM_ALARM) < max) {
            try {
                am.setStreamVolume(AudioManager.STREAM_ALARM, max, 0)
            } catch (e: SecurityException) {
                Log.w(TAG, "Volume blocked by Do Not Disturb: ${e.message}")
            }
        }
        if (!useTts && player?.isPlaying != true) {
            player?.release()
            player = null
            useTts = !startPlayer(ctx.applicationContext)
            if (useTts) startTts(ctx.applicationContext)
        }
    }

    private fun startPlayer(ctx: Context): Boolean = try {
        val mp = MediaPlayer()
        mp.setAudioAttributes(attrs)
        val key = runCatching { FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(FLUTTER_ASSET) }
            .getOrDefault("flutter_assets/$FLUTTER_ASSET")
        try {
            ctx.assets.openFd(key).use { afd -> mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length) }
        } catch (e: Exception) {
            // Asset stored compressed: copy it out once and play from a file.
            val f = File(ctx.cacheDir, "bayad-bisaya.mp3")
            if (!f.exists()) ctx.assets.open(key).use { input -> f.outputStream().use { input.copyTo(it) } }
            mp.setDataSource(f.absolutePath)
        }
        mp.isLooping = true
        mp.setVolume(1f, 1f)
        mp.setOnErrorListener { _, what, extra ->
            Log.w(TAG, "MediaPlayer error $what/$extra, switching to TTS")
            useTts = true
            startTts(ctx)
            true
        }
        mp.prepare()
        mp.start()
        player = mp
        true
    } catch (e: Exception) {
        Log.w(TAG, "Bundled alarm unavailable (${e.message}), using TTS fallback")
        false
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
