import 'package:local_auth/local_auth.dart';

/// Gate for revealing PINs on the OWNER'S own phone (admin mode): fingerprint,
/// face or that phone's passcode. Not used on rental phones (they have no
/// screen lock, so Android cannot enroll a fingerprint there).
/// Returns true when the owner passed, or when this phone has no lock at all.
Future<bool> ownerConfirm(String reason) async {
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) return true;
    return await auth.authenticate(localizedReason: reason, biometricOnly: false, persistAcrossBackgrounding: true);
  } catch (_) {
    return true;
  }
}
