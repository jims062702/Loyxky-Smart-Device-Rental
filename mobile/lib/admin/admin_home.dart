import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/splash.dart';
import 'admin_actions.dart';
import 'admin_data.dart';
import 'dashboard_page.dart';
import 'devices_page.dart';
import 'renters_page.dart';
import 'settings_page.dart';

/// Owner / Admin mode of the Flutter app (same Firestore contract as the Vercel web admin).
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  final _data = AdminData()..start();
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // Saves don't wait for the server: a refusal that comes back later is shown from here.
    AdminActions.onWriteError = (message) => toastGlobal(message, error: true);
  }

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _data,
      builder: (context, _) => Backdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              _BrandBar(online: _data.online),
              Expanded(
                child: IndexedStack(index: _tab, children: [
                  DashboardPage(data: _data),
                  RentersPage(data: _data),
                  DevicesPage(data: _data),
                  SettingsPage(data: _data),
                ]),
              ),
            ]),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: LX.line))),
            child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Dashboard'),
                NavigationDestination(icon: Icon(Icons.people_outline_rounded), selectedIcon: Icon(Icons.people_rounded), label: 'Renters'),
                NavigationDestination(icon: Icon(Icons.smartphone_outlined), selectedIcon: Icon(Icons.smartphone_rounded), label: 'Devices'),
                NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'Settings'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandBar extends StatelessWidget {
  const _BrandBar({required this.online});
  final bool online;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 16, 2),
        child: SizedBox(
          height: 32,
          child: Row(children: [
            const AppLogo(size: 26),
            const SizedBox(width: 9),
            const Wordmark(size: 14.5),
            const Spacer(),
            if (!online) const Pill('Offline · saves sync later', color: LX.amber, dot: true, dense: true),
          ]),
        ),
      );
}
