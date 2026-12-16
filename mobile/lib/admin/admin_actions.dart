import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/login_qr.dart';
import '../core/models.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import '../firebase_options.dart';

/// Admin Firestore actions. Mirrors web/src/lib/actions.ts exactly: every action is
/// ONE batch = command for one phone + lastCommand + ledger event + billing effects.
class AdminActions {
  static final _db = FirebaseFirestore.instance;
  static String get _uid => FirebaseAuth.instance.currentUser!.uid;

  // ------------------------------------------------------------ instant saves
  // Firestore applies a write to its local cache the moment it is made, so every screen shows the change at
  // once. We never wait for the server's confirmation: the write goes out in the background (kept and retried
  // while offline). If the server refuses it later, Firestore undoes it on screen and [onWriteError] says so.

  /// Kept up to date by AdminData from its Firestore listener: false while this phone has no connection.
  static bool online = true;

  /// Shows a message for a save the server refused after the screen already moved on (set by AdminHome).
  static void Function(String message)? onWriteError;
  static String? _label;

  /// Runs [fn] with a name, so an error that comes back later can say which change failed.
  static Future<T> labeled<T>(String label, Future<T> Function() fn) async {
    _label = label;
    try {
      return await fn();
    } finally {
      _label = null;
    }
  }

  static void _inBackground(Future<void> write) {
    final label = _label;
    write.catchError((Object e) {
      final why = e is FirebaseException && e.code == 'permission-denied' ? 'the server refused it' : '$e';
      onWriteError?.call('Not saved: ${label ?? 'a change'} ($why). It was undone.');
    });
  }

