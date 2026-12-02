import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'cloud/cloud_app.dart';
import 'firebase_options.dart';

import 'screens/cash_screen.dart';
import 'screens/people_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/schedule_screen.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (CloudConfig.isConfigured) {
    // Bulut modu: Google ile giriş, ocaklar Firestore'da.
    await Firebase.initializeApp(options: CloudConfig.android);
    runApp(CloudApp(session: CloudSession.firebase()));
  } else {
    // Firebase ayarları yoksa veriler yalnızca telefonda tutulur.
    final store = AppStore();
    await store.load();
    runApp(CayOcagiApp(store: store));
  }
}

/// Store'u widget ağacına verir; değişince bağlı ekranlar yeniden çizilir.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child})
    : super(notifier: store);

  static AppStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// Yeniden çizim tetiklemeden erişim (buton callback'leri için).
  static AppStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

ThemeData appTheme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF8B4513), // çay rengi
    brightness: brightness,
  ),
  useMaterial3: true,
);

/// Ortak MaterialApp ayarları (Türkçe, tema).
MaterialApp buildMaterialApp({
  required Widget home,
  GlobalKey<NavigatorState>? navigatorKey,
  TransitionBuilder? builder,
}) => MaterialApp(
  title: 'Çay Ocağı',
  navigatorKey: navigatorKey,
  debugShowCheckedModeBanner: false,
  locale: const Locale('tr', 'TR'),
  supportedLocales: const [Locale('tr', 'TR')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: appTheme(Brightness.light),
  darkTheme: appTheme(Brightness.dark),
  builder: builder,
  home: home,
);

/// Bulutsuz (yerel) mod uygulaması.
class CayOcagiApp extends StatelessWidget {
  const CayOcagiApp({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) => StoreScope(
    store: store,
    child: buildMaterialApp(home: const HomeShell()),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final unpaid = store.summaryOf(store.currentMonth).unpaid.length;
    final debtors = store.debtors.length;

    // Her sekme kendi Scaffold'unu kurar ve alt menüyü kendisi taşır.
    // (İç içe Scaffold kullanmak bazı telefonlarda listenin altında
    // boşluk kalmasına yol açıyordu.)
    final bar = NavigationBar(
      selectedIndex: _index,
      onDestinationSelected: (i) {
        // Gizlenen sekmede açık kalan klavyeyi/odaklanmayı kapat.
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _index = i);
      },
      destinations: [
        NavigationDestination(
          icon: Badge(
            isLabelVisible: unpaid > 0,
            label: Text('$unpaid'),
            child: const Icon(Icons.calendar_month_outlined),
          ),
          selectedIcon: Badge(
            isLabelVisible: unpaid > 0,
            label: Text('$unpaid'),
            child: const Icon(Icons.calendar_month),
          ),
          label: 'Çizelge',
        ),
        NavigationDestination(
          icon: Badge(
            isLabelVisible: debtors > 0,
            label: Text('$debtors'),
            child: const Icon(Icons.people_outline),
          ),
          selectedIcon: Badge(
            isLabelVisible: debtors > 0,
            label: Text('$debtors'),
            child: const Icon(Icons.people),
          ),
          label: 'Kişiler',
        ),
        const NavigationDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: Icon(Icons.account_balance_wallet),
          label: 'Kasa',
        ),
        const NavigationDestination(
          icon: Icon(Icons.bar_chart_outlined),
          selectedIcon: Icon(Icons.bar_chart),
          label: 'Rapor',
        ),
      ],
    );

    return switch (_index) {
      0 => ScheduleScreen(bottomBar: bar),
      1 => PeopleScreen(bottomBar: bar),
      2 => CashScreen(bottomBar: bar),
      _ => ReportsScreen(bottomBar: bar),
    };
  }
}
