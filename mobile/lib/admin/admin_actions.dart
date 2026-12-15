import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/models.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import '../firebase_options.dart';

/// Admin Firestore actions. Mirrors web/src/lib/actions.ts exactly: every action is
/// ONE batch = command for one phone + lastCommand + ledger event + billing effects.
class AdminActions {
  static final _db = FirebaseFirestore.instance;
  static String get _uid => FirebaseAuth.instance.currentUser!.uid;

  /// 'synced' when the server acknowledged, 'queued' when offline (auto-sync later).
  static Future<String> _commit(WriteBatch b) async {
    final done = b.commit().then((_) => 'synced');
    return Future.any([done, Future.delayed(const Duration(seconds: 3), () => 'queued')]);
  }

  static String _command(WriteBatch b, DeviceDoc d, String type, [Map<String, dynamic> payload = const {}]) {
    final ref = _db.collection('devices').doc(d.id).collection('commands').doc();
    b.set(ref, {
      'id': ref.id,
      'type': type,
      ...payload,
      'issuedAt': FieldValue.serverTimestamp(),
      'issuedBy': _uid,
      'processed': false,
    });
    b.update(_db.collection('devices').doc(d.id), {
      'lastCommand': {'id': ref.id, 'type': type, 'issuedAt': FieldValue.serverTimestamp()},
    });
    return ref.id;
  }

  static void _event(
    WriteBatch b,
    String type, {
    DeviceDoc? d,
    String? renterId,
    String? renterName,
    String? sessionId,
    int seconds = 0,
    double amount = 0,
    bool paid = true,
    bool? isTest,
    String? note,
  }) {
    final ref = _db.collection('events').doc();
    b.set(ref, {
      'id': ref.id,
      'type': type,
      'at': FieldValue.serverTimestamp(),
      'dayKey': dayKey(),
      'actor': 'admin',
      'deviceId': d?.id ?? '',
      'deviceLabel': d?.label ?? '',
      'renterId': renterId ?? d?.renterId,
      'renterName': renterName ?? d?.renterName,
      'sessionId': sessionId ?? d?.sessionId,
      'seconds': seconds,
      'amount': amount,
      'paid': paid,
      'isTestSession': isTest ?? d?.isTestSession ?? false,
      'note': note,
    });
  }

