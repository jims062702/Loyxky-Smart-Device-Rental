import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/native.dart';
import '../core/pin.dart';
import '../core/pricing.dart';

/// Device-side Firestore writes. Same contract as web/src/lib/deviceSync.ts:
///  * the phone is the single writer of its live state;
///  * writes happen ONLY on discrete events (command ack, auto-lock, owner
///    unlock/extend, reconnect refresh), never per second;
///  * batches are fire-and-forget: with offline persistence they queue while
///    offline and sync automatically when the phone is back online.
class DeviceSync {
  DeviceSync(this.deviceId);

  final String deviceId;
  String label = '';
  String appVersion = '1.0.0';
  bool deviceOwner = false;
  Map<String, bool> protections = const {};

  final _db = FirebaseFirestore.instance;
  DocumentReference<Map<String, dynamic>> get _dev => _db.collection('devices').doc(deviceId);

  Map<String, dynamic> _state(NativeState s, {String? ackId}) => {
        'status': s.status,
        'remainingSeconds': s.remainingSeconds,
        'anchorAt': FieldValue.serverTimestamp(),
        'sessionId': s.sessionId,
        'renterId': s.renterId,
        'renterName': s.renterName,
        'isTestSession': s.isTestSession,
        'alarmActive': s.alarmActive,
        'lockReason': s.lockReason,
        'lastSyncAt': FieldValue.serverTimestamp(),
        'platform': 'android',
        'deviceOwner': deviceOwner,
        'appVersion': appVersion,
        'protections': protections,
        'lastAckCommandId': ?ackId,
      };

  void _event(
    WriteBatch b,
    NativeState s,
    String type, {
    int seconds = 0,
    double amount = 0,
    bool paid = true,
    String? note,
    String? sessionId,
    String? renterId,
    String? renterName,
    bool? isTest,
  }) {
    final ref = _db.collection('events').doc();
    b.set(ref, {
      'id': ref.id,
      'type': type,
      'at': FieldValue.serverTimestamp(),
      'dayKey': dayKey(),
      'actor': 'device',
      'deviceId': deviceId,
      'deviceLabel': label,
      'renterId': renterId ?? s.renterId,
      'renterName': renterName ?? s.renterName,
      'sessionId': sessionId ?? s.sessionId,
      'seconds': seconds,
      'amount': amount,
      'paid': paid,
      'isTestSession': isTest ?? s.isTestSession,
      'note': note,
    });
  }

  void _fire(WriteBatch b) => b.commit().catchError((Object e) {
        // ignore: avoid_print
        print('[LOYXKY] device write failed: $e');
      });

  // ------------------------------------------------------------ Owner Unlock PIN (per phone)

  /// Adds one owner PIN (a unit may hold several, e.g. owner + staff). Device
  /// doc gets only salt + hash (used offline); the plain PIN goes to
  /// deviceSecrets/{id}, which only admins can read, so the owner can look it
  /// up if forgotten. Cached locally first, so it works at once even offline.
  Future<void> addOwnerPin(String pin, String label) async {
    final id = randomSalt(6);
    final salt = randomSalt();
    final hash = hashPin(pin, salt);
    await UnitPinCache.add(salt, hash);
    final b = _db.batch()
      ..update(_dev, {
        'unlockSetup.status': 'CONFIGURED',
        'unlockSetup.configuredAt': FieldValue.serverTimestamp(),
        'unlockPins.$id': {'label': label, 'salt': salt, 'hash': hash, 'createdAt': FieldValue.serverTimestamp()},
      })
      ..set(
        _db.collection('deviceSecrets').doc(deviceId),
        {
          'deviceId': deviceId,
          'pins': {
            id: {'label': label, 'pin': pin, 'updatedAt': FieldValue.serverTimestamp()},
          },
        },
        SetOptions(merge: true),
      );
    _fire(b);
  }

  void cancelOwnerPinSetup({required bool hasPin}) {
    final b = _db.batch()..update(_dev, {'unlockSetup.status': hasPin ? 'CONFIGURED' : 'CANCELLED'});
    _fire(b);
  }

  void publish(NativeState s) {
    final b = _db.batch()..update(_dev, _state(s));
    _fire(b);
  }

  void ack(String cmdId, NativeState s, {String result = 'applied'}) {
    final b = _db.batch()
      ..update(_dev.collection('commands').doc(cmdId), {
        'processed': true,
        'processedAt': FieldValue.serverTimestamp(),
        'result': result,
      })
      ..update(_dev, _state(s, ackId: cmdId));
    _fire(b);
  }

