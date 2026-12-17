import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/cart_item_tile.dart';
import 'bill_screen.dart';

class CartScreen extends StatefulWidget {
  final String restaurantName;

  const CartScreen({super.key, this.restaurantName = 'QuickBill'});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final TextEditingController _tableController = TextEditingController();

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

    return Scaffold(
      appBar: AppBar(
        title: Text('Current Order', style: GoogleFonts.outfit()),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep),
            onPressed: () {
              context.read<CartProvider>().clearCart();
              Navigator.pop(context);
            },
          )
        ],
      ),
      body: Consumer<CartProvider>(
        builder: (context, cart, child) {
          if (cart.items.isEmpty) {
            return Center(
                child: Text('Your order is empty',
                    style: GoogleFonts.inter(color: cs.onSurfaceVariant)));
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: TextField(
                  controller: _tableController,
                  decoration: const InputDecoration(
                    labelText: 'Order # (Optional)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.tag),
                  ),
                  onChanged: (val) => cart.setTableNumber(val),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: cart.items.length,
                  itemBuilder: (context, index) {
                    return CartItemTile(item: cart.items[index]);
                  },
                ),
              ),
              Container(
                padding: const EdgeInsets.all(24.0),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Subtotal:',
                              style: GoogleFonts.inter(
                                  fontSize: 18, fontWeight: FontWeight.w700)),
                          Text('$currencySymbol${cart.subtotal.toStringAsFixed(2)}',
                              style: GoogleFonts.inter(
                                  fontSize: 18, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () {
                            final invProvider =
                                context.read<InventoryProvider>();
                            for (final item in cart.items) {
                              final inv = invProvider
                                  .getItemByMenuItemId(item.menuItem.id);
                              final isTracked = inv != null && inv.trackStock;
                              if (!isTracked) {
                                ScaffoldMessenger.of(context).clearSnackBars();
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
                                ScaffoldMessenger.of(context).clearSnackBars();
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
                                ScaffoldMessenger.of(context).clearSnackBars();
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
                            Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => BillScreen(
                                        restaurantName: widget.restaurantName)));
                          },
                          icon: const Icon(Icons.receipt_long),
                          label: Text('Proceed to Bill',
                              style: GoogleFonts.outfit(fontSize: 18)),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      )
                    ],
                  ),
                ),
              )
            ],
          );
        },
      ),
    );
  }
}
