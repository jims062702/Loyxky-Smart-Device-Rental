import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/local_notifs.dart';
import '../core/models.dart';
import '../core/native.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import 'device_sync.dart';

/// Rental-phone brain (Dart side):
///   Firestore commands for THIS deviceId ─▶ native engine ─▶ ack + state publish
///   native expiry queue ─▶ DEVICE_LOCK event
///   settings/devicePin ─▶ local master PIN hash cache (offline owner unlock)
///   settings/protection ─▶ local protection-password hash (remove anti-uninstall, offline)
///   devices/{id}.unlockPins ─▶ local owner-PIN hash cache + "Add owner PIN" screen
///   renters/{current} ─▶ "Utang: ₱X" in the sticky notification
/// Lives in the cached Flutter engine, so it keeps running behind other apps.
class DeviceController extends ChangeNotifier {
  DeviceController(this.uid) : sync = DeviceSync(uid);

  final String uid;
  final DeviceSync sync;
  final _db = FirebaseFirestore.instance;

  NativeState state = const NativeState();
  String label = '';

  /// Longest remaining time seen for the current session (start + extensions): the ring's 100%.
  int _totalMs = 0;
  String? _totalFor;
  double get progress => _totalMs <= 0 ? 0 : (state.remainingMs / _totalMs).clamp(0.0, 1.0);

  bool get deviceOwner => protections['deviceOwner'] ?? false;

  /// Hard protections (Device Owner) or at least Device Admin + overlay (best effort).
  bool get protectedFully => deviceOwner;
  bool get protectedPartly => !deviceOwner && (protections['deviceAdmin'] ?? false) && (protections['overlay'] ?? false);
  Map<String, bool> protections = const {};
  String? reminder;
  bool reminderUrgent = false;
  bool started = false;

  /// Admin tapped "Add PIN" for this unit (the setup screen shows only while AVAILABLE).
  bool _setupDocRequested = false;
  bool get setupRequested => _setupDocRequested && state.status == 'AVAILABLE';

  /// Name of the PIN the admin asked to add (e.g. "Owner", "Staff - Ana").
  String setupLabel = 'Owner';
  int unitPinCount = 0;
  bool get unitPinConfigured => unitPinCount > 0;

  final List<StreamSubscription<dynamic>> _subs = [];
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _renterSub;
  String? _watchedRenter;
  List<String> _applied = [];
  bool? _wasFromCache;
  SharedPreferences? _prefs;

  DocumentReference<Map<String, dynamic>> get _devRef => _db.collection('devices').doc(uid);

  Future<void> start() async {
    if (started) return;
    started = true;
    _prefs = await SharedPreferences.getInstance();
    _applied = _prefs!.getStringList('loyxky.appliedCmds') ?? [];
    await LocalNotifs.requestPermission();
    try {
      await NativeRental.ensureService(); // rental phone: role flag, service, kiosk
      protections = await NativeRental.applyHardening();
      final info = await NativeRental.appInfo();
      sync.appVersion = info['versionName'] as String? ?? '1.0.0';
      state = await NativeRental.getState();
      _restoreTotal();
    } catch (e) {
      debugPrint('[LOYXKY] native layer unavailable: $e');
    }
    sync.deviceOwner = protections['deviceOwner'] ?? false;
    sync.protections = protections;

    _subs.add(NativeRental.events().listen(_onNative, onError: (_) {}));
    _subs.add(_devRef.snapshots(includeMetadataChanges: true).listen(_onDeviceDoc, onError: (_) {}));
    _subs.add(_devRef
        .collection('commands')
        .where('processed', isEqualTo: false)
        .snapshots()
        .listen(_onCommands, onError: (_) {}));
    _subs.add(_db.collection('settings').doc('devicePin').snapshots().listen((s) {
      final d = s.data();
      if (d != null && d['salt'] is String && d['hash'] is String) {
        PinCache.save(d['salt'] as String, d['hash'] as String);
      }
    }, onError: (_) {}));
    _subs.add(_db.collection('settings').doc('protection').snapshots().listen((s) {
      final d = s.data();
      if (d != null && d['salt'] is String && d['hash'] is String) {
        ProtectionCache.save(d['salt'] as String, d['hash'] as String);
      }
    }, onError: (_) {}));

    _watchRenter();
    await _drainPending();
    notifyListeners();
  }

