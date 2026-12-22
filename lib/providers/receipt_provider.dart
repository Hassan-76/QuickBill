import 'package:flutter/material.dart';
import '../models/receipt.dart';
import '../services/database_helper.dart';
import '../services/order_service.dart';

class ReceiptProvider with ChangeNotifier {
  List<Receipt> _receipts = [];
  Map<String, dynamic> _todaySummary = {'count': 0, 'revenue': 0.0};
  
  // Tracks the currently viewed date in History Screen (defaults to today)
  late DateTime _viewingDate;

  // True while History shows the current day, so it can move on at midnight
  // instead of staying on the day the app was started.
  bool _followsToday = true;
  final DateTime Function() _now;

  bool _isSearching = false;
  List<Receipt> _searchResults = [];

  List<Receipt> get receipts => _receipts;
  Map<String, dynamic> get todaySummary => _todaySummary;
  DateTime get viewingDate => _viewingDate;
  bool get isSearching => _isSearching;
  List<Receipt> get searchResults => _searchResults;

  ReceiptProvider({DateTime Function()? now}) : _now = now ?? DateTime.now {
    _viewingDate = _now();
    // Startup load: an unreadable row must not crash the app; History shows
    // what loads and the error is logged.
    loadReceiptsForDate(_viewingDate).catchError(
      (Object e) => debugPrint('Loading today\'s history failed: $e'),
    );
  }

  Future<void> loadReceiptsForDate(DateTime date) async {
    _viewingDate = date;
    _receipts = await DatabaseHelper.instance.getReceiptsForDate(date);
    _todaySummary = await DatabaseHelper.instance.getDailySummary(date);
    notifyListeners();
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Shows [date]'s orders, leaving any search.
  Future<void> viewDate(DateTime date) async {
    _followsToday = _sameDay(date, _now());
    await search('');
    await loadReceiptsForDate(date);
  }

  /// Called when History opens: its search box starts empty, so an earlier
  /// search is dropped, and "today" moves on if midnight has passed.
  Future<void> openHistory() async {
    await search('');
    final now = _now();
    if (_followsToday && !_sameDay(_viewingDate, now)) {
      await loadReceiptsForDate(now);
    }
  }

  /// Saves a finished order with its stock deduction in one transaction
  /// (see OrderService) and returns the saved receipt (its ID may differ
  /// if the generated one was already taken).
  ///
  /// Only the save itself can throw. Once it has committed, the order is
  /// saved: a history refresh that fails afterwards is logged, never
  /// reported as a failed save (that would invite a duplicate retry).
  Future<Receipt> placeOrder(Receipt receipt) async {
    final saved = await OrderService.placeOrder(receipt);
    if (_sameDay(saved.dateTime, _viewingDate)) {
      try {
        await loadReceiptsForDate(_viewingDate);
      } catch (e) {
        debugPrint('History refresh after saving ${saved.id} failed: $e');
      }
    }
    return saved;
  }

  /// Bumped on every search so a slow, older result can't overwrite a newer
  /// one (or bring results back after the box was cleared).
  int _searchSeq = 0;

  Future<void> search(String query) async {
    final seq = ++_searchSeq;
    if (query.isEmpty) {
      _isSearching = false;
      _searchResults = [];
      notifyListeners();
      return;
    }

    final results = await DatabaseHelper.instance.searchReceipts(query);
    if (seq != _searchSeq) return;
    _isSearching = true;
    _searchResults = results;
    notifyListeners();
  }
}
