import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Snapshot of the native (Kotlin) rental engine: the source of truth on the phone.
class NativeState {
  const NativeState({
    this.type = 'state',
    this.status = 'AVAILABLE',
    this.remainingMs = 0,
    this.sessionId,
    this.renterId,
    this.renterName,
    this.isTestSession = false,
    this.alarmActive = false,
    this.lockReason,
    this.utang = 0,
    this.reminderMinutes,
    this.rentalUnit = false,
    this.kiosk = false,
    this.maintenanceMs = 0,
    this.alarmTesting = false,
  });

  final String type, status;
  final int remainingMs;
  final String? sessionId, renterId, renterName, lockReason;
  final bool isTestSession, alarmActive;
  final double utang;
  final int? reminderMinutes;

  /// Signed in as a rental phone (role flag in the native layer).
  final bool rentalUnit;

  /// Phone is held on HULAM KO! right now (no running session, not in owner mode).
  final bool kiosk;

  /// Owner mode time left (Home / apps / Settings open), 0 when off.
  final int maintenanceMs;
  final bool alarmTesting;

  bool get isLockedLike => status == 'LOCKED' || status == 'PAUSED';
  bool get inOwnerMode => maintenanceMs > 0;
  int get remainingSeconds => (remainingMs / 1000).ceil();

  factory NativeState.fromMap(Map<dynamic, dynamic> m) => NativeState(
        type: m['type'] as String? ?? 'state',
        status: m['status'] as String? ?? 'AVAILABLE',
        remainingMs: (m['remainingMs'] as num?)?.toInt() ?? 0,
        sessionId: m['sessionId'] as String?,
        renterId: m['renterId'] as String?,
        renterName: m['renterName'] as String?,
        isTestSession: m['isTestSession'] as bool? ?? false,
        alarmActive: m['alarmActive'] as bool? ?? false,
        lockReason: m['lockReason'] as String?,
        utang: (m['utang'] as num?)?.toDouble() ?? 0,
        reminderMinutes: (m['minutes'] as num?)?.toInt(),
        rentalUnit: m['rentalUnit'] as bool? ?? false,
        kiosk: m['kiosk'] as bool? ?? false,
        maintenanceMs: (m['maintenanceMs'] as num?)?.toInt() ?? 0,
        alarmTesting: m['alarmTesting'] as bool? ?? false,
      );
}

/// Dart side of the platform channels (android/.../NativeBridge.kt).
class NativeRental {
  static const _m = MethodChannel('loyxky/native');
  static const _e = EventChannel('loyxky/events');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Stream<NativeState> events() =>
      _e.receiveBroadcastStream().map((e) => NativeState.fromMap(e as Map<dynamic, dynamic>));

  static Future<NativeState> getState() async =>
      NativeState.fromMap(await _m.invokeMethod<Map<dynamic, dynamic>>('getState') ?? const {});

  /// START / EXTEND / PAUSE / RESUME / LOCK / UNLOCK_END / SILENCE / TEST_ALARM
  static Future<NativeState> applyCommand(Map<String, dynamic> cmd) async =>
      NativeState.fromMap(await _m.invokeMethod<Map<dynamic, dynamic>>('applyCommand', cmd) ?? const {});

  static Future<void> setUtang(double utang) => _m.invokeMethod('setUtang', {'utang': utang});

  static Future<List<Map<String, dynamic>>> drainPendingEvents() async {
    final list = await _m.invokeMethod<List<dynamic>>('drainPendingEvents') ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Rental phone signed in: sets the native role flag, starts the service and the kiosk.
  static Future<void> ensureService() => _m.invokeMethod('ensureService');

  /// false on the owner's phone (admin) or when the owner signs a rental phone out:
  /// no service, no permanent notification, no kiosk.
  static Future<void> setRentalUnit(bool on) => _m.invokeMethod('setRentalUnit', {'on': on});

  /// Owner mode: Home, other apps and Settings open for [minutes], then it locks again by itself.
  static Future<NativeState> startMaintenance({int minutes = 15}) async =>
      NativeState.fromMap(await _m.invokeMethod<Map<dynamic, dynamic>>('startMaintenance', {'minutes': minutes}) ?? const {});

  static Future<NativeState> endMaintenance() async =>
      NativeState.fromMap(await _m.invokeMethod<Map<dynamic, dynamic>>('endMaintenance') ?? const {});

  static Future<bool> requestDeviceAdmin() async => await _m.invokeMethod<bool>('requestDeviceAdmin') ?? false;
  static Future<bool> requestOverlayPermission() async =>
      await _m.invokeMethod<bool>('requestOverlayPermission') ?? false;

  static Future<Map<String, bool>> applyHardening({bool blockUsbDebugging = false}) async =>
      _bools(await _m.invokeMethod('applyHardening', {'blockUsbDebugging': blockUsbDebugging}));

  static Future<Map<String, bool>> removeHardening({bool releaseDeviceOwner = false}) async =>
      _bools(await _m.invokeMethod('removeHardening', {'releaseDeviceOwner': releaseDeviceOwner}));

  static Future<Map<String, bool>> protections() async => _bools(await _m.invokeMethod('protections'));

  /// Owner only: allow managing apps in Settings for [minutes]. LOYXKY itself stays protected.
  static Future<Map<String, bool>> unlockAppControl({int minutes = 15}) async =>
      _bools(await _m.invokeMethod('unlockAppControl', {'minutes': minutes}));

  static Future<void> testAlarm({int ms = 5000}) => _m.invokeMethod('testAlarm', {'ms': ms});
  static Future<void> stopTestAlarm() => _m.invokeMethod('stopTestAlarm');
  static Future<void> showLockScreen() => _m.invokeMethod('showLockScreen');
  static Future<void> bringToFront() => _m.invokeMethod('bringToFront');
  static Future<void> requestBatteryExemption() => _m.invokeMethod('requestBatteryExemption');
  static Future<void> openExactAlarmSettings() => _m.invokeMethod('openExactAlarmSettings');
  static Future<void> openDndAccessSettings() => _m.invokeMethod('openDndAccessSettings');
  static Future<bool> requestUninstall() async => await _m.invokeMethod<bool>('requestUninstall') ?? false;

  static Future<Map<String, dynamic>> appInfo() async =>
      Map<String, dynamic>.from(await _m.invokeMethod<Map<dynamic, dynamic>>('appInfo') ?? const {});

  static Map<String, bool> _bools(dynamic m) =>
      Map<String, bool>.from((m as Map?)?.map((k, v) => MapEntry(k as String, v == true)) ?? const {});
}
