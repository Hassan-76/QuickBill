import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/cart_item_tile.dart';
import '../utils/restaurant_theme.dart';

class OrderPanel extends StatefulWidget {
  final VoidCallback onProceedToCheckout;

  const OrderPanel({super.key, required this.onProceedToCheckout});

  @override
  State<OrderPanel> createState() => _OrderPanelState();
}

class _OrderPanelState extends State<OrderPanel> {
  final _tableController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tableController.text = context.read<CartProvider>().tableNumber;
  }

  @override
  void dispose() {
    _tableController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currencySymbol = context.watch<SettingsProvider>().currencySymbol;

    return Consumer<CartProvider>(
      builder: (context, cart, child) {
        return Container(
          width: 340,
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border(left: BorderSide(color: cs.outlineVariant, width: 1)),
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      cs.primaryContainer.withValues(alpha: 0.4),
                      cs.surfaceContainerHigh.withValues(alpha: 0.3),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border(
                      bottom: BorderSide(
                          color: cs.outlineVariant.withValues(alpha: 0.6),
                          width: 1)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        gradient: RestaurantTheme.buttonGradient,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.receipt_long,
                          color: Colors.white, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Current Order',
                          style: GoogleFonts.outfit(
                              fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                    if (cart.items.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => cart.clearCart(),
                        icon: const Icon(Icons.delete_sweep, size: 18),
                        label: const Text('Clear'),
                        style: TextButton.styleFrom(
                          foregroundColor: cs.error,
                          textStyle: const TextStyle(fontSize: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                  ],
                ),
              ),

              // Order number
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  controller: _tableController,
                  decoration: InputDecoration(
                    labelText: 'Order #',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.tag, size: 18),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    labelStyle: GoogleFonts.inter(fontSize: 13),
                  ),
                  style: GoogleFonts.inter(fontSize: 14),
                  onChanged: (val) => cart.setTableNumber(val),
                ),
              ),

              // Items
              Expanded(
                child: cart.items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.shopping_cart_outlined,
                                size: 48,
                                color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
                            const SizedBox(height: 8),
                            Text('No items yet',
                                style: GoogleFonts.inter(
                                    color: cs.onSurfaceVariant, fontSize: 14)),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        itemCount: cart.items.length,
                        separatorBuilder: (context, index) =>
                            Divider(height: 1, color: cs.outlineVariant),
                        itemBuilder: (context, index) {
                          return Dismissible(
                            key: ValueKey(cart.items[index].menuItem.id),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) =>
                                cart.removeItem(cart.items[index].menuItem.id),
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              color: cs.errorContainer,
                              child: Icon(Icons.delete, color: cs.error),
                            ),
                            child: CartItemTile(
                                item: cart.items[index], compact: true),
                          );
                        },
                      ),
              ),

              // Bottom totals + checkout button
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      cs.surfaceContainerHigh,
                      cs.surfaceContainerLow,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  border: Border(
                      top: BorderSide(
                          color: cs.outlineVariant.withValues(alpha: 0.6),
                          width: 1)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Total (${cart.totalItemCount} items)',
                            style: GoogleFonts.inter(
                                color: cs.onSurfaceVariant,
                                fontSize: 13,
                                fontWeight: FontWeight.w500)),
                        Text(
                          '$currencySymbol${cart.subtotal.toStringAsFixed(2)}',
                          style: GoogleFonts.outfit(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      decoration: cart.items.isEmpty
                          ? null
                          : BoxDecoration(
                              gradient: RestaurantTheme.buttonGradient,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      cs.primary.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                      child: ElevatedButton.icon(
                        onPressed: cart.items.isEmpty
                            ? null
                            : () {
                                final invProvider =
                                    context.read<InventoryProvider>();
                                for (final item in cart.items) {
                                  final inv = invProvider
                                      .getItemByMenuItemId(item.menuItem.id);
                                  final isTracked =
                                      inv != null && inv.trackStock;
                                  if (!isTracked) {
                                    ScaffoldMessenger.of(context)
                                        .clearSnackBars();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Cannot proceed: "${item.menuItem.name}" is untracked in inventory.',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600),
                                        ),
                                        backgroundColor: Colors.red.shade800,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                    return;
                                  }
                                  if (inv.currentStock <= 0) {
                                    ScaffoldMessenger.of(context)
                                        .clearSnackBars();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Cannot proceed: "${item.menuItem.name}" is out of stock.',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600),
                                        ),
                                        backgroundColor: Colors.red.shade800,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                    return;
                                  }
                                  if (item.quantity > inv.currentStock) {
                                    ScaffoldMessenger.of(context)
                                        .clearSnackBars();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Cannot proceed: "${item.menuItem.name}" quantity (${item.quantity}) exceeds available stock (${inv.currentStock}).',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600),
                                        ),
                                        backgroundColor: Colors.red.shade800,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                    return;
                                  }
                                }
                                widget.onProceedToCheckout();
                              },
                        icon: const Icon(Icons.point_of_sale, size: 20),
                        label: Text('Proceed to Checkout',
                            style: GoogleFonts.outfit(
                                fontSize: 15,
                                fontWeight: FontWeight.w700)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: cart.items.isEmpty
                              ? null
                              : Colors.transparent,
                          foregroundColor: Colors.white,
                          shadowColor: Colors.transparent,
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
