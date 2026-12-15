// Firebase options injected at BUILD time — nothing secret is committed to git.
//
//   flutter run         --dart-define-from-file=env/firebase.json
//   flutter build apk   --release --dart-define-from-file=env/firebase.json
//
// env/firebase.json is git-ignored; copy env/firebase.example.json and fill it in
// (values from Firebase console → Project settings → Your apps → Android app).
// See docs/FIREBASE_SETUP.md.
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');

  static bool get isConfigured => _apiKey.isNotEmpty && _appId.isNotEmpty && _projectId.isNotEmpty;

  static FirebaseOptions get currentPlatform => const FirebaseOptions(
        apiKey: _apiKey,
        appId: _appId,
        messagingSenderId: _senderId,
        projectId: _projectId,
        storageBucket: _bucket == '' ? null : _bucket,
      );
}
