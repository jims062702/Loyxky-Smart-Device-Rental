import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _ts(dynamic v) => v is Timestamp ? v.toDate() : null;

/// devices/{deviceId}: deviceId == the rental phone account's uid.
class DeviceDoc {
  DeviceDoc({
    required this.id,
    required this.label,
    required this.email,
    required this.model,
    required this.status,
    required this.remainingSeconds,
    required this.anchorAt,
    required this.sessionId,
    required this.renterId,
    required this.renterName,
    required this.isTestSession,
    required this.alarmActive,
    required this.lockReason,
    required this.lastCommandId,
    required this.lastCommandType,
    required this.lastAckCommandId,
    required this.lastSyncAt,
    required this.platform,
    required this.deviceOwner,
    this.unlockStatus,
    this.unlockLabel,
    this.unlockPins = const {},
  });

  final String id, label, email, model, status;
  final int remainingSeconds;
  final DateTime? anchorAt, lastSyncAt;
  final String? sessionId, renterId, renterName, lockReason, lastCommandId, lastCommandType, lastAckCommandId, platform;
  final bool isTestSession, alarmActive, deviceOwner;

  /// Owner-PIN request: REQUESTED (admin asked) | CONFIGURED | CANCELLED | null,
  /// and the name of the PIN being added.
  final String? unlockStatus, unlockLabel;

  /// One or more owner PINs (id → label/salt/hash). ANY of them unlocks the phone.
  final Map<String, UnlockPin> unlockPins;
  bool get unlockConfigured => unlockPins.isNotEmpty;
  bool get unlockRequested => unlockStatus == 'REQUESTED';

  factory DeviceDoc.fromSnap(DocumentSnapshot<Map<String, dynamic>> s) {
    final d = s.data() ?? const {};
    final last = d['lastCommand'] as Map<String, dynamic>?;
    final setup = d['unlockSetup'] as Map<String, dynamic>?;
    return DeviceDoc(
      id: s.id,
      label: d['label'] as String? ?? s.id,
      email: d['email'] as String? ?? '',
      model: d['model'] as String? ?? '',
      status: d['status'] as String? ?? 'AVAILABLE',
      remainingSeconds: (d['remainingSeconds'] as num?)?.toInt() ?? 0,
      anchorAt: _ts(d['anchorAt']),
      sessionId: d['sessionId'] as String?,
      renterId: d['renterId'] as String?,
      renterName: d['renterName'] as String?,
      isTestSession: d['isTestSession'] as bool? ?? false,
      alarmActive: d['alarmActive'] as bool? ?? false,
      lockReason: d['lockReason'] as String?,
      lastCommandId: last?['id'] as String?,
      lastCommandType: last?['type'] as String?,
      lastAckCommandId: d['lastAckCommandId'] as String?,
      lastSyncAt: _ts(d['lastSyncAt']),
      platform: d['platform'] as String?,
      deviceOwner: d['deviceOwner'] as bool? ?? false,
      unlockStatus: setup?['status'] as String?,
      unlockLabel: setup?['label'] as String?,
      unlockPins: UnlockPin.mapFrom(d['unlockPins']),
    );
  }

  /// Extrapolated locally from the last discrete sync (nothing is written per second).
  int liveRemaining(DateTime now) {
    final base = remainingSeconds < 0 ? 0 : remainingSeconds;
    if (status != 'ACTIVE' || anchorAt == null) return base;
    final elapsed = now.difference(anchorAt!).inSeconds;
    final left = base - (elapsed < 0 ? 0 : elapsed);
    return left < 0 ? 0 : left;
  }

  bool needsAttention(DateTime now) => status == 'LOCKED' || (status == 'ACTIVE' && liveRemaining(now) <= 0);

  bool get hasPendingCommand => lastCommandId != null && lastCommandId != lastAckCommandId;

  String statusLabel(DateTime now) {
    if (status == 'ACTIVE' && liveRemaining(now) <= 0) return 'EXPIRED';
    if (status == 'LOCKED') return lockReason == 'REMOTE' ? 'LOCKED' : 'EXPIRED';
    return status;
  }
}

class Renter {
  Renter({
    required this.id,
    required this.name,
    required this.contact,
    required this.idNotes,
    required this.totalUtang,
    this.savedSeconds = 0,
  });

  final String id, name, contact, idNotes;
  final double totalUtang;

  /// Paid time the renter has not used yet. Starting a session moves all of it onto the phone;
  /// ending a session moves what is left back (the phone does that, it runs the clock).
  final int savedSeconds;

  factory Renter.fromSnap(DocumentSnapshot<Map<String, dynamic>> s) {
    final d = s.data() ?? const {};
    final saved = (d['saved_seconds'] as num?)?.toInt() ?? 0;
    return Renter(
      id: s.id,
      name: d['name'] as String? ?? '',
      contact: d['contact'] as String? ?? '',
      idNotes: d['idNotes'] as String? ?? '',
      totalUtang: (d['total_utang'] as num?)?.toDouble() ?? 0,
      savedSeconds: saved < 0 ? 0 : saved,
    );
  }
}

/// Most owner PINs one phone can hold (also enforced by firestore.rules).
const maxUnlockPins = 10;

/// One owner PIN of a rental phone (salt + hash only; the plain PIN is in deviceSecrets).
class UnlockPin {
  const UnlockPin({required this.label, required this.salt, required this.hash, this.createdAt});
  final String label, salt, hash;
  final DateTime? createdAt;

  static Map<String, UnlockPin> mapFrom(dynamic raw) {
    if (raw is! Map) return const {};
    final out = <String, UnlockPin>{};
    raw.forEach((k, v) {
      if (k is String && v is Map && v['salt'] is String && v['hash'] is String) {
        out[k] = UnlockPin(
          label: v['label'] as String? ?? 'PIN',
          salt: v['salt'] as String,
          hash: v['hash'] as String,
          createdAt: _ts(v['createdAt']),
        );
      }
    });
    return out;
  }
}
