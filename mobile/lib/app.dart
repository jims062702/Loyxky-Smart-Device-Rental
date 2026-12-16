import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin/admin_home.dart';
import 'core/login_qr.dart';
import 'core/native.dart';
import 'core/theme.dart';
import 'device/device_controller.dart';
import 'device/device_home.dart';
import 'firebase_options.dart';
import 'widgets/common.dart';
import 'widgets/qr_scan_screen.dart';
import 'widgets/splash.dart';

class LoyxkyApp extends StatelessWidget {
  const LoyxkyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        scaffoldMessengerKey: toastKey,
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: LX.theme(),
        home: const _Root(),
      );
}

enum _Role { resolving, signedOut, admin, device, none }

/// Auth + role resolution runs from initState, NOT from the splash animation:
/// at boot this Dart code runs in the cached engine before any screen is attached
/// (no frames), and the rental-phone sync must start anyway.
class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _splash = true;
  _Role _role = _Role.resolving;
  DeviceController? _device;
  StreamSubscription<User?>? _auth;

  @override
  void initState() {
    super.initState();
    if (DefaultFirebaseOptions.isConfigured) {
      _auth = FirebaseAuth.instance.authStateChanges().listen(_onUser);
    }
  }

  Future<void> _onUser(User? user) async {
    if (user == null) {
      _device?.dispose();
      _device = null;
      if (mounted) setState(() => _role = _Role.signedOut);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final key = 'loyxky.role.${user.uid}';
    // Cached role first: instant (and offline) start after a reboot.
    var role = switch (prefs.getString(key)) { 'admin' => _Role.admin, 'device' => _Role.device, _ => _Role.resolving };
    if (role == _Role.resolving) role = await _resolveRole(user.uid);
    if (role == _Role.admin || role == _Role.device) await prefs.setString(key, role.name);
    if (role == _Role.device && NativeRental.supported) {
      _device ??= DeviceController(user.uid)..start();
    }
    // The owner's own phone: no rental service, no permanent notification, no kiosk.
    if (role == _Role.admin && NativeRental.supported) {
      NativeRental.setRentalUnit(false).catchError((_) {});
      _releaseLeftoverAdmin();
    }
    if (mounted) setState(() => _role = role);
  }

  /// A phone that was once a rental phone keeps Device Admin, and Android refuses to uninstall an app
  /// that is a Device Admin. The owner's phone needs none of it, so it is released here.
  /// Device Owner phones are set up on purpose and are left alone.
  Future<void> _releaseLeftoverAdmin() async {
    try {
      final p = await NativeRental.protections();
      if (p['deviceAdmin'] == true && p['deviceOwner'] != true) {
        await NativeRental.removeHardening(releaseDeviceOwner: true);
      }
    } catch (_) {}
  }

  Future<_Role> _resolveRole(String uid) async {
    final db = FirebaseFirestore.instance;
    try {
      if ((await db.collection('admins').doc(uid).get()).exists) return _Role.admin;
    } catch (_) {}
    try {
      if ((await db.collection('devices').doc(uid).get()).exists) return _Role.device;
    } catch (_) {}
    return _Role.none;
  }

  @override
  void dispose() {
    _auth?.cancel();
    _device?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A locked/paused rental phone skips the splash: the lock screen must appear instantly.
    final lockedNow = _device?.state.isLockedLike ?? false;
    if (_splash && !lockedNow) return SplashScreen(onDone: () => setState(() => _splash = false));
    if (!DefaultFirebaseOptions.isConfigured) {
      return const _Message(
        icon: Icons.settings_rounded,
        title: 'Firebase not configured',
        body: 'Build with --dart-define-from-file=env/firebase.json (see docs/FIREBASE_SETUP.md).',
      );
    }
    return switch (_role) {
      _Role.resolving => const Scaffold(body: Backdrop(child: Center(child: CircularProgressIndicator()))),
      _Role.signedOut => const _LoginScreen(),
      _Role.admin => const AdminHome(),
      _Role.device => _device == null
          ? const _Message(icon: Icons.android_rounded, title: 'Android only', body: 'Rental-unit mode needs the Android app.')
          : DeviceHome(controller: _device!),
      _Role.none => _Message(
          icon: Icons.gpp_bad_rounded,
          title: 'No HULAM KO! access',
          body: '${FirebaseAuth.instance.currentUser?.email} is neither an admin nor a rental phone.',
          action: TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out')),
        ),
    };
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body, this.action});
  final IconData icon;
  final String title, body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Backdrop(
          tone: Tone.calm,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                IconTile(icon, color: LX.amber, size: 52),
                const SizedBox(height: 20),
                Text(title, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(body, textAlign: TextAlign.center, style: const TextStyle(color: LX.muted, height: 1.45)),
                if (action != null) ...[const SizedBox(height: 16), action!],
              ]),
            ),
          ),
        ),
      );
}

class _LoginScreen extends StatefulWidget {
  const _LoginScreen();

  @override
  State<_LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<_LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn({String? email, String? password}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email ?? _email.text.trim(),
        password: password ?? _password.text,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _error = switch (e.code) {
            'invalid-credential' || 'wrong-password' || 'user-not-found' =>
              email != null ? 'This QR is out of date. Show a fresh one from the admin.' : 'Wrong email or password.',
            'network-request-failed' => 'No internet. The first sign-in must be online.',
            _ => e.message ?? e.code,
          });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final qr = await Navigator.of(context).push<LoginQr>(MaterialPageRoute(builder: (_) => const QrScanScreen()));
    if (qr == null || !mounted) return;
    _email.text = qr.email;
    _password.clear(); // the password never shows on screen
    await _signIn(email: qr.email, password: qr.password);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Backdrop(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Center(child: AppLogo(size: 84)),
                    const SizedBox(height: 20),
                    const Center(child: Wordmark(size: 28)),
                    const SizedBox(height: 10),
                    const Text(
                      'Phone rental, on time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LX.muted, fontSize: 15),
                    ),
                    const SizedBox(height: 36),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                      onPressed: _busy ? null : _scan,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                      label: Text(_busy ? 'Signing in…' : 'Scan QR to sign in'),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Rental phones: on the admin, open Devices → Sign‑in QR.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LX.faint, fontSize: 12.5),
                    ),
                    const SizedBox(height: 28),
                    Row(children: [
                      Expanded(child: Divider(color: LX.line)),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text('or with email', style: TextStyle(color: LX.faint, fontSize: 12.5)),
                      ),
                      Expanded(child: Divider(color: LX.line)),
                    ]),
                    const SizedBox(height: 20),
                    Panel(
                      child: AutofillGroup(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          TextField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.username],
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(labelText: 'Email'),
                          ),
                          const SizedBox(height: 12),
                          PasswordField(
                            controller: _password,
                            autofillHints: const [AutofillHints.password],
                            decoration: const InputDecoration(labelText: 'Password'),
                            onSubmitted: (_) => _signIn(),
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Notice(_error!, icon: Icons.error_outline_rounded, color: LX.red),
                            ),
                          const SizedBox(height: 16),
                          OutlinedButton(onPressed: _busy ? null : () => _signIn(), child: const Text('Sign in')),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Owner accounts open the admin. Create the first owner account on the web admin.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LX.faint, fontSize: 12),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}