  // ------------------------------------------------------------ renter saved time

  /// Time left that goes back to the renter's saved time when a session ends (renters only, never tests).
  static int leftoverToSave(NativeState before) {
    if (before.renterId == null || before.isTestSession || before.status == 'AVAILABLE') return 0;
    return before.remainingSeconds;
  }

  /// Moves [seconds] back to the renter's saved time. Must share a batch with the state write that ends
  /// the session: the rules check it against the time this phone last reported, while the renter is on it.
  void _returnSavedTime(WriteBatch b, NativeState before, int seconds) {
    if (seconds <= 0 || before.renterId == null) return;
    b.update(_db.collection('renters').doc(before.renterId), {
      'saved_seconds': FieldValue.increment(seconds),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _event(b, before, 'TIME_SAVED', seconds: seconds, note: 'Time left saved for the next rental');
    if (before.sessionId != null) {
      b.update(_db.collection('sessions').doc(before.sessionId), {
        'savedSecondsReturned': seconds,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// Admin "End session" applied here: ack + new state, and the renter keeps [savedSeconds].
  void ackEndSession(String cmdId, NativeState before, NativeState after, {required int savedSeconds}) {
    final b = _db.batch()
      ..update(_dev.collection('commands').doc(cmdId), {
        'processed': true,
        'processedAt': FieldValue.serverTimestamp(),
        'result': 'applied',
      })
      ..update(_dev, _state(after, ackId: cmdId));
    _returnSavedTime(b, before, savedSeconds);
    _fire(b);
  }

  /// 00:00:00 reached locally (possibly offline). [e] comes from the native pending queue.
  void reportExpired(NativeState now, Map<String, dynamic> e) {
    final b = _db.batch()..update(_dev, _state(now));
    final sessionId = e['sessionId'] as String?;
    _event(
      b,
      now,
      'DEVICE_LOCK',
      note: 'Time up (auto-lock)',
      sessionId: sessionId,
      renterId: e['renterId'] as String?,
      renterName: e['renterName'] as String?,
      isTest: e['isTestSession'] as bool?,
    );
    if (sessionId != null) {
      b.update(_db.collection('sessions').doc(sessionId), {
        'lockedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    _fire(b);
  }

  /// Owner "Extend & Continue" / extend on the phone itself (master PIN or biometrics).
  void reportOwnerExtend(NativeState before, NativeState after, int seconds, bool paid) {
    final amount = before.isTestSession ? 0.0 : priceFor(seconds);
    final wasLocked = before.status == 'LOCKED';
    final b = _db.batch()..update(_dev, _state(after));
    _event(b, after, 'SESSION_EXTEND',
        seconds: seconds, amount: amount, paid: paid || amount == 0, note: 'On-device owner extend');
    if (wasLocked) _event(b, after, 'DEVICE_UNLOCK', note: 'Extend & Continue (on-device)');
    if (after.sessionId != null) {
      b.update(_db.collection('sessions').doc(after.sessionId), {
        'purchasedSeconds': FieldValue.increment(seconds),
        'amountTotal': FieldValue.increment(amount),
        'amountPaid': FieldValue.increment(paid ? amount : 0),
        'amountUnpaid': FieldValue.increment(paid ? 0 : amount),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    if (!paid && amount > 0 && after.renterId != null) {
      b.update(_db.collection('renters').doc(after.renterId), {
        'total_utang': FieldValue.increment(amount),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    _fire(b);
  }

  /// Owner "End session" on the phone (works offline): the renter keeps [savedSeconds].
  void reportOwnerUnlockOnly(NativeState before, NativeState after, {int savedSeconds = 0}) {
    final b = _db.batch()..update(_dev, _state(after));
    _event(b, before, 'DEVICE_UNLOCK', note: 'End session (on-device)');
    if (before.sessionId != null) {
      b.update(_db.collection('sessions').doc(before.sessionId), {
        'status': 'ENDED',
        'endedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    _returnSavedTime(b, before, savedSeconds);
    _fire(b);
  }

  /// Owner pause on the phone itself: works with no internet (synced later).
  void reportOwnerPause(NativeState after) {
    final b = _db.batch()..update(_dev, _state(after));
    _event(b, after, 'SESSION_PAUSE', note: 'On-device owner pause');
    _fire(b);
  }

  void reportOwnerResume(NativeState after) {
    final b = _db.batch()..update(_dev, _state(after));
    _event(b, after, 'SESSION_RESUME', note: 'On-device owner resume');
    _fire(b);
  }
}
