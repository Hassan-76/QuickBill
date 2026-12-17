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

  int get paperWidthMm => _paperWidthMm;
  String get currencySymbol => _currencySymbol;
  bool get showQrCode => _showQrCode;
  ThemeMode get themeMode => _themeMode;
  int get tableCount => _tableCount;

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
