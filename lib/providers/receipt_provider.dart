import 'package:flutter/material.dart';
import '../models/receipt.dart';
import '../services/database_helper.dart';
import '../services/order_service.dart';

class ReceiptProvider with ChangeNotifier {
  List<Receipt> _receipts = [];
  Map<String, dynamic> _todaySummary = {'count': 0, 'revenue': 0.0};
  
  // Tracks the currently viewed date in History Screen (defaults to today)
  DateTime _viewingDate = DateTime.now();

  bool _isSearching = false;
  List<Receipt> _searchResults = [];

  List<Receipt> get receipts => _receipts;
  Map<String, dynamic> get todaySummary => _todaySummary;
  DateTime get viewingDate => _viewingDate;
  bool get isSearching => _isSearching;
  List<Receipt> get searchResults => _searchResults;

  ReceiptProvider() {
    loadReceiptsForDate(DateTime.now());
  }

  Future<void> loadReceiptsForDate(DateTime date) async {
    _viewingDate = date;
    _receipts = await DatabaseHelper.instance.getReceiptsForDate(date);
    _todaySummary = await DatabaseHelper.instance.getDailySummary(date);
    notifyListeners();
  }

  Future<void> addReceipt(Receipt receipt) async {
    await DatabaseHelper.instance.addReceipt(receipt);
    
    // If we are currently viewing the same day the receipt was added, refresh the list
    if (receipt.dateTime.year == _viewingDate.year &&
        receipt.dateTime.month == _viewingDate.month &&
        receipt.dateTime.day == _viewingDate.day) {
      await loadReceiptsForDate(_viewingDate);
    }
  }

  /// Saves a finished order with its stock deduction in one transaction
  /// (see OrderService) and returns the saved receipt (its ID may differ
  /// if the generated one was already taken).
  Future<Receipt> placeOrder(Receipt receipt) async {
    final saved = await OrderService.placeOrder(receipt);
    if (saved.dateTime.year == _viewingDate.year &&
        saved.dateTime.month == _viewingDate.month &&
        saved.dateTime.day == _viewingDate.day) {
      await loadReceiptsForDate(_viewingDate);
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
