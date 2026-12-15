import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// hex(sha256("$salt:$pin")): identical to web/src/lib/pin.ts.
String hashPin(String pin, String salt) => sha256.convert(utf8.encode('$salt:$pin')).toString();

String randomSalt([int bytes = 16]) {
  final r = Random.secure();
  return List.generate(bytes, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

bool isValidPin(String pin) => RegExp(r'^\d{4,8}$').hasMatch(pin);

/// The rental phone keeps only the salted hash of the master PIN (from
/// settings/devicePin) so the owner can unlock it with NO internet.
class PinCache {
  static const _key = 'loyxky.devicePin';

  static Future<void> save(String salt, String hash) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode({'salt': salt, 'hash': hash}));
  }

  static Future<bool> has() async => (await SharedPreferences.getInstance()).containsKey(_key);

  static Future<bool> verify(String pin) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return false;
    final m = jsonDecode(raw) as Map<String, dynamic>;
    return hashPin(pin, m['salt'] as String) == m['hash'];
  }
}

/// This phone's own owner PINs (one or more, added on the phone when the admin
/// taps "Add PIN"). Only salted hashes are cached, for offline unlock.
class UnitPinCache {
  static const _key = 'loyxky.unitPins';

  static Future<List<Map<String, dynamic>>> _read() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  /// Replaces the cache with [pins] (salt/hash pairs). Empty list clears it.
  static Future<void> replace(List<({String salt, String hash})> pins) async {
    final p = await SharedPreferences.getInstance();
    if (pins.isEmpty) {
      await p.remove(_key);
    } else {
      await p.setString(_key, jsonEncode([for (final x in pins) {'salt': x.salt, 'hash': x.hash}]));
    }
  }

  static Future<void> add(String salt, String hash) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([...await _read(), {'salt': salt, 'hash': hash}]));
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);

  static Future<bool> has() async => (await _read()).isNotEmpty;

  static Future<bool> verify(String pin) async {
    for (final m in await _read()) {
      if (m['salt'] is String && hashPin(pin, m['salt'] as String) == m['hash']) return true;
    }
    return false;
  }
}

/// Unlock / sign-out check on a rental phone: ANY of this unit's owner PINs,
/// or the master PIN as the owner's backup. Works offline (cached hashes).
Future<bool> verifyOwnerPin(String pin) async => await UnitPinCache.verify(pin) || await PinCache.verify(pin);

Future<bool> hasAnyOwnerPin() async => await UnitPinCache.has() || await PinCache.has();

/// The protection password (settings/protection): the owner's key for removing LOYXKY's
/// anti-uninstall / anti-factory-reset protection. Separate from the owner PINs, so staff
/// who can unlock rentals still cannot remove the app. Only a salted hash is cached here.
class ProtectionCache {
  static const _key = 'loyxky.protection';

  static Future<void> save(String salt, String hash) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode({'salt': salt, 'hash': hash}));
  }

  static Future<bool> has() async => (await SharedPreferences.getInstance()).containsKey(_key);

  static Future<bool> verify(String password) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return false;
    final m = jsonDecode(raw) as Map<String, dynamic>;
    return hashPin(password, m['salt'] as String) == m['hash'];
  }
}

bool isValidProtectionPassword(String p) => p.length >= 6 && p.length <= 64;

/// Until the admin sets a protection password, the master PIN removes protection.
Future<bool> verifyProtectionPassword(String password) async =>
    await ProtectionCache.has() ? ProtectionCache.verify(password) : PinCache.verify(password);
