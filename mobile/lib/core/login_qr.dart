import 'dart:convert';

/// The sign-in QR an admin shows (web or app) after creating a rental phone's account.
/// Same format everywhere: {"app":"loyxky","v":1,"email":"…","password":"…"}.
class LoginQr {
  const LoginQr(this.email, this.password);

  final String email;
  final String password;

  String encode() => jsonEncode({'app': 'loyxky', 'v': 1, 'email': email, 'password': password});

  /// Returns null for anything that isn't a LOYXKY sign-in QR.
  static LoginQr? parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw);
      if (m is! Map || m['app'] != 'loyxky') return null;
      final email = m['email'];
      final password = m['password'];
      if (email is! String || password is! String || email.trim().isEmpty || password.isEmpty) return null;
      return LoginQr(email.trim(), password);
    } catch (_) {
      return null;
    }
  }
}
