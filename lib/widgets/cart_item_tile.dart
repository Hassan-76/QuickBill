import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/cart_item.dart';
import '../providers/cart_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/settings_provider.dart';

class CartItemTile extends StatelessWidget {
  final CartItem item;
  final bool compact;

  const CartItemTile({super.key, required this.item, this.compact = false});

  void _handleIncrement(
      BuildContext context, CartProvider cart, bool isTracked, int maxStock) {
    // Stock never blocks a sale (ADR-002): add, then warn if the count is short.
    cart.incrementItem(item.menuItem.id);
    if (isTracked && item.quantity > maxStock) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${item.menuItem.name}: ${item.quantity} in order, stock count shows $maxStock'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.amber.shade900,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.read<CartProvider>();
    final cs = Theme.of(context).colorScheme;
    final currencySymbol = context.watch<SettingsProvider>().currencySymbol;
    final invProvider = context.watch<InventoryProvider>();
    final inv = invProvider.getItemByMenuItemId(item.menuItem.id);

    final isTracked = inv != null && inv.trackStock;
    final maxStock = inv?.currentStock ?? 0;
    // Amber "+" when the order already uses up the stock count (still allowed).
    final atStockLimit = isTracked && item.quantity >= maxStock;

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.menuItem.name,
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(
                      '$currencySymbol${item.menuItem.price.toStringAsFixed(2)} each',
                      style: GoogleFonts.inter(
                          fontSize: 11, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove, size: 16),
                    tooltip: 'One less',
                    onPressed: () => cart.decrementItem(item.menuItem.id),
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    padding: EdgeInsets.zero,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 18),
                    child: Text('${item.quantity}',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    icon: Icon(Icons.add,
                        size: 16,
                        color: atStockLimit ? Colors.amber.shade800 : null),
                    tooltip: 'One more',
                    onPressed: () =>
                        _handleIncrement(context, cart, isTracked, maxStock),
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
            // Grows to fit large totals (e.g. "Rs. 12000.00") instead of
            // wrapping mid-number; the minimum keeps short totals aligned.
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 72),
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  '$currencySymbol${item.lineTotal.toStringAsFixed(2)}',
                  textAlign: TextAlign.right,
                  softWrap: false,
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Full-size for standalone cart screen
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.menuItem.name,
                      style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w600, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(
                      '$currencySymbol${item.menuItem.price.toStringAsFixed(2)} each',
                      style: GoogleFonts.inter(
                          fontSize: 13, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.remove_circle_outline, color: cs.primary),
              onPressed: () => cart.decrementItem(item.menuItem.id),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('${item.quantity}',
                  style: GoogleFonts.inter(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            IconButton(
              icon: Icon(Icons.add_circle_outline,
                  color: atStockLimit ? Colors.amber.shade800 : cs.primary),
              onPressed: () =>
                  _handleIncrement(context, cart, isTracked, maxStock),
            ),
            SizedBox(
              width: 70,
              child: Text(
                '$currencySymbol${item.lineTotal.toStringAsFixed(2)}',
                textAlign: TextAlign.right,
                style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
