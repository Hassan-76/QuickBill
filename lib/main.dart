import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'providers/cart_provider.dart';
import 'providers/inventory_provider.dart';
import 'providers/menu_provider.dart';
import 'providers/receipt_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/app_shell.dart';
import 'activation_screen.dart';
import 'license_service.dart';
import 'services/database_helper.dart';
import 'utils/fragrance_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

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
    // Haute Parfumerie: Rose Gold & Velvet Noir
    const seedColor = FragranceTheme.roseGold;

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
          surface: FragranceTheme.alabasterBg,
          surfaceContainerLow: const Color(0xFFF4ECE9),
          surfaceContainer: Colors.white,
          primary: const Color(0xFFB85942),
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
              color: const Color(0xFF261D1F)),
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
              fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF261D1F)),
          unselectedLabelTextStyle: GoogleFonts.inter(
              fontSize: 11, color: const Color(0x99261D1F)),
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
          surface: FragranceTheme.velvetBg,
          surfaceContainerLowest: const Color(0xFF0F0D0E),
          surfaceContainerLow: FragranceTheme.velvetCard,
          surfaceContainer: FragranceTheme.velvetCardHigh,
          surfaceContainerHigh: FragranceTheme.velvetCardHighest,
          primary: FragranceTheme.roseGold,
          primaryContainer: const Color(0xFF3E2725),
          onPrimaryContainer: FragranceTheme.champagne,
          outline: FragranceTheme.velvetBorder,
          outlineVariant: FragranceTheme.velvetBorderSubtle,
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
              color: FragranceTheme.champagne),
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
