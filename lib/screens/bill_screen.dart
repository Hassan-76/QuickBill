import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../utils/number_input.dart';
import '../models/order_options.dart';
import '../models/receipt.dart';
import '../providers/cart_provider.dart';
import '../providers/kitchen_provider.dart';
import '../providers/pairing_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/receipt_provider.dart';
import '../providers/settings_provider.dart';
import '../services/database_helper.dart';
import '../services/stock_policy.dart';
import '../license_service.dart';
import '../utils/restaurant_theme.dart';
import '../widgets/order_type_selector.dart';
import 'receipt_screen.dart';

class BillScreen extends StatefulWidget {
  const BillScreen({super.key, required this.restaurantName});
  final String restaurantName;

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  final _taxController = TextEditingController();
  final _serviceController = TextEditingController();
  final _discountController = TextEditingController();
  final _customerNameController = TextEditingController();
  final _customerContactController = TextEditingController();
  final _customerAddressController = TextEditingController();
  Timer? _debounce;
  // Blocks double-taps from saving the same order twice.
  bool _isPlacingOrder = false;
  late final CartProvider _cart;
  // The last address filled in from an earlier order, so a corrected phone
  // number can replace it but never an address the cashier typed.
  String? _autofilledAddress;

  @override
  void initState() {
    super.initState();
    final cart = _cart = context.read<CartProvider>();
    _taxController.text = _rateText(cart.taxRate);
    _serviceController.text = _rateText(cart.serviceChargeRate);
    if (cart.enteredDiscount > 0) {
      _discountController.text = cart.enteredDiscount.toStringAsFixed(2);
    }
    _customerNameController.text = cart.customerName;
    _customerContactController.text = cart.customerContact;
    _customerAddressController.text = cart.customerAddress;
    cart.addListener(_syncFromCart);
  }

  /// Keeps the fields showing exactly what the order holds, for example when
  /// the cart is cleared from the order panel or after checkout. Typing goes
  /// to the cart first, so this never changes a field being edited.
  void _syncFromCart() {
    void sync(TextEditingController c, String value) {
      if (c.text != value) c.text = value;
    }

    sync(_customerNameController, _cart.customerName);
    sync(_customerContactController, _cart.customerContact);
    sync(_customerAddressController, _cart.customerAddress);
    void syncNumber(TextEditingController c, double value, String shown) {
      if ((double.tryParse(c.text) ?? 0) != value) c.text = shown;
    }

    syncNumber(_taxController, _cart.taxRate, _rateText(_cart.taxRate));
    syncNumber(_serviceController, _cart.serviceChargeRate,
        _rateText(_cart.serviceChargeRate));
    final discount = _cart.enteredDiscount;
    syncNumber(_discountController, discount,
        discount == 0 ? '' : discount.toStringAsFixed(2));
  }

  static String _rateText(double rate) => rate == 0 ? '0' : rate.toString();

