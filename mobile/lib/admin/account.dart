import 'package:firebase_auth/firebase_auth.dart';

/// The signed-in admin's own login (Firebase Auth). Same steps as web/src/lib/account.ts.
/// Admin rights follow the account's uid (admins/{uid}), so a new email or password never loses them.
class Account {
  static User get _user {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.email == null) throw StateError('Not signed in');
    return u;
  }

  static String get email => FirebaseAuth.instance.currentUser?.email ?? '';

  /// Firebase asks for the current password again before a password or email change.
  static Future<User> _confirm(String currentPassword) async {
    final u = _user;
    await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: currentPassword));
    return u;
  }

  /// Takes effect at once. Other devices on this account must sign in again with the new password.
  static Future<void> changePassword(String currentPassword, String newPassword) async {
    final u = await _confirm(currentPassword);
    await u.updatePassword(newPassword);
  }

  /// Sends a confirmation link to [newEmail]. The email changes only when that link is opened;
  /// until then the current email keeps working.
  static Future<void> changeEmail(String currentPassword, String newEmail) async {
    final u = await _confirm(currentPassword);
    await u.verifyBeforeUpdateEmail(newEmail.trim());
  }

  static bool isValidEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());

  /// A plain-language reason for a failed change.
  static String errorText(Object e) {
    if (e is FirebaseAuthException) {
      return switch (e.code) {
        'wrong-password' || 'invalid-credential' || 'invalid-login-credentials' || 'user-mismatch' =>
          'Your current password is wrong.',
        'weak-password' || 'password-does-not-meet-requirements' =>
          e.message?.isNotEmpty == true && e.code != 'weak-password' ? e.message! : 'Use at least 6 characters.',
        'email-already-in-use' => 'Another account already uses that email.',
        'invalid-email' || 'invalid-new-email' => 'That email address is not valid.',
        'too-many-requests' => 'Too many tries. Wait a few minutes, then try again.',
        'network-request-failed' => 'No internet connection. Connect, then try again.',
        'requires-recent-login' => 'Sign out and sign in again, then retry.',
        'operation-not-allowed' => 'Email changes are turned off for this Firebase project.',
        _ => e.message ?? e.code,
      };
    }
    return '$e';
  }
}
