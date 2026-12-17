import '../models/cart_item.dart';
import '../models/inventory_item.dart';
import '../models/kitchen.dart';
import '../models/menu_item.dart';

/// The restaurant selling rule (ADR-002): **stock never blocks a sale.**
///
/// Dishes are cooked to order and counters drift during a rush, so a stock
/// count of 0 is a reason to warn the cashier, not to stop the till. Untracked
/// items are normal (not every dish is counted) and never warn.
///
/// Returns one entry per tracked item whose stock can't cover [items], e.g.
/// `Zinger Burger (2 in stock)`. Empty means nothing to warn about.
///
/// A deal with contents is checked through its contents, the same way the
/// sale deducts them (see `OrderService.madeItems`), when [dealParts] is given.
List<String> stockShortfalls(
  Iterable<CartItem> items,
  InventoryItem? Function(String menuItemId) lookup, {
  List<DealComponent> Function(String dealId)? dealParts,
}) {
  final needed = <String, int>{};
  final names = <String, String>{};
  void need(String id, int qty, String name) {
    needed[id] = (needed[id] ?? 0) + qty;
    names.putIfAbsent(id, () => name);
  }

  for (final item in items) {
    final m = item.menuItem;
    final parts = m.itemType == MenuItemType.deal && dealParts != null
        ? dealParts(m.id)
        : const <DealComponent>[];
    if (parts.isEmpty) {
      need(m.id, item.quantity, m.name);
    } else {
      for (final p in parts) {
        need(p.menuItemId, p.quantity * item.quantity,
            lookup(p.menuItemId)?.itemName ?? p.menuItemId);
      }
    }
  }

  final shortfalls = <String>[];
  needed.forEach((id, qty) {
    final inv = lookup(id);
    if (inv == null || !inv.trackStock) return;
    if (qty > inv.currentStock) {
      shortfalls.add('${names[id]} (${inv.currentStock} in stock)');
    }
  });
  return shortfalls;
}

/// A one-line, non-blocking warning for [shortfalls], or null if none.
String? stockWarningText(List<String> shortfalls) {
  if (shortfalls.isEmpty) return null;
  return 'Stock count is low for ${shortfalls.join(', ')}. '
      'Order allowed — restock when you can.';
}
