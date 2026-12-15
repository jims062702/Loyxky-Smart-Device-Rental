import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin/admin_home.dart';
import 'core/native.dart';
import 'core/theme.dart';
import 'device/device_controller.dart';
import 'device/device_home.dart';
import 'firebase_options.dart';
import 'widgets/splash.dart';

class LoyxkyApp extends StatelessWidget {
  const LoyxkyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'LOYXKY — Smart Device Rental',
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
    if (mounted) setState(() => _role = role);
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
      _Role.resolving => const Scaffold(body: Center(child: CircularProgressIndicator())),
      _Role.signedOut => const _LoginScreen(),
      _Role.admin => const AdminHome(),
      _Role.device => _device == null
          ? const _Message(icon: Icons.android_rounded, title: 'Android only', body: 'Rental-unit mode needs the Android app.')
          : DeviceHome(controller: _device!),
      _Role.none => _Message(
          icon: Icons.gpp_bad_rounded,
          title: 'No LOYXKY access',
          body: '${FirebaseAuth.instance.currentUser?.email} is neither an admin nor a provisioned unit.',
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
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 48, color: LX.amber),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center, style: const TextStyle(color: LX.muted)),
              ?action,
            ]),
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

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: _email.text.trim(), password: _password.text);
    } on FirebaseAuthException catch (e) {
      setState(() => _error = switch (e.code) {
            'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Wrong email or password.',
            'network-request-failed' => 'No internet. The first sign-in must be online.',
            _ => e.message ?? e.code,
          });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  LoyxkyLogo(size: 56),
                  SizedBox(width: 14),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('LOYXKY', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
                    Text('SMART DEVICE RENTAL', style: TextStyle(fontSize: 10, letterSpacing: 3, color: LX.muted)),
                  ]),
                ]),
                const SizedBox(height: 32),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  decoration: const InputDecoration(labelText: 'Email (admin or unitNN@loyxky.app)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(labelText: 'Password'),
                  onSubmitted: (_) => _signIn(),
                ),
                if (_error != null)
                  Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: LX.red))),
                const SizedBox(height: 18),
                FilledButton(onPressed: _busy ? null : _signIn, child: Text(_busy ? 'Signing in…' : 'Sign in')),
                const SizedBox(height: 14),
                const Text(
                  'Owner accounts open the admin dashboard. Rental-unit accounts turn this phone into a LOYXKY unit.\n'
                  'Create the first owner account on the web dashboard.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: LX.faint, fontSize: 12),
                ),
              ]),
            ),
          ),
        ),
      );
}
