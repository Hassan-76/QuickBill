import '../models/cart_item.dart';
import '../models/inventory_item.dart';

/// The restaurant selling rule (ADR-002): **stock never blocks a sale.**
///
/// Dishes are cooked to order and counters drift during a rush, so a stock
/// count of 0 is a reason to warn the cashier, not to stop the till. Untracked
/// items are normal (not every dish is counted) and never warn.
///
/// Returns one entry per tracked item whose stock can't cover [items], e.g.
/// `Zinger Burger (2 in stock)`. Empty means nothing to warn about.
List<String> stockShortfalls(
  Iterable<CartItem> items,
  InventoryItem? Function(String menuItemId) lookup,
) {
  final shortfalls = <String>[];
  for (final item in items) {
    final inv = lookup(item.menuItem.id);
    if (inv == null || !inv.trackStock) continue;
    if (item.quantity > inv.currentStock) {
      shortfalls.add('${item.menuItem.name} (${inv.currentStock} in stock)');
    }
  }
  return shortfalls;
}

/// A one-line, non-blocking warning for [shortfalls], or null if none.
String? stockWarningText(List<String> shortfalls) {
  if (shortfalls.isEmpty) return null;
  return 'Stock count is low for ${shortfalls.join(', ')}. '
      'Order allowed — restock when you can.';
}
