import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/local_notifs.dart';
import 'firebase_options.dart';

/// Runs at PROCESS start (app open, BOOT_COMPLETED, exact-alarm wake) inside the
/// cached Flutter engine created by LoyxkyApplication.kt, even before a screen exists.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (DefaultFirebaseOptions.isConfigured) {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } on FirebaseException catch (e) {
      if (e.code != 'duplicate-app') rethrow;
    }
    // Offline persistence: reads served from cache, writes queued and synced later.
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  }
  await LocalNotifs.init();
  runApp(const LoyxkyApp());
}
