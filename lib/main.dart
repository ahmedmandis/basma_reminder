import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'l10n/app_strings.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/locations_screen.dart';
import 'screens/settings_screen.dart';
import 'services/app_controller.dart';
import 'services/storage_service.dart';
import 'theme/app_theme.dart';
import 'widgets/lock_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // التقاط الأخطاء غير المتوقعة لعرض رسالة واضحة بدلاً من إغلاق التطبيق بصمت.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('PlatformDispatcher error: $error\n$stack');
    return true;
  };
  ErrorWidget.builder = (details) => Material(
    child: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'حدث خطأ غير متوقع / Unexpected error:\n${details.exceptionAsString()}',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
  );

  final controller = AppController();
  runApp(
    ChangeNotifierProvider.value(
      value: controller,
      child: const BasmaApp(),
    ),
  );

  unawaited(_bootstrapApp(controller));
}

Future<void> _bootstrapApp(AppController controller) async {
  try {
    final storage = await StorageService.create().timeout(
      const Duration(seconds: 5),
    );
    controller.attachStorage(storage);
  } catch (e) {
    debugPrint('Storage init error: $e');
  }
  await controller.initialize();
}

class BasmaApp extends StatelessWidget {
  const BasmaApp({super.key});

  Locale? _resolveLocale(String code) => switch (code) {
    'en' => const Locale('en', 'US'),
    'ar' => const Locale('ar', 'EG'),
    _ => null, // تلقائي حسب لغة الجهاز
  };

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final settings = controller.settings;
    final themeMode = settings.useSystemTheme
        ? ThemeMode.system
        : (settings.darkMode ? ThemeMode.dark : ThemeMode.light);

    return MaterialApp(
      title: settings.isEnglish
          ? 'Basmati - Punch Reminder'
          : 'بصمتي - مُذكّر البصمة',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: _resolveLocale(settings.languageCode),
      supportedLocales: const [
        Locale('ar', 'EG'),
        Locale('ar'),
        Locale('en', 'US'),
        Locale('en'),
      ],
      localeResolutionCallback: (deviceLocale, supportedLocales) {
        if (deviceLocale?.languageCode == 'en') {
          return const Locale('en', 'US');
        }
        return const Locale('ar', 'EG');
      },
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  bool _unlocked = false;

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
      if (mounted) setState(() => _unlocked = false);
    } else if (state == AppLifecycleState.resumed) {
      context.read<AppController>().reloadFromDisk();
    }
  }

  void _navigateToTab(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final settings = controller.settings;
    if (settings.appLockEnabled && !_unlocked) {
      return LockScreen(
        pin: settings.appLockPin,
        useBiometrics: settings.useBiometrics,
        onUnlocked: () => setState(() => _unlocked = true),
      );
    }

    final s = AppStrings.of(context);
    final pages = [
      HomeScreen(onNavigateTab: _navigateToTab),
      const LocationsScreen(),
      const HistoryScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _navigateToTab,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: s.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.place_outlined),
            selectedIcon: const Icon(Icons.place_rounded),
            label: s.navLocations,
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_outlined),
            selectedIcon: const Icon(Icons.history_rounded),
            label: s.navHistory,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: s.navSettings,
          ),
        ],
      ),
    );
  }
}