  static Future<String> startSession(DeviceDoc d, Renter r, int seconds, bool paid) {
    final amount = priceFor(seconds);
    final b = _db.batch();
    final s = _db.collection('sessions').doc();
    b.set(s, {
      'id': s.id,
      'deviceId': d.id,
      'deviceLabel': d.label,
      'renterId': r.id,
      'renterName': r.name,
      'isTestSession': false,
      'status': 'ACTIVE',
      'startedAt': FieldValue.serverTimestamp(),
      'endedAt': null,
      'purchasedSeconds': seconds,
      'amountTotal': amount,
      'amountPaid': paid ? amount : 0,
      'amountUnpaid': paid ? 0 : amount,
      'createdBy': _uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _command(b, d, 'START', {
      'sessionId': s.id,
      'renterId': r.id,
      'renterName': r.name,
      'seconds': seconds,
      'isTestSession': false,
    });
    _event(b, 'SESSION_START',
        d: d, renterId: r.id, renterName: r.name, sessionId: s.id, seconds: seconds, amount: amount, paid: paid, isTest: false);
    if (!paid && amount > 0) {
      b.update(_db.collection('renters').doc(r.id), {
        'total_utang': FieldValue.increment(amount),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return _commit(b);
  }

  /// "Test Unit - 1 Min": ₱0.00, excluded from revenue / utang analytics.
  static Future<String> startTest(DeviceDoc d) {
    final b = _db.batch();
    final s = _db.collection('sessions').doc();
    b.set(s, {
      'id': s.id,
      'deviceId': d.id,
      'deviceLabel': d.label,
      'renterId': null,
      'renterName': 'Owner Test',
      'isTestSession': true,
      'status': 'ACTIVE',
      'startedAt': FieldValue.serverTimestamp(),
      'endedAt': null,
      'purchasedSeconds': testSessionSeconds,
      'amountTotal': 0,
      'amountPaid': 0,
      'amountUnpaid': 0,
      'createdBy': _uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _command(b, d, 'START', {
      'sessionId': s.id,
      'renterId': null,
      'renterName': 'Owner Test',
      'seconds': testSessionSeconds,
      'isTestSession': true,
    });
    _event(b, 'TEST_MODE_RUN',
        d: d, renterName: 'Owner Test', sessionId: s.id, seconds: testSessionSeconds, isTest: true);
    return _commit(b);
  }

  static Future<String> pause(DeviceDoc d) {
    final b = _db.batch();
    _command(b, d, 'PAUSE');
    _event(b, 'SESSION_PAUSE', d: d);
    return _commit(b);
  }

  static Future<String> resume(DeviceDoc d) {
    final b = _db.batch();
    _command(b, d, 'RESUME');
    _event(b, 'SESSION_RESUME', d: d);
    return _commit(b);
  }

  /// From LOCKED this is "Extend & Continue": unlocks and keeps the renter's session.
  static Future<String> extend(DeviceDoc d, int seconds, bool paid, {required bool wasLocked}) {
    final amount = d.isTestSession ? 0.0 : priceFor(seconds);
    final b = _db.batch();
    _command(b, d, 'EXTEND', {'addSeconds': seconds});
    _event(b, 'SESSION_EXTEND',
        d: d, seconds: seconds, amount: amount, paid: paid || amount == 0, note: wasLocked ? 'Extend & Continue' : null);
    if (wasLocked) _event(b, 'DEVICE_UNLOCK', d: d, note: 'Extend & Continue');
    if (d.sessionId != null) {
      b.update(_db.collection('sessions').doc(d.sessionId), {
        'purchasedSeconds': FieldValue.increment(seconds),
        'amountTotal': FieldValue.increment(amount),
        'amountPaid': FieldValue.increment(paid ? amount : 0),
        'amountUnpaid': FieldValue.increment(paid ? 0 : amount),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    if (!paid && amount > 0 && d.renterId != null) {
      b.update(_db.collection('renters').doc(d.renterId), {
        'total_utang': FieldValue.increment(amount),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return _commit(b);
  }

  static Future<String> remoteLock(DeviceDoc d) {
    final b = _db.batch();
    _command(b, d, 'LOCK');
    _event(b, 'DEVICE_LOCK', d: d, note: 'Remote lock');
    return _commit(b);
  }

  /// "Unlock Only (End Session)": no extra time; phone returns to AVAILABLE.
  static Future<String> unlockOnly(DeviceDoc d) {
    final b = _db.batch();
    _command(b, d, 'UNLOCK_END');
    _event(b, 'DEVICE_UNLOCK', d: d, note: 'Unlock Only (End Session)');
    if (d.sessionId != null) {
      b.update(_db.collection('sessions').doc(d.sessionId), {
        'status': 'ENDED',
        'endedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return _commit(b);
  }

  static Future<String> silence(DeviceDoc d) {
    final b = _db.batch();
    _command(b, d, 'SILENCE');
    return _commit(b);
  }

  static Future<String> testAlarm(DeviceDoc d) {
    final b = _db.batch();
    _command(b, d, 'TEST_ALARM');
    return _commit(b);
  }

  // ------------------------------------------------------------ renters

  static Future<void> createRenter(String name, String contact, String idNotes) async {
    final ref = _db.collection('renters').doc();
    await ref.set({
      'id': ref.id,
      'name': name.trim(),
      'contact': contact.trim(),
      'idNotes': idNotes.trim(),
      'total_utang': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<String> payUtang(Renter r, double amount) {
    final amt = amount.clamp(0, r.totalUtang).toDouble();
    if (amt <= 0) throw ArgumentError('Nothing to pay');
    final b = _db.batch();
    b.update(_db.collection('renters').doc(r.id), {
      'total_utang': FieldValue.increment(-amt),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _event(b, 'UTANG_PAYMENT', renterId: r.id, renterName: r.name, amount: amt, paid: true, isTest: false);
    return _commit(b);
  }

  // ------------------------------------------------------------ devices / settings

  /// Creates the phone's Auth account via a SECONDARY app ("SecondaryWorker"),
  /// so the admin stays signed in, then writes devices/{uid}.
  static Future<String> provisionDevice({
    required String label,
    required String email,
    required String password,
    required String model,
  }) async {
    final secondary = await Firebase.initializeApp(name: 'SecondaryWorker', options: DefaultFirebaseOptions.currentPlatform)
        .catchError((_) => Firebase.app('SecondaryWorker'));
    try {
      final auth = FirebaseAuth.instanceFor(app: secondary);
      final cred = await auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
      final uid = cred.user!.uid;
      await auth.signOut();
      await _db.collection('devices').doc(uid).set({
        'id': uid,
        'label': label.trim(),
        'email': email.trim().toLowerCase(),
        'model': model.trim(),
        'notes': '',
        'status': 'AVAILABLE',
        'remainingSeconds': 0,
        'anchorAt': null,
        'sessionId': null,
        'renterId': null,
        'renterName': null,
        'isTestSession': false,
        'alarmActive': false,
        'lockReason': null,
        'lastAckCommandId': null,
        'lastCommand': null,
        'lastSyncAt': null,
        'platform': null,
        'deviceOwner': false,
        'appVersion': null,
        'protections': null,
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': _uid,
      });
      return uid;
    } finally {
      unawaited(secondary.delete().catchError((_) {}));
    }
  }

  /// Visible master PIN (admins only) + salted hash for phones (offline unlock).
  static Future<String> saveMasterPin(String pin) {
    final salt = randomSalt();
    final b = _db.batch()
      ..set(_db.collection('settings').doc('global'),
          {'masterPin': pin, 'ratePerHour': ratePerHour, 'updatedAt': FieldValue.serverTimestamp()},
          SetOptions(merge: true))
      ..set(_db.collection('settings').doc('devicePin'),
          {'salt': salt, 'hash': hashPin(pin, salt), 'updatedAt': FieldValue.serverTimestamp()});
    return _commit(b);
  }

  // ------------------------------------------------------------ per-phone owner PINs

  /// Asks THAT phone to show "Add owner PIN" for a PIN named [label]. Only while
  /// the unit is AVAILABLE: the owner types the PIN on the rental phone itself.
  static Future<String> requestUnlockSetup(DeviceDoc d, String label) {
    if (d.status != 'AVAILABLE') {
      throw StateError('Add owner PINs while the unit is Available (not rented).');
    }
    if (d.unlockPins.length >= maxUnlockPins) {
      throw StateError('A unit can hold at most $maxUnlockPins PINs.');
    }
    final b = _db.batch()
      ..update(_db.collection('devices').doc(d.id), {
        'unlockSetup': {
          'method': 'PIN',
          'status': 'REQUESTED',
          'label': label.trim().isEmpty ? 'Owner' : label.trim(),
          'requestedAt': FieldValue.serverTimestamp(),
          'configuredAt': null,
        },
      });
    return _commit(b);
  }

  static Future<String> cancelUnlockSetup(DeviceDoc d) {
    final b = _db.batch()
      ..update(_db.collection('devices').doc(d.id), {'unlockSetup.status': d.unlockConfigured ? 'CONFIGURED' : 'CANCELLED'});
    return _commit(b);
  }

  /// Removes one owner PIN (hash on the device doc + plain copy).
  static Future<String> removeUnlockPin(DeviceDoc d, String pinId) {
    final b = _db.batch()
      ..update(_db.collection('devices').doc(d.id), {'unlockPins.$pinId': FieldValue.delete()})
      ..set(
        _db.collection('deviceSecrets').doc(d.id),
        {
          'pins': {pinId: FieldValue.delete()},
        },
        SetOptions(merge: true),
      );
    return _commit(b);
  }

  /// The unit's plain-text owner PINs by id: readable by admins only (Firestore rules).
  static Future<Map<String, String>> fetchDevicePins(String deviceId) async {
    final s = await _db.collection('deviceSecrets').doc(deviceId).get();
    final pins = s.data()?['pins'];
    if (pins is! Map) return const {};
    return {
      for (final e in pins.entries)
        if (e.key is String) e.key as String: (e.value is Map ? (e.value as Map)['pin'] as String? : null) ?? '',
    };
  }
}