  /// 'saved' at once (sent in the background), or 'queued' while offline (sent when back online).
  static Future<String> _commit(WriteBatch b) async {
    _inBackground(b.commit());
    return online ? 'saved' : 'queued';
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

  /// Walk-in renters have no renter record: they pay upfront (no utang) and have no saved time.
  static const walkInName = 'Walk-in';

  /// Starts a rental. A renter's whole saved time goes onto the phone, plus [addSeconds] bought now
  /// (paid, or added to their utang). Only the time bought now is charged. Walk-ins must buy time.
  static Future<String> startSession(DeviceDoc d, Renter? r, int addSeconds, bool paid) {
    final saved = r?.savedSeconds ?? 0;
    final seconds = saved + (addSeconds < 0 ? 0 : addSeconds);
    if (seconds <= 0) {
      throw StateError(r != null ? '${r.name} has no saved time. Add time to start.' : 'Choose how long to rent.');
    }
    final amount = priceFor(addSeconds);
    if (r == null || amount == 0) paid = true; // utang needs a renter and something to charge
    final renterName = r?.name ?? walkInName;
    final b = _db.batch();
    final s = _db.collection('sessions').doc();
    b.set(s, {
      'id': s.id,
      'deviceId': d.id,
      'deviceLabel': d.label,
      'renterId': r?.id,
      'renterName': renterName,
      'isTestSession': false,
      'status': 'ACTIVE',
      'startedAt': FieldValue.serverTimestamp(),
      'endedAt': null,
      'purchasedSeconds': addSeconds,
      'savedSecondsUsed': saved,
      'amountTotal': amount,
      'amountPaid': paid ? amount : 0,
      'amountUnpaid': paid ? 0 : amount,
      'createdBy': _uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _command(b, d, 'START', {
      'sessionId': s.id,
      'renterId': r?.id,
      'renterName': renterName,
      'seconds': seconds,
      'isTestSession': false,
    });
    // `seconds` on the event is time SOLD now (analytics counts it once); saved time was sold earlier.
    _event(b, 'SESSION_START',
        d: d,
        renterId: r?.id,
        renterName: renterName,
        sessionId: s.id,
        seconds: addSeconds,
        amount: amount,
        paid: paid,
        isTest: false,
        note: saved > 0 ? 'Used ${formatDuration(saved)} saved time' : null);
    final addUtang = !paid && amount > 0;
    if (r != null && (saved > 0 || addUtang)) {
      b.update(_db.collection('renters').doc(r.id), {
        if (saved > 0) 'saved_seconds': FieldValue.increment(-saved),
        if (addUtang) 'total_utang': FieldValue.increment(amount),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return _commit(b);
  }

  /// Adds time to a renter, paid or as utang. If they are on a phone right now ([phone]) it goes
  /// straight onto it (an extend; from "time's up" it also unlocks). Otherwise it is saved for next time.
  static Future<String> addRenterTime(Renter r, int seconds, bool paid, DeviceDoc? phone) {
    if (seconds < 60) throw StateError('Add at least 1 minute.');
    if (phone != null) return extend(phone, seconds, paid, wasLocked: phone.needsAttention(DateTime.now()));
    final amount = priceFor(seconds);
    final b = _db.batch()
      ..update(_db.collection('renters').doc(r.id), {
        'saved_seconds': FieldValue.increment(seconds),
        if (!paid && amount > 0) 'total_utang': FieldValue.increment(amount),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    _event(b, 'TIME_PURCHASE',
        renterId: r.id,
        renterName: r.name,
        seconds: seconds,
        amount: amount,
        paid: paid || amount == 0,
        isTest: false,
        note: 'Added to saved time');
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

  /// "End session": no extra time; the phone locks until the next rental. With [saveTime] the phone moves
  /// the time left back to the renter's saved time when it applies this (it runs the clock, so it is exact).
  static Future<String> unlockOnly(DeviceDoc d, {bool saveTime = true}) {
    final b = _db.batch();
    _command(b, d, 'UNLOCK_END', {'saveTime': saveTime});
    _event(b, 'DEVICE_UNLOCK', d: d, note: saveTime ? 'End session' : 'End session (time not saved)');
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
    _inBackground(ref.set({
      'id': ref.id,
      'name': name.trim(),
      'contact': contact.trim(),
      'idNotes': idNotes.trim(),
      'total_utang': 0,
      'saved_seconds': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }));
  }

  /// Name, contact and ID notes only: utang and saved time change through their own actions.
  static Future<String> updateRenter(String id, String name, String contact, String idNotes) async {
    _inBackground(_db.collection('renters').doc(id).update({
      'name': name.trim(),
      'contact': contact.trim(),
      'idNotes': idNotes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    }));
    return online ? 'saved' : 'queued';
  }

  /// Past rentals stay in the event log (analytics); the renter's utang and saved time go with them.
  static Future<String> deleteRenter(String id) async {
    _inBackground(_db.collection('renters').doc(id).delete());
    return online ? 'saved' : 'queued';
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

  /// Runs [work] on a SECONDARY Firebase app ("SecondaryWorker") so the admin stays signed in.
  static Future<T> _withSecondaryAuth<T>(Future<T> Function(FirebaseAuth auth) work) async {
    final secondary = await Firebase.initializeApp(name: 'SecondaryWorker', options: DefaultFirebaseOptions.currentPlatform)
        .catchError((_) => Firebase.app('SecondaryWorker'));
    try {
      return await work(FirebaseAuth.instanceFor(app: secondary));
    } finally {
      unawaited(secondary.delete().catchError((_) {}));
    }
  }

  /// Creates the phone's Auth account, then writes devices/{uid} and the
  /// admin-only deviceLogins/{uid} that the sign-in QR is drawn from.
  static Future<LoginQr> provisionDevice({
    required String label,
    required String email,
    required String password,
    required String model,
  }) async {
    final mail = email.trim().toLowerCase();
    final uid = await _withSecondaryAuth((auth) async {
      final cred = await auth.createUserWithEmailAndPassword(email: mail, password: password);
      await auth.signOut();
      return cred.user!.uid;
    });
    final b = _db.batch()
      ..set(_db.collection('devices').doc(uid), {
        'id': uid,
        'label': label.trim(),
        'email': mail,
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
      })
      ..set(_db.collection('deviceLogins').doc(uid), {
        'email': mail,
        'password': password,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    _inBackground(b.commit()); // the account above needed the server; these documents don't wait
    return LoginQr(mail, password);
  }

  /// The phone's saved sign-in (admins only, Firestore rules). Null for phones
  /// created before sign-in QRs existed: use [saveDeviceLogin] once for those.
  static Future<LoginQr?> fetchDeviceLogin(String deviceId) async {
    final s = await _db.collection('deviceLogins').doc(deviceId).get();
    final m = s.data();
    final email = m?['email'];
    final password = m?['password'];
    if (email is! String || password is! String || password.isEmpty) return null;
    return LoginQr(email, password);
  }

  /// Checks [password] against the phone's account first (a wrong one would make a useless QR).
  static Future<LoginQr> saveDeviceLogin(DeviceDoc d, String password) async {
    final email = d.email.trim().toLowerCase();
    await _withSecondaryAuth((auth) async {
      final cred = await auth.signInWithEmailAndPassword(email: email, password: password);
      final uid = cred.user?.uid;
      await auth.signOut();
      if (uid != d.id) throw StateError('That account belongs to a different phone.');
    });
    _inBackground(_db.collection('deviceLogins').doc(d.id).set({
      'email': email,
      'password': password,
      'updatedAt': FieldValue.serverTimestamp(),
    }));
    return LoginQr(email, password);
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

  /// Protection password: needed on a rental phone to remove anti-uninstall / anti-factory-reset.
  /// Visible to admins in settings/global; phones get only a salted hash (settings/protection).
  static Future<String> saveProtectionPassword(String password) {
    final salt = randomSalt();
    final b = _db.batch()
      ..set(_db.collection('settings').doc('global'),
          {'protectionPassword': password, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true))
      ..set(_db.collection('settings').doc('protection'),
          {'salt': salt, 'hash': hashPin(password, salt), 'updatedAt': FieldValue.serverTimestamp()});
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
