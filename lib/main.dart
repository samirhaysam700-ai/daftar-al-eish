import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/app_providers.dart';
import 'screens/customers_screen.dart';
import 'screens/expenses_screen.dart';
import 'screens/home_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/pin_lock_screen.dart';
import 'screens/reports_screen.dart';
import 'services/update_service.dart';
import 'utils/theme.dart';
import 'widgets/update_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: DaftarAlEishApp()));
}

class DaftarAlEishApp extends ConsumerStatefulWidget {
  const DaftarAlEishApp({super.key});

  @override
  ConsumerState<DaftarAlEishApp> createState() => _DaftarAlEishAppState();
}

class _DaftarAlEishAppState extends ConsumerState<DaftarAlEishApp>
    with WidgetsBindingObserver {
  bool _unlocked = false;
  bool _checkedStartupUpdate = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (pausedAt != null &&
          DateTime.now().difference(pausedAt).inSeconds >= 30) {
        final settings = ref.read(settingsProvider);
        if (settings.lockEnabled && _unlocked) {
          setState(() => _unlocked = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: settings.bakeryName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: settings.lockEnabled && !_unlocked
          ? PinLockScreen(
              onUnlocked: () => setState(() => _unlocked = true),
            )
          : MainShell(
              onReady: (ctx) {
                if (!_checkedStartupUpdate && settings.autoCheckUpdates) {
                  _checkedStartupUpdate = true;
                  _silentCheckUpdate(ctx);
                }
              },
            ),
    );
  }

  Future<void> _silentCheckUpdate(BuildContext ctx) async {
    try {
      final info = await UpdateService.checkForUpdate();
      if (info.hasUpdate && ctx.mounted) {
        await showUpdateDialog(ctx, info);
      }
    } catch (_) {
      // Offline or rate-limited — stay completely silent
    }
  }
}

class MainShell extends StatefulWidget {
  final void Function(BuildContext context) onReady;

  const MainShell({super.key, required this.onReady});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady(context);
    });
  }

  static const _screens = [
    HomeScreen(),
    CustomersScreen(),
    ExpensesScreen(),
    ReportsScreen(),
    NotesScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'العملاء',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'المصاريف',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'التقارير',
          ),
          NavigationDestination(
            icon: Icon(Icons.sticky_note_2_outlined),
            selectedIcon: Icon(Icons.sticky_note_2_rounded),
            label: 'النوتة',
          ),
        ],
      ),
    );
  }
}
