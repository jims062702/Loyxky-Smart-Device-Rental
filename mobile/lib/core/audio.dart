import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'native.dart';

/// Dart-layer audio (audioplayers + flutter_tts).
///  * On a RENTAL phone the enforcement alarm is played natively (AlarmController.kt)
///    so it survives the UI being closed; "Test Alarm" goes through that real path.
///  * On the OWNER's phone (admin mode) this class previews the same bundled
///    bayad-bisaya.mp3, with flutter_tts as fallback if the file cannot play.
class LoyxkyAudio {
  static const alarmText = 'Bayad, bayad, bayad, bayad!';
  static final AudioPlayer _player = AudioPlayer(playerId: 'loyxky-alarm');
  static final FlutterTts _tts = FlutterTts();
  static Timer? _stopTimer;
  static bool _ttsLoop = false;

  /// Plays the alarm for [duration] (5 s), then it ALWAYS stops by itself.
  /// On a rental phone uses the native max-volume path.
  static Future<void> testAlarm({Duration duration = const Duration(seconds: 5), bool preferNative = true}) async {
    if (preferNative && NativeRental.supported) {
      try {
        await NativeRental.testAlarm(ms: duration.inMilliseconds);
        return;
      } catch (_) {
        // fall through to Dart playback
      }
    }
    await stop();
    // Arm the stop timer FIRST, so a slow or failing play() can never leave it looping.
    _stopTimer = Timer(duration, stop);
    try {
      await _player.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          usageType: AndroidUsageType.alarm,
          contentType: AndroidContentType.sonification,
          audioFocus: AndroidAudioFocus.gainTransientExclusive,
        ),
      ));
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(1);
      await _player.play(AssetSource('sounds/bayad-bisaya.mp3'));
    } catch (_) {
      if (_stopTimer?.isActive ?? false) await _speakLoop();
    }
  }

  /// Ends a test early (never the real time-up alarm on a rental phone).
  static Future<void> stopTest() async {
    await stop();
    if (NativeRental.supported) {
      try {
        await NativeRental.stopTestAlarm();
      } catch (_) {}
    }
  }

  static Future<void> _speakLoop() async {
    _ttsLoop = true;
    await _tts.setLanguage('fil-PH').catchError((_) => _tts.setLanguage('en-US'));
    await _tts.setVolume(1);
    _tts.setCompletionHandler(() {
      if (_ttsLoop) _tts.speak(alarmText);
    });
    await _tts.speak(alarmText);
  }

  /// One-off spoken line (used for the in-app 10m / 5m reminder).
  static Future<void> say(String text) async {
    try {
      await _tts.setLanguage('fil-PH');
    } catch (_) {}
    await _tts.speak(text);
  }

  static Future<void> stop() async {
    _stopTimer?.cancel();
    _stopTimer = null;
    _ttsLoop = false;
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