  /// Fills the delivery address from the customer's last order.
  Future<void> _autofillAddress(String contact) async {
    final address = await DatabaseHelper.instance.getAddressForContact(contact);
    // Only delivery orders use an address, and the number may have changed
    // while this was loading.
    if (!mounted ||
        _cart.orderType != OrderType.delivery ||
        _cart.customerContact != contact) {
      return;
    }
    final current = _cart.customerAddress;
    if (current.trim().isNotEmpty && current != _autofilledAddress) return;
    final found = address ?? '';
    _autofilledAddress = found.isEmpty ? null : found;
    if (found == current) return;
    _cart.setCustomerAddress(found);
    if (found.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Address autofilled for $contact'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  void dispose() {
    _cart.removeListener(_syncFromCart);
    _taxController.dispose();
    _serviceController.dispose();
    _discountController.dispose();
    _customerNameController.dispose();
    _customerContactController.dispose();
    _customerAddressController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isWide = MediaQuery.of(context).size.width >= 900;
    final currencySymbol = context.watch<SettingsProvider>().currencySymbol;

    return Consumer<CartProvider>(
      builder: (context, cart, child) {
        Widget content = SingleChildScrollView(
          padding: EdgeInsets.all(isWide ? 32 : 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isWide)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        'Finalize Bill',
                        style: GoogleFonts.outfit(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),

                  // Rates Card
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Charges',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _taxController,
                                  inputFormatters: [NumberInputFormatter.percent()],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: 'Tax Rate (%)',
                                    border: const OutlineInputBorder(),
                                    suffixText: '%',
                                    labelStyle: GoogleFonts.inter(fontSize: 13),
                                  ),
                                  style: GoogleFonts.inter(fontSize: 15),
                                  onChanged: (val) {
                                    cart.setTaxRate(
                                      double.tryParse(val) ?? 0.0,
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: TextField(
                                  controller: _serviceController,
                                  inputFormatters: [NumberInputFormatter.percent()],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: 'Service Charge (%)',
                                    border: const OutlineInputBorder(),
                                    suffixText: '%',
                                    labelStyle: GoogleFonts.inter(fontSize: 13),
                                  ),
                                  style: GoogleFonts.inter(fontSize: 15),
                                  onChanged: (val) {
                                    cart.setServiceChargeRate(
                                      double.tryParse(val) ?? 0.0,
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _discountController,
                            inputFormatters: [NumberInputFormatter.money()],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Flat Discount ($currencySymbol)',
                              border: const OutlineInputBorder(),
                              prefixText: '$currencySymbol ',
                              labelStyle: GoogleFonts.inter(fontSize: 13),
                            ),
                            style: GoogleFonts.inter(fontSize: 15),
                            onChanged: (val) {
                              cart.setDiscountAmount(
                                double.tryParse(val) ?? 0.0,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Customer details card
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Order Details',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const OrderTypeSelector(),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _customerNameController,
                            decoration: InputDecoration(
                              labelText: 'Customer Name',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.person_outline),
                              labelStyle: GoogleFonts.inter(fontSize: 13),
                            ),
                            style: GoogleFonts.inter(fontSize: 15),
                            onChanged: (val) => cart.setCustomerName(val),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _customerContactController,
                            decoration: InputDecoration(
                              labelText: 'Contact (Phone / Email)',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.alternate_email),
                              labelStyle: GoogleFonts.inter(fontSize: 13),
                            ),
                            style: GoogleFonts.inter(fontSize: 15),
                            onChanged: (val) {
                              cart.setCustomerContact(val);
                              _debounce?.cancel();
                              _debounce = Timer(
                                const Duration(milliseconds: 500),
                                () => _autofillAddress(val),
                              );
                            },
                          ),
                          if (cart.orderType == OrderType.delivery) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _customerAddressController,
                              decoration: InputDecoration(
                                labelText: 'Delivery Address',
                                border: const OutlineInputBorder(),
                                prefixIcon: const Icon(
                                  Icons.location_on_outlined,
                                ),
                                labelStyle: GoogleFonts.inter(fontSize: 13),
                              ),
                              style: GoogleFonts.inter(fontSize: 15),
                              maxLines: 2,
                              onChanged: (val) => cart.setCustomerAddress(val),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Payment method
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Payment Method',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<String>(
                              segments: const [
                                ButtonSegment<String>(
                                  value: PaymentMethod.cash,
                                  label: Text(PaymentMethod.cash),
                                  icon: Icon(Icons.money),
                                ),
                                ButtonSegment<String>(
                                  value: PaymentMethod.card,
                                  label: Text(PaymentMethod.card),
                                  icon: Icon(Icons.credit_card),
                                ),
                                ButtonSegment<String>(
                                  value: PaymentMethod.online,
                                  label: Text('Online'),
                                  tooltip: 'JazzCash, Easypaisa, Raast or bank transfer',
                                  icon: Icon(Icons.phone_android),
                                ),
                              ],
                              selected: {cart.paymentMethod},
                              onSelectionChanged: (Set<String> newSelection) {
                                cart.setPaymentMethod(newSelection.first);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Summary card
                  Card(
                    elevation: 3,
                    shadowColor: Colors.black.withValues(alpha: 0.25),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: cs.primary.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            cs.surfaceContainerHigh,
                            cs.surfaceContainerLow,
                          ],
                        ),
                      ),
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        children: [
                          _buildRow('Subtotal', cart.subtotal, currencySymbol),
                          if (cart.taxRate > 0)
                            _buildRow(
                              'Tax (${cart.taxRate}%)',
                              cart.taxAmount,
                              currencySymbol,
                            ),
                          if (cart.serviceChargeRate > 0)
                            _buildRow(
                              'Service (${cart.serviceChargeRate}%)',
                              cart.serviceChargeAmount,
                              currencySymbol,
                            ),
                          if (cart.discountAmount > 0)
                            _buildRow(
                              'Discount',
                              -cart.discountAmount,
                              currencySymbol,
                              color: Colors.green.shade700,
                            ),
                          Divider(
                            height: 24,
                            color: cs.outlineVariant.withValues(alpha: 0.6),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'GRAND TOTAL',
                                style: GoogleFonts.outfit(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '$currencySymbol${cart.grandTotal.toStringAsFixed(2)}',
                                style: GoogleFonts.outfit(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: cs.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: RestaurantTheme.buttonGradient,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: cs.primary.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: _isPlacingOrder || cart.items.isEmpty
                          ? null
                          : () async {
                              // Capture providers before the async gap
                              final receiptProvider = context
                                  .read<ReceiptProvider>();
                              final inventoryProvider = context
                                  .read<InventoryProvider>();

                              // Dine-in orders need a table
                              if (cart.needsTable) {
                                ScaffoldMessenger.of(context)
                                  ..clearSnackBars()
                                  ..showSnackBar(
                                    SnackBar(
                                      content: const Text(
                                        'Pick a table for this dine-in order.',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      backgroundColor: Colors.red.shade800,
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                return;
                              }

                              // Stock never blocks a sale (ADR-002). Warn, then carry on.
                              final stockWarning = stockWarningText(stockShortfalls(
                                  cart.items, inventoryProvider.getItemByMenuItemId,
                                  dealParts: context.read<KitchenProvider>().dealFor));
                              if (stockWarning != null) {
                                ScaffoldMessenger.of(context)
                                  ..clearSnackBars()
                                  ..showSnackBar(
                                    SnackBar(
                                      content: Text(stockWarning),
                                      backgroundColor: Colors.amber.shade900,
                                      behavior: SnackBarBehavior.floating,
                                      duration: const Duration(seconds: 4),
                                    ),
                                  );
                              }

                              setState(() => _isPlacingOrder = true);
                              cart.beginCheckout();
                              Receipt receipt;
                              try {
                                // Extra license check point #2 — before saving a bill
                                final licStatus = await LicenseService()
                                    .checkSavedLicense();
                                if (!licStatus.isValid) {
                                  if (!context.mounted) return;
                                  Navigator.of(
                                    context,
                                  ).pushReplacementNamed('/activate');
                                  return;
                                }
                                // One transaction: order, order lines, dish
                                // stock and ingredient stock (ADR-006).
                                try {
                                  receipt = await receiptProvider.placeOrder(
                                    cart.generateReceipt(),
                                  );
                                } catch (e) {
                                  // The transaction rolled back: no order, no
                                  // stock change. Keep the cart so the cashier
                                  // can try again.
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                      ..clearSnackBars()
                                      ..showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Bill NOT saved, stock unchanged. '
                                            'Please try again. ($e)',
                                          ),
                                          backgroundColor: Colors.red.shade700,
                                          behavior: SnackBarBehavior.floating,
                                          duration: const Duration(seconds: 8),
                                        ),
                                      );
                                  }
                                  return;
                                }
                                // Empty the cart so going back can't re-submit it.
                                cart.endCheckout(saved: true);
                                // The bill is saved. A failed screen refresh
                                // must not hide that from the cashier.
                                try {
                                  await inventoryProvider.loadInventory();
                                  if (context.mounted) {
                                    await context.read<KitchenProvider>().reload();
                                    if (context.mounted) context.read<PairingProvider>().refreshIfStale();
                                  }
                                } catch (e) {
                                  debugPrint('Refresh after checkout failed: $e');
                                }
                              } finally {
                                // Does nothing if the bill was saved.
                                cart.endCheckout(saved: false);
                                if (mounted) {
                                  setState(() => _isPlacingOrder = false);
                                }
                              }
                              if (!context.mounted) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReceiptScreen(
                                    receipt: receipt,
                                    restaurantName: widget.restaurantName,
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.receipt_long, size: 22),
                      label: Text(
                        'Generate & Print Receipt',
                        style: GoogleFonts.outfit(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        // On narrow screens, wrap in Scaffold
        if (!isWide) {
          return Scaffold(
            appBar: AppBar(
              title: Text('Finalize Bill', style: GoogleFonts.outfit()),
            ),
            body: content,
          );
        }

        return content;
      },
    );
  }

  Widget _buildRow(
    String label,
    double amount,
    String currencySymbol, {
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.inter(fontSize: 15)),
          Text(
            '$currencySymbol${amount.toStringAsFixed(2)}',
            style: GoogleFonts.inter(fontSize: 15, color: color),
          ),
        ],
      ),
    );
  }
}
