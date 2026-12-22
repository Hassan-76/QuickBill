import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../models/order_options.dart';
import '../models/receipt.dart';
import '../providers/cart_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/receipt_pdf.dart';
import '../license_service.dart';

class ReceiptScreen extends StatelessWidget {
  final Receipt receipt;
  final String restaurantName;

  const ReceiptScreen(
      {super.key, required this.receipt, this.restaurantName = 'QuickBill'});

  String get _displayRestaurantName {
    final clean = cleanRestaurantName(restaurantName);
    return clean.isNotEmpty ? clean : 'QuickBill';
  }

  // Use the shared function from receipt_pdf.dart for identical QR data
  String _getReceiptText(String currencySymbol) =>
      generateReceiptQrData(receipt, currencySymbol, restaurantName: _displayRestaurantName);

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsProvider>();
    final paperWidth = settings.paperWidthMm;
    final currencySymbol = settings.currencySymbol;
    final receiptText = _getReceiptText(currencySymbol);
    final dateStr =
        DateFormat('MMM dd, yyyy  h:mm a').format(receipt.dateTime);

    return Scaffold(
      appBar: AppBar(
        title: Text('Receipt', style: GoogleFonts.outfit()),
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                // Receipt card styled like a printed receipt
                Theme(
                  data: ThemeData.light().copyWith(
                    colorScheme: ColorScheme.fromSeed(
                      seedColor: const Color(0xFFC2410C),
                      brightness: Brightness.light,
                    ),
                  ),
                  child: Builder(
                    builder: (context) {
                      final cs = Theme.of(context).colorScheme;
                      return Material(
                        type: MaterialType.transparency,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 28),
                    child: Column(
                      children: [
                        // Header
                        Text(_displayRestaurantName.toUpperCase(),
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: cs.primary,
                                letterSpacing: 3)),
                        Text('POWERED BY PYK',
                            style: GoogleFonts.outfit(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 6,
                                color: Colors.grey.shade600)),
                        const SizedBox(height: 6),
                        Text('Restaurant & Cafe',
                            style: GoogleFonts.inter(
                                fontSize: 10, color: Colors.grey.shade500)),
                        const SizedBox(height: 16),
                        _dashedDivider(),
                        const SizedBox(height: 10),

                        // Info rows
                        _infoRow('Receipt #', receipt.id),
                        _infoRow('Order Type', receipt.orderType),
                        _infoRow('Date', dateStr),
                        if (tableLabel(receipt.orderType, receipt.tableNumber) != null)
                          _infoRow('Table', receipt.tableNumber),
                        _infoRow('Payment', receipt.paymentMethod),
                        if (receipt.customerName.isNotEmpty)
                          _infoRow('Customer', receipt.customerName),
                        if (receipt.customerContact.isNotEmpty)
                          _infoRow('Contact', receipt.customerContact),
                        if (receipt.customerAddress.isNotEmpty)
                          _infoRow('Address', receipt.customerAddress),
                        const SizedBox(height: 10),
                        _dashedDivider(),
                        const SizedBox(height: 10),

                        // Column headers
                        Row(
                          children: [
                            Expanded(
                                flex: 4,
                                child: Text('Item',
                                    style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.grey.shade600))),
                            SizedBox(
                                width: 35,
                                child: Text('Qty',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.grey.shade600))),
                            SizedBox(
                                width: 72,
                                child: Text('Price',
                                    textAlign: TextAlign.right,
                                    style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.grey.shade600))),
                            SizedBox(
                                width: 80,
                                child: Text('Total',
                                    textAlign: TextAlign.right,
                                    style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.grey.shade600))),
                          ],
                        ),
                        const SizedBox(height: 6),

                        // Items
                        ...receipt.items.map((item) => Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                children: [
                                  Expanded(
                                      flex: 4,
                                      child: Text(item.menuItem.name,
                                          style: GoogleFonts.inter(
                                              fontSize: 12))),
                                  SizedBox(
                                      width: 35,
                                      child: Text('${item.quantity}',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.inter(
                                              fontSize: 12))),
                                  SizedBox(
                                      width: 72,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(maxLines: 1, softWrap: false,
                                          '$currencySymbol${item.menuItem.price.toStringAsFixed(2)}',
                                          textAlign: TextAlign.right,
                                          style: GoogleFonts.inter(
                                              fontSize: 12)))),
                                  SizedBox(
                                      width: 80,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(maxLines: 1, softWrap: false,
                                          '$currencySymbol${item.lineTotal.toStringAsFixed(2)}',
                                          textAlign: TextAlign.right,
                                          style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight:
                                                  FontWeight.w600)))),
                                ],
                              ),
                            )),
                        const SizedBox(height: 10),
                        _dashedDivider(),
                        const SizedBox(height: 10),

                        // Totals
                        _totalRow('Subtotal', receipt.subtotal, currencySymbol),
                        if (receipt.taxRate > 0)
                          _totalRow('Tax (${receipt.taxRate}%)',
                              receipt.taxAmount, currencySymbol),
                        if (receipt.serviceChargeRate > 0)
                          _totalRow(
                              'Service (${receipt.serviceChargeRate}%)',
                              receipt.serviceChargeAmount, currencySymbol),
                        if (receipt.discountAmount > 0)
                          _totalRow(
                              'Discount', -receipt.discountAmount, currencySymbol),
                        const SizedBox(height: 8),
                        _dashedDivider(),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Text('GRAND TOTAL',
                                style: GoogleFonts.outfit(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(width: 12),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '$currencySymbol${receipt.grandTotal.toStringAsFixed(2)}',
                                  style: GoogleFonts.inter(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: cs.primary),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // QR Code
                        if (settings.showQrCode) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: QrImageView(
                              data: receiptQrPayload(receipt, currencySymbol,
                                  restaurantName: _displayRestaurantName),
                              version: QrVersions.auto,
                              size: 160.0,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text('Scan for digital copy',
                              style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: Colors.grey.shade500)),
                          const SizedBox(height: 12),
                        ],
                        _dashedDivider(),
                        const SizedBox(height: 8),
                        Text('Thank you! Please visit again.',
                            style: GoogleFonts.inter(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: Colors.grey.shade600)),
                      ],
                    ),
                  ),
                ),
                );
              }),
            ),
            const SizedBox(height: 24),

                // Action buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          // ignore: deprecated_member_use
                          Share.share(receiptText,
                              subject:
                                  'QuickBill Receipt ${receipt.id}');
                        },
                        icon: const Icon(Icons.share, size: 18),
                        label: Text('Share',
                            style: GoogleFonts.inter(fontSize: 14)),
                        style: OutlinedButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final licStatus =
                              await LicenseService().checkSavedLicense();
                          if (!licStatus.isValid) {
                            if (!context.mounted) return;
                            Navigator.of(context)
                                .pushNamedAndRemoveUntil('/activate', (r) => false);
                            return;
                          }
                          try {
                            final doc = await buildReceiptPdf(receipt,
                                paperWidth, currencySymbol,
                                showQrCode: settings.showQrCode,
                                restaurantName: _displayRestaurantName);
                            await Printing.layoutPdf(
                                format: paperWidth == 80
                                    ? PdfPageFormat.roll80
                                    : PdfPageFormat.roll57,
                                onLayout: (_) => doc.save());
                          } catch (e) {
                            // The bill is already saved; only printing failed.
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Could not print (the bill is saved): $e'),
                                backgroundColor: Colors.red.shade700,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.print, size: 18),
                        label: Text('Print',
                            style: GoogleFonts.inter(fontSize: 14)),
                        style: OutlinedButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          context.read<CartProvider>().clearCart();
                          Navigator.popUntil(
                              context, (route) => route.isFirst);
                        },
                        icon: const Icon(Icons.check, size: 18),
                        label: Text('New Order',
                            style: GoogleFonts.inter(fontSize: 14)),
                        style: FilledButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dashedDivider() {
    return Row(
      children: List.generate(
        40,
        (index) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 1),
            height: 1,
            color: index.isEven ? Colors.grey.shade300 : Colors.transparent,
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: GoogleFonts.inter(
                  fontSize: 11, color: Colors.grey.shade600)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: GoogleFonts.inter(
                    fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, double amount, String currencySymbol) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.inter(fontSize: 13)),
          Text('$currencySymbol${amount.toStringAsFixed(2)}',
              style: GoogleFonts.inter(fontSize: 13)),
        ],
      ),
    );
  }
}
