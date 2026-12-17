import 'package:flutter/foundation.dart';
import '../ai/pairings.dart';

/// Keeps the "often ordered with" counts in memory for the counter.
/// Recounted at start-up and, at most every 30 minutes, after a sale.
class PairingProvider extends ChangeNotifier {
  PairingProvider({bool autoLoad = true}) {
    if (autoLoad) refresh();
  }

  PairingModel _model = PairingModel.empty;
  DateTime? _loadedAt;
  bool _loading = false;

  PairingModel get model => _model;

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      _model = await PairingModel.load();
      _loadedAt = DateTime.now();
      notifyListeners();
    } catch (e) {
      debugPrint('Pairing counts not loaded: $e');
    } finally {
      _loading = false;
    }
  }

  Future<void> refreshIfStale({Duration maxAge = const Duration(minutes: 30)}) async {
    final at = _loadedAt;
    if (at == null || DateTime.now().difference(at) > maxAge) await refresh();
  }
}
