import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../providers/menu_provider.dart';
import '../providers/pairing_provider.dart';

/// "Often ordered with" chips under the cart. One tap adds the item.
/// Plain counting on this PC's own orders (ADR-011); hidden when there is
/// nothing confident to suggest.
class PairingSuggestions extends StatelessWidget {
  const PairingSuggestions({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final menu = context.watch<MenuProvider>();
    final model = context.watch<PairingProvider>().model;
    final ids = {for (final i in cart.items) i.menuItem.id};
    final suggestions = model.suggestFor(ids, isSellable: (id) => menu.byId(id) != null);
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;

    return Padding(
      key: const Key('pairingSuggestions'),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Often ordered with',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final s in suggestions)
                if (menu.byId(s.itemId) case final item?)
                  Tooltip(
                    message: '${(s.confidence * 100).round()}% of orders with '
                        '${menu.byId(s.becauseOf)?.name ?? 'this item'} also had ${item.name}',
                    child: ActionChip(
                      key: Key('pair_${item.id}'),
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text(item.name),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => cart.addItem(item),
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}
