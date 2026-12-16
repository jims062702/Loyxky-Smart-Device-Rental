import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/local_notifs.dart';
import '../core/models.dart';

/// One listener per collection for the whole admin UI (Spark-plan friendly).
/// Also raises a local notification on the OWNER's phone when a unit locks.
class AdminData extends ChangeNotifier {
  final _db = FirebaseFirestore.instance;
  final List<StreamSubscription<dynamic>> _subs = [];
  final Set<String> _alerted = {};

  List<DeviceDoc> devices = [];
  List<Renter> renters = [];
  String? masterPin;
  String? protectionPassword;
  bool loading = true;

  void start() {
    _subs.add(_db.collection('devices').orderBy('label').snapshots().listen((q) {
      devices = q.docs.map(DeviceDoc.fromSnap).toList();
      loading = false;
      _alertNewLocks();
      notifyListeners();
    }, onError: (_) {}));
    _subs.add(_db.collection('renters').orderBy('name').snapshots().listen((q) {
      renters = q.docs.map(Renter.fromSnap).toList();
      notifyListeners();
    }, onError: (_) {}));
    _subs.add(_db.collection('settings').doc('global').snapshots().listen((s) {
      masterPin = s.data()?['masterPin'] as String?;
      protectionPassword = s.data()?['protectionPassword'] as String?;
      notifyListeners();
    }, onError: (_) {}));
  }

  void _alertNewLocks() {
    for (final d in devices) {
      if (d.status == 'LOCKED' && !_alerted.contains(d.id)) {
        _alerted.add(d.id);
        LocalNotifs.show(
          9000 + d.id.hashCode % 900,
          '🔒 ${d.label} is LOCKED',
          d.lockReason == 'REMOTE' ? 'Remote lock active' : 'Time is up: ${d.renterName ?? ''} • Bayad!',
        );
      } else if (d.status != 'LOCKED') {
        _alerted.remove(d.id);
      }
    }
  }

  Renter? renter(String? id) {
    if (id == null) return null;
    for (final r in renters) {
      if (r.id == id) return r;
    }
    return null;
  }

  double get outstanding => renters.fold(0, (s, r) => s + r.totalUtang);

  /// The phone this renter is using right now (not a test), if any: their time is on it.
  DeviceDoc? phoneOf(String renterId) {
    for (final d in devices) {
      if (d.renterId == renterId && d.status != 'AVAILABLE' && !d.isTestSession) return d;
    }
    return null;
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
