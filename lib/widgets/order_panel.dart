import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/cart_item_tile.dart';
import '../widgets/order_type_selector.dart';
import 'pairing_suggestions.dart';
import '../utils/restaurant_theme.dart';

class OrderPanel extends StatefulWidget {
  final VoidCallback onProceedToCheckout;

  const OrderPanel({super.key, required this.onProceedToCheckout, this.showCheckoutButton = true});

  /// Off on the Checkout screen itself, where the button would go nowhere.
  final bool showCheckoutButton;

  @override
  State<OrderPanel> createState() => _OrderPanelState();
}

class _OrderPanelState extends State<OrderPanel> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currencySymbol = context.watch<SettingsProvider>().currencySymbol;

    return Consumer<CartProvider>(
      builder: (context, cart, child) {
        return Container(
          width: 360,
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border(left: BorderSide(color: cs.outlineVariant)),
          ),
          child: Column(
            children: [
              // Header
              Container(
                height: 64,
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: cs.outlineVariant)),
                ),
                child: Row(
                  children: [
                    Text('Current order',
                        style: GoogleFonts.outfit(
                            fontSize: 19, fontWeight: FontWeight.w700)),
                    if (cart.items.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text('${cart.totalItemCount}',
                            style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: cs.onPrimaryContainer)),
                      ),
                    ],
                    const Spacer(),
                    if (cart.items.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => cart.clearCart(),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Clear'),
                        style: TextButton.styleFrom(
                          foregroundColor: cs.error,
                          textStyle: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),

              // Order type and table
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: OrderTypeSelector(compact: true),
              ),

              // Items
              Expanded(
                child: cart.items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHigh,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.shopping_bag_outlined,
                                    size: 32, color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 14),
                              Text('No items yet',
                                  style: GoogleFonts.outfit(
                                      fontSize: 16, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text('Tap a dish on the menu to add it.',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.inter(
                                      color: cs.onSurfaceVariant, fontSize: 13)),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        itemCount: cart.items.length,
                        separatorBuilder: (context, index) =>
                            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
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

              if (cart.items.isNotEmpty) const PairingSuggestions(),

              // Bottom totals + checkout button
              Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  border: Border(top: BorderSide(color: cs.outlineVariant)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text('Subtotal',
                            style: GoogleFonts.inter(
                                color: cs.onSurfaceVariant,
                                fontSize: 13,
                                fontWeight: FontWeight.w500)),
                        const Spacer(),
                        Text(
                          '$currencySymbol${cart.subtotal.toStringAsFixed(2)}',
                          style: GoogleFonts.outfit(
                              fontSize: 22, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Tax, service and discount are added at checkout',
                          style: GoogleFonts.inter(
                              fontSize: 11, color: cs.onSurfaceVariant)),
                    ),
                    if (widget.showCheckoutButton) ...[
                    const SizedBox(height: 14),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: double.infinity,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: cart.items.isEmpty ? null : RestaurantTheme.brandGradient,
                        color: cart.items.isEmpty ? cs.surfaceContainerHigh : null,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          if (cart.items.isNotEmpty)
                            BoxShadow(
                              color: RestaurantTheme.brand.withValues(alpha: 0.45),
                              blurRadius: 20,
                              spreadRadius: -4,
                              offset: const Offset(0, 6),
                            ),
                        ],
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          // Stock never blocks a sale (ADR-002). The bill screen
                          // shows any low-stock warning when the order is placed.
                          onTap: cart.items.isEmpty ? null : widget.onProceedToCheckout,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: Row(
                              children: [
                                Text('Proceed to Checkout',
                                    style: GoogleFonts.outfit(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: cart.items.isEmpty
                                            ? cs.onSurfaceVariant
                                            : Colors.white)),
                                const Spacer(),
                                Icon(Icons.arrow_forward_rounded,
                                    color: cart.items.isEmpty
                                        ? cs.onSurfaceVariant
                                        : Colors.white),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    ],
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
