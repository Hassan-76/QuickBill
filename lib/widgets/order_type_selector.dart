import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/order_options.dart';
import '../providers/cart_provider.dart';
import '../providers/settings_provider.dart';

/// Dine-in / Takeaway / Delivery selector, plus a table picker for dine-in.
///
/// Used in the order panel (wide layout), the cart screen (narrow layout) and
/// the bill screen. All three read and write the same CartProvider state.
class OrderTypeSelector extends StatelessWidget {
  const OrderTypeSelector({super.key, this.compact = false});

  /// Smaller segments and chips for the side panel.
  final bool compact;

  static const _icons = {
    OrderType.dineIn: Icons.table_restaurant,
    OrderType.takeaway: Icons.takeout_dining,
    OrderType.delivery: Icons.delivery_dining,
  };

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final tableCount = context.watch<SettingsProvider>().tableCount;
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            key: const Key('orderTypeSelector'),
            showSelectedIcon: false,
            style: compact
                ? const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 2)),
                  )
                : null,
            segments: [
              for (final type in OrderType.all)
                ButtonSegment<String>(
                  value: type,
                  // One line always: shrink the text rather than wrap it
                  // ("Takeaway" wrapped in the narrow order panel).
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(type,
                        maxLines: 1,
                        softWrap: false,
                        style: GoogleFonts.inter(fontSize: compact ? 12 : 14)),
                  ),
                  icon: Icon(_icons[type], size: compact ? 14 : 20),
                ),
            ],
            selected: {
              OrderType.all.contains(cart.orderType)
                  ? cart.orderType
                  : OrderType.takeaway,
            },
            onSelectionChanged: (s) => cart.setOrderType(s.first),
          ),
        ),
        if (cart.orderType == OrderType.dineIn) ...[
          SizedBox(height: compact ? 8 : 12),
          Row(
            children: [
              Icon(Icons.table_restaurant,
                  size: 16,
                  color: cart.needsTable ? cs.error : cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                cart.needsTable
                    ? 'Pick a table'
                    : 'Table ${cart.tableNumber}',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cart.needsTable ? cs.error : cs.onSurface,
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          ConstrainedBox(
            // Keep the panel usable when there are many tables.
            constraints: BoxConstraints(maxHeight: compact ? 96 : 160),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var t = 1; t <= tableCount; t++)
                    ChoiceChip(
                      key: Key('table_$t'),
                      label: Text('$t',
                          style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      visualDensity: VisualDensity.compact,
                      showCheckmark: false,
                      selected: cart.tableNumber == '$t',
                      onSelected: (_) => cart.setTableNumber('$t'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
