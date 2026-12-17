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
    final settings = context.watch<SettingsProvider>();

    return MaterialApp(
      title: 'QuickBill',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: RestaurantTheme.build(Brightness.light),
      darkTheme: RestaurantTheme.build(Brightness.dark),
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
