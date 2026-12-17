import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsProvider with ChangeNotifier {
  // Paper width: 80 or 58 (mm)
  int _paperWidthMm = 80;
  
  // Currency symbol: defaults to 'Rs. ' (PKR)
  String _currencySymbol = 'Rs. ';
  
  // Show QR code on receipts
  bool _showQrCode = true;
  
  // Theme mode
  ThemeMode _themeMode = ThemeMode.system;

  // Number of dine-in tables shown in the table picker (1..kMaxTables)
  static const int kMaxTables = 60;
  int _tableCount = 12;
  String _aiServerUrl = '';

  int get paperWidthMm => _paperWidthMm;
  String get currencySymbol => _currencySymbol;
  bool get showQrCode => _showQrCode;
  ThemeMode get themeMode => _themeMode;
  int get tableCount => _tableCount;

  /// Base URL of the owner's AI server, e.g. https://quickbill-ai.vercel.app.
  /// Empty = the AI assistant is off. Billing never depends on it.
  String get aiServerUrl => _aiServerUrl;
  bool get aiEnabled => _aiServerUrl.isNotEmpty;

  SettingsProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _paperWidthMm = prefs.getInt('paper_width_mm') ?? 80;
    final savedCurrency = prefs.getString('currency_symbol');
    if (savedCurrency == null || savedCurrency == '\$') {
      _currencySymbol = 'Rs. ';
      await prefs.setString('currency_symbol', 'Rs. ');
    } else {
      _currencySymbol = savedCurrency;
    }
    _showQrCode = prefs.getBool('show_qr_code') ?? true;
    _tableCount = (prefs.getInt('table_count') ?? 12).clamp(1, kMaxTables);
    _aiServerUrl = prefs.getString('ai_server_url') ?? '';
    
    final themeIndex = prefs.getInt('theme_mode') ?? 0;
    _themeMode = ThemeMode.values[themeIndex];
    
    notifyListeners();
  }

  Future<void> setPaperWidth(int widthMm) async {
    _paperWidthMm = widthMm;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('paper_width_mm', widthMm);
  }

  Future<void> setCurrencySymbol(String symbol) async {
    _currencySymbol = symbol;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('currency_symbol', symbol);
  }

  Future<void> setShowQrCode(bool show) async {
    _showQrCode = show;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('show_qr_code', show);
  }

  /// Saves the AI server URL. Returns an error message, or null if saved.
  /// Only https is accepted, except http on this computer (for development).
  Future<String?> setAiServerUrl(String url) async {
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isNotEmpty) {
      final uri = Uri.tryParse(clean);
      final local = uri != null &&
          uri.scheme == 'http' &&
          (uri.host == 'localhost' || uri.host == '127.0.0.1');
      if (uri == null || uri.host.isEmpty || (uri.scheme != 'https' && !local)) {
        return 'Use an https:// address (or http://localhost for testing).';
      }
    }
    _aiServerUrl = clean;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ai_server_url', clean);
    return null;
  }

  Future<void> setTableCount(int count) async {
    _tableCount = count.clamp(1, kMaxTables);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('table_count', _tableCount);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode', mode.index);
  }
}
