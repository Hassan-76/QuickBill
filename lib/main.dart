import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'providers/cart_provider.dart';
import 'providers/inventory_provider.dart';
import 'providers/kitchen_provider.dart';
import 'providers/menu_provider.dart';
import 'providers/receipt_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/app_shell.dart';
import 'activation_screen.dart';
import 'license_service.dart';
import 'services/database_helper.dart';
import 'utils/restaurant_theme.dart';
import 'providers/pairing_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fonts ship inside the app (assets/google_fonts). Never fetch them: the
  // till must look and work the same with no internet.
  GoogleFonts.config.allowRuntimeFetching = false;
  _registerFontLicenses();

  // Keep the orders database in the app-support folder, not the working dir.
  await DatabaseHelper.useAppSupportStorage();

  // Check license at startup
  final licenseService = LicenseService();
  final licenseStatus = await licenseService.checkSavedLicense();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => MenuProvider()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => ReceiptProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => InventoryProvider()),
        ChangeNotifierProvider(create: (_) => KitchenProvider()),
        ChangeNotifierProvider(create: (_) => PairingProvider()),
      ],
      child: QuickBillApp(initialLicenseStatus: licenseStatus),
    ),
  );
}

class QuickBillApp extends StatelessWidget {
  const QuickBillApp({super.key, required this.initialLicenseStatus});
  final LicenseStatus initialLicenseStatus;

  @override
  Widget build(BuildContext context) {
    // Restaurant palette: chilli red & saffron (see utils/restaurant_theme.dart)
    const seedColor = RestaurantTheme.brand;

    final settings = context.watch<SettingsProvider>();

    return MaterialApp(
      title: 'QuickBill',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.light,
          surface: RestaurantTheme.lightBg,
          surfaceContainerLow: const Color(0xFFF6EEE4),
          surfaceContainer: Colors.white,
          primary: RestaurantTheme.brandDark,
        ),
        textTheme: GoogleFonts.interTextTheme().copyWith(
          headlineLarge: GoogleFonts.outfit(fontWeight: FontWeight.w700),
          headlineMedium: GoogleFonts.outfit(fontWeight: FontWeight.w700),
          headlineSmall: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          titleLarge: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          titleMedium: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          bodyLarge: GoogleFonts.inter(),
          bodyMedium: GoogleFonts.inter(),
          labelLarge: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        appBarTheme: AppBarTheme(
          centerTitle: false,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: RestaurantTheme.ink),
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shadowColor: Colors.black.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(6),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          isDense: true,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
        ),
        navigationRailTheme: NavigationRailThemeData(
          labelType: NavigationRailLabelType.all,
          selectedLabelTextStyle: GoogleFonts.inter(
              fontSize: 11, fontWeight: FontWeight.w600, color: RestaurantTheme.ink),
          unselectedLabelTextStyle: GoogleFonts.inter(
              fontSize: 11, color: RestaurantTheme.ink.withValues(alpha: 0.6)),
        ),
        navigationBarTheme: NavigationBarThemeData(
          labelTextStyle: WidgetStatePropertyAll(
              GoogleFonts.inter(fontSize: 11)),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
          surface: RestaurantTheme.darkBg,
          surfaceContainerLowest: const Color(0xFF0E0C0B),
          surfaceContainerLow: RestaurantTheme.darkCard,
          surfaceContainer: RestaurantTheme.darkCardHigh,
          surfaceContainerHigh: RestaurantTheme.darkCardHighest,
          primary: RestaurantTheme.brand,
          primaryContainer: const Color(0xFF4A2414),
          onPrimaryContainer: RestaurantTheme.saffron,
          outline: RestaurantTheme.darkBorder,
          outlineVariant: RestaurantTheme.darkBorderSubtle,
        ),
        textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme).copyWith(
          headlineLarge: GoogleFonts.outfit(fontWeight: FontWeight.w700),
          headlineMedium: GoogleFonts.outfit(fontWeight: FontWeight.w700),
          headlineSmall: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          titleLarge: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          titleMedium: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          bodyLarge: GoogleFonts.inter(),
          bodyMedium: GoogleFonts.inter(),
          labelLarge: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        appBarTheme: AppBarTheme(
          centerTitle: false,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: RestaurantTheme.saffron),
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shadowColor: Colors.black.withValues(alpha: 0.2),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(6),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          isDense: true,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
        ),
        navigationRailTheme: NavigationRailThemeData(
          labelType: NavigationRailLabelType.all,
          selectedLabelTextStyle: GoogleFonts.inter(
              fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFFF5F5F5)),
          unselectedLabelTextStyle: GoogleFonts.inter(
              fontSize: 11, color: const Color(0x99F5F5F5)),
        ),
        navigationBarTheme: NavigationBarThemeData(
          labelTextStyle: WidgetStatePropertyAll(
              GoogleFonts.inter(fontSize: 11)),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
        ),
      ),
      // Named routes so activation screen can push-replace to /home
      initialRoute: initialLicenseStatus.isValid ? '/home' : '/activate',
      routes: {
        '/home': (context) {
          // Prefer route argument if navigating from activation screen,
          // otherwise fall back to the startup status.
          final restaurantName =
              (ModalRoute.of(context)?.settings.arguments as String?) ??
                  initialLicenseStatus.restaurantName ??
                  'QuickBill';
          return AppShell(restaurantName: restaurantName);
        },
        '/activate': (context) => ActivationScreen(
              machineCode: initialLicenseStatus.machineCode,
            ),
      },
    );
  }
}

/// Adds the bundled fonts' SIL Open Font Licences to Flutter's licence page.
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final family in const ['Inter', 'Outfit', 'RobotoMono']) {
      final text =
          await rootBundle.loadString('assets/google_fonts/OFL-$family.txt');
      yield LicenseEntryWithLineBreaks([family], text);
    }
  });
}