  // ------------------------------------------------------------ native → dart

  void _onNative(NativeState s) {
    final renterChanged = s.renterId != state.renterId;
    state = s;
    _trackTotal();
    switch (s.type) {
      case 'expired':
        reminder = null;
        _drainPending();
      case 'reminder':
        reminderUrgent = s.reminderMinutes == 5;
        reminder = (s.isTestSession ? '[TEST] ' : '') +
            (reminderUrgent
                ? '5 minutos na lang! Palihug pag-extend o i-uli na ang unit.'
                : '10 minutos na lang ang nabilin sa imong oras!');
      case 'state':
        if (s.status != 'ACTIVE') reminder = null;
    }
    if (renterChanged) _watchRenter();
    notifyListeners();
  }

  Future<void> _drainPending() async {
    try {
      final events = await NativeRental.drainPendingEvents();
      for (final e in events) {
        if (e['type'] == 'EXPIRED') sync.reportExpired(state, e);
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------ firestore → native

  void _onDeviceDoc(DocumentSnapshot<Map<String, dynamic>> snap) {
    final d = snap.data();
    if (d == null) return;
    label = d['label'] as String? ?? label;
    sync.label = label;
    // Mirror the owner PINs (hashes) for offline unlock. An empty list only clears
    // the cache when it comes from the server, never from a stale local snapshot.
    final pins = UnlockPin.mapFrom(d['unlockPins']);
    if (pins.isNotEmpty) {
      UnitPinCache.replace([for (final p in pins.values) (salt: p.salt, hash: p.hash)]);
    } else if (!snap.metadata.isFromCache && !snap.metadata.hasPendingWrites) {
      UnitPinCache.clear();
    }
    unitPinCount = pins.length;
    final setup = d['unlockSetup'] as Map<String, dynamic>?;
    final wasRequested = setupRequested;
    _setupDocRequested = setup?['status'] == 'REQUESTED';
    final requestedLabel = (setup?['label'] as String?)?.trim() ?? '';
    setupLabel = requestedLabel.isEmpty ? 'Owner' : requestedLabel;
    if (setupRequested && !wasRequested) {
      NativeRental.bringToFront().catchError((_) {});
      LocalNotifs.show(8104, 'Add owner PIN: $setupLabel', 'Owner: open HULAM KO! on this phone and type the new PIN.');
    }
    final fromCache = snap.metadata.isFromCache;
    // Publish once on start, and again on every offline → online transition.
    if (_wasFromCache == null || (_wasFromCache == true && !fromCache)) {
      sync.publish(state);
      _drainPending();
    }
    _wasFromCache = fromCache;
    notifyListeners();
  }

  /// Snapshots can arrive while a previous batch is still being applied: serialize them.
  Future<void> _cmdQueue = Future.value();
  void _onCommands(QuerySnapshot<Map<String, dynamic>> q) {
    _cmdQueue = _cmdQueue.then((_) => _processCommands(q)).catchError((Object e) {
      debugPrint('[LOYXKY] command processing failed: $e');
    });
  }

  Future<void> _processCommands(QuerySnapshot<Map<String, dynamic>> q) async {
    final docs = q.docs.toList()
      ..sort((a, b) {
        final ta = (a.data()['issuedAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        final tb = (b.data()['issuedAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        return ta.compareTo(tb);
      });
    for (final doc in docs) {
      final c = doc.data();
      if (_applied.contains(doc.id)) {
        sync.ack(doc.id, state, result: 'duplicate'); // applied before a crash: just ack
        continue;
      }
      final type = c['type'] as String? ?? '';
      final cmd = <String, dynamic>{
        'type': type,
        'seconds': c['seconds'],
        'addSeconds': c['addSeconds'],
        'sessionId': c['sessionId'],
        'renterId': c['renterId'],
        'renterName': c['renterName'],
        'isTestSession': c['isTestSession'],
      }..removeWhere((_, v) => v == null);
      // Ending a session hands the time left back to the renter: read it fresh from the engine first.
      final before = type == 'UNLOCK_END' ? await _freshState() : state;
      try {
        state = await NativeRental.applyCommand(cmd);
        _trackTotal();
      } catch (e) {
        debugPrint('[LOYXKY] applyCommand failed: $e');
        continue;
      }
      _applied = [..._applied, doc.id];
      if (_applied.length > 100) _applied = _applied.sublist(_applied.length - 100);
      await _prefs?.setStringList('loyxky.appliedCmds', _applied);
      if (type == 'UNLOCK_END') {
        final saved = c['saveTime'] == false ? 0 : DeviceSync.leftoverToSave(before);
        sync.ackEndSession(doc.id, before, state, savedSeconds: saved);
        _announceEnd(before, saved);
      } else {
        sync.ack(doc.id, state);
        _announce(type, c);
      }
      // A new rental always starts fully locked down, even if the owner opened app settings earlier.
      if (type == 'START') await refreshProtections();
      if (type != 'START' && type != 'EXTEND') reminder = null;
      _watchRenter();
      notifyListeners();
    }
  }

  void _announce(String type, Map<String, dynamic> c) {
    switch (type) {
      case 'START':
        final secs = (c['seconds'] as num?)?.toInt() ?? 0;
        LocalNotifs.show(
          8101,
          c['isTestSession'] == true ? 'Test mode started' : 'Session started',
          '${formatDuration(secs)} • ${c['renterName'] ?? ''}',
        );
      case 'EXTEND':
        LocalNotifs.show(8102, 'Time extended', '+${formatDuration((c['addSeconds'] as num?)?.toInt() ?? 0)}');
    }
  }

  void _announceEnd(NativeState before, int savedSeconds) => LocalNotifs.show(
        8103,
        'Session ended',
        savedSeconds > 0
            ? '${formatClock(savedSeconds)} saved for ${before.renterName ?? 'the renter'}. Salamat!'
            : 'Unit is available again. Salamat!',
      );

  /// The engine's state right now (the countdown moves between UI updates).
  Future<NativeState> _freshState() async {
    try {
      return await NativeRental.getState();
    } catch (_) {
      return state;
    }
  }

  void _watchRenter() {
    final id = state.isTestSession ? null : state.renterId;
    if (id == _watchedRenter) return;
    _watchedRenter = id;
    _renterSub?.cancel();
    _renterSub = null;
    if (id == null) {
      NativeRental.setUtang(0).catchError((_) {});
      return;
    }
    _renterSub = _db.collection('renters').doc(id).snapshots().listen((s) {
      final utang = (s.data()?['total_utang'] as num?)?.toDouble() ?? 0;
      NativeRental.setUtang(utang).catchError((_) {});
    }, onError: (_) {});
  }

  // ------------------------------------------------------------ owner unlock PIN setup

  Future<void> addOwnerPin(String pin) async {
    await sync.addOwnerPin(pin, setupLabel);
    _setupDocRequested = false;
    unitPinCount++;
    notifyListeners();
  }

  Future<void> cancelOwnerPinSetup() async {
    sync.cancelOwnerPinSetup(hasPin: await UnitPinCache.has());
    _setupDocRequested = false;
    notifyListeners();
  }

  // ------------------------------------------------------------ owner actions (after owner PIN)

  // ------------------------------------------------------------ session ring

  void _trackTotal() {
    final id = state.sessionId;
    if (id == null || state.status == 'AVAILABLE') {
      _totalFor = null;
      _totalMs = 0;
      return;
    }
    if (id != _totalFor) {
      _totalFor = id;
      _totalMs = state.remainingMs;
    }
    if (state.remainingMs > _totalMs) {
      _totalMs = state.remainingMs;
      _prefs?.setString('loyxky.ringTotal', '$id:$_totalMs');
    } else if (_prefs?.getString('loyxky.ringTotal')?.startsWith('$id:') != true) {
      _prefs?.setString('loyxky.ringTotal', '$id:$_totalMs');
    }
  }

  void _restoreTotal() {
    final saved = _prefs?.getString('loyxky.ringTotal');
    final id = state.sessionId;
    if (saved != null && id != null && saved.startsWith('$id:')) {
      _totalFor = id;
      _totalMs = int.tryParse(saved.substring(id.length + 1)) ?? state.remainingMs;
    }
    _trackTotal();
  }

  Future<void> ownerExtend(int seconds, bool paid) async {
    final before = state;
    state = await NativeRental.applyCommand({'type': 'EXTEND', 'addSeconds': seconds});
    _trackTotal();
    sync.reportOwnerExtend(before, state, seconds, paid);
    notifyListeners();
  }

  /// Owner "End session" on the phone: works offline. A renter's time left is saved for their next rental.
  Future<void> ownerUnlockOnly() async {
    final before = await _freshState();
    state = await NativeRental.applyCommand({'type': 'UNLOCK_END'});
    final saved = DeviceSync.leftoverToSave(before);
    sync.reportOwnerUnlockOnly(before, state, savedSeconds: saved);
    _announceEnd(before, saved);
    _watchRenter();
    notifyListeners();
  }

  /// Owner pause on the phone: works with no internet, so the owner can stop the clock when the
  /// admin's Pause cannot reach the phone.
  Future<void> ownerPause() async {
    state = await NativeRental.applyCommand({'type': 'PAUSE'});
    reminder = null;
    sync.reportOwnerPause(state);
    notifyListeners();
  }

  Future<void> ownerSilence() async {
    state = await NativeRental.applyCommand({'type': 'SILENCE'});
    sync.publish(state);
    notifyListeners();
  }

  Future<void> ownerResume() async {
    state = await NativeRental.applyCommand({'type': 'RESUME'});
    sync.reportOwnerResume(state);
    notifyListeners();
  }

  Future<void> refreshProtections({bool blockUsbDebugging = false}) async {
    protections = await NativeRental.applyHardening(blockUsbDebugging: blockUsbDebugging);
    sync.deviceOwner = protections['deviceOwner'] ?? false;
    sync.protections = protections;
    sync.publish(state);
    notifyListeners();
  }

  /// Re-reads the protection status (e.g. after the owner comes back from Android Settings).
  /// Read-only: unlike [refreshProtections] it does not re-apply policies, so owner mode stays open.
  Future<void> reloadProtections() async {
    try {
      protections = await NativeRental.protections();
      state = await NativeRental.getState();
    } catch (_) {
      return;
    }
    sync.deviceOwner = deviceOwner;
    sync.protections = protections;
    notifyListeners();
  }

  /// Owner mode (after the owner PIN): Home, other apps and Settings (incl. managing apps)
  /// open for [minutes]. Locks again by itself, on any status change, and when a rental starts.
  Future<void> startOwnerMode({int minutes = 15}) async {
    state = await NativeRental.startMaintenance(minutes: minutes);
    protections = await NativeRental.protections();
    sync.protections = protections;
    sync.publish(state);
    notifyListeners();
  }

  Future<void> endOwnerMode() async {
    state = await NativeRental.endMaintenance();
    protections = await NativeRental.protections();
    sync.protections = protections;
    sync.publish(state);
    notifyListeners();
  }

  /// Owner (after the PIN): sign this unit out. Releases the kiosk and the rental notification.
  Future<void> signOutUnit() async {
    await NativeRental.setRentalUnit(false);
    await UnitPinCache.clear();
    await FirebaseAuth.instance.signOut();
  }

  void dismissReminder() {
    reminder = null;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _renterSub?.cancel();
    super.dispose();
  }
}
