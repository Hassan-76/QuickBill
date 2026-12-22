import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/order_options.dart';
import '../models/receipt.dart';
import 'receipt_fonts.dart';

/// The licence holder's name as printed on receipts. Licences issued with a
/// generic "Khata App" suffix have it removed.
String cleanRestaurantName(String name) =>
    name.replaceAll(RegExp(r'\s*khata\s*app', caseSensitive: false), '').trim();

/// Generates the plain-text receipt data for the QR code.
/// This is the same data used on the in-app receipt screen.
String generateReceiptQrData(Receipt receipt, String currencySymbol, {String restaurantName = 'QUICKBILL RESTAURANT'}) {
  final buffer = StringBuffer();
  final cleanName = cleanRestaurantName(restaurantName);
  buffer.writeln(cleanName.isNotEmpty ? cleanName.toUpperCase() : 'QUICKBILL RESTAURANT');
  buffer.writeln('Receipt #: ${receipt.id}');
  buffer.writeln(
      'Date: ${DateFormat('yyyy-MM-dd HH:mm').format(receipt.dateTime)}');
  buffer.writeln('Type: ${receipt.orderType}');
  final table = tableLabel(receipt.orderType, receipt.tableNumber);
  if (table != null) buffer.writeln(table);
  buffer.writeln('Payment: ${receipt.paymentMethod}');
  if (receipt.customerName.isNotEmpty) {
    buffer.writeln('Customer: ${receipt.customerName}');
  }
  if (receipt.customerContact.isNotEmpty) {
    buffer.writeln('Contact: ${receipt.customerContact}');
  }
  if (receipt.customerAddress.isNotEmpty) {
    buffer.writeln('Address: ${receipt.customerAddress}');
  }
  buffer.writeln('--------------------------------');
  for (var item in receipt.items) {
    buffer.writeln(
        '${item.menuItem.name} x${item.quantity}  $currencySymbol${item.lineTotal.toStringAsFixed(2)}');
  }
  buffer.writeln('--------------------------------');
  buffer.writeln('Subtotal: $currencySymbol${receipt.subtotal.toStringAsFixed(2)}');
  if (receipt.taxAmount > 0) {
    buffer.writeln(
      'Tax (${receipt.taxRate}%): $currencySymbol${receipt.taxAmount.toStringAsFixed(2)}');
  }
  if (receipt.serviceChargeAmount > 0) {
    buffer.writeln(
      'Service (${receipt.serviceChargeRate}%): $currencySymbol${receipt.serviceChargeAmount.toStringAsFixed(2)}');
  }
  if (receipt.discountAmount > 0) {
    buffer.writeln(
        'Discount: -$currencySymbol${receipt.discountAmount.toStringAsFixed(2)}');
  }
  buffer.writeln('--------------------------------');
  buffer.writeln(
      'GRAND TOTAL: $currencySymbol${receipt.grandTotal.toStringAsFixed(2)}');
  buffer.writeln('================================');
  return buffer.toString();
}

/// Largest QR payload we encode, in UTF-8 bytes. A QR code holds at most
/// about 2,900 bytes, and a dense one is hard to scan off thermal paper.
const int kMaxReceiptQrBytes = 900;

/// The text to put in the receipt's QR code: the full receipt when it fits,
/// otherwise a short summary (receipt number, date, total) so a long order
/// can't make the QR code, and with it printing, fail.
String receiptQrPayload(Receipt receipt, String currencySymbol,
    {String restaurantName = 'QUICKBILL RESTAURANT'}) {
  final full = generateReceiptQrData(receipt, currencySymbol,
      restaurantName: restaurantName);
  if (utf8.encode(full).length <= kMaxReceiptQrBytes) return full;
  final cleanName = cleanRestaurantName(restaurantName);
  final name = cleanName.isNotEmpty ? cleanName.toUpperCase() : 'QUICKBILL RESTAURANT';
  final short = StringBuffer()
    ..writeln(name.length > 60 ? name.substring(0, 60) : name)
    ..writeln('Receipt #: ${receipt.id}')
    ..writeln('Date: ${DateFormat('yyyy-MM-dd HH:mm').format(receipt.dateTime)}')
    ..writeln('Items: ${receipt.items.fold<int>(0, (s, i) => s + i.quantity)}')
    ..writeln(
        'GRAND TOTAL: $currencySymbol${receipt.grandTotal.toStringAsFixed(2)}');
  return short.toString();
}

/// Builds a thermal-receipt-sized PDF for the given receipt.
///
/// [paperWidthMm] should be 80 (standard) or 58 (narrow).
/// The page is exactly as tall as its content. Its height is only known once
/// the document is saved; use [renderReceipt] to get both.
Future<pw.Document> buildReceiptPdf(Receipt receipt, int paperWidthMm, String currencySymbol, {bool showQrCode = true, String restaurantName = 'QUICKBILL RESTAURANT'}) async {
  final pdf = pw.Document();
  final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(receipt.dateTime);
  final cleanName = cleanRestaurantName(restaurantName);
  final displayTitle = cleanName.isNotEmpty ? cleanName.toUpperCase() : 'QUICKBILL RESTAURANT';
  final qrData = receiptQrPayload(receipt, currencySymbol, restaurantName: displayTitle);

  // Thermal paper dimensions
  final double paperWidthPt = paperWidthMm * PdfPageFormat.mm;
  final double marginPt = 3 * PdfPageFormat.mm; // Near-zero margins

  // Adapt sizes for paper width
  final bool isNarrow = paperWidthMm <= 58;
  final double titleSize = isNarrow ? 12 : 14;
  final double bodySize = isNarrow ? 7 : 8;
  final double totalLabelSize = isNarrow ? 10 : 12;
  final double grandTotalSize = isNarrow ? 12 : 14;
  final double qrSize = isNarrow ? 90 : 120;
  final double qtyColW = isNarrow ? 20 : 25;
  // Item amounts are printed without the currency (the totals below show it)
  // and each column is as wide as its longest amount, so every price stays on
  // one line. Courier letters are all 0.6 of the font size wide.
  double colWidth(double min, Iterable<double> amounts) => amounts.fold(
      min, (w, a) => math.max(w, a.toStringAsFixed(2).length * bodySize * 0.6 + 1));
  final double priceColW =
      colWidth(isNarrow ? 34 : 40, receipt.items.map((i) => i.menuItem.price));
  final double totalColW =
      colWidth(isNarrow ? 38 : 44, receipt.items.map((i) => i.lineTotal));
  final int dashCount = isNarrow ? 36 : 48;

  final printed = [
    displayTitle,
    currencySymbol,
    receipt.customerName,
    receipt.customerContact,
    receipt.customerAddress,
    for (final i in receipt.items) i.menuItem.name,
  ];
  final fallback = await receiptFallbackFonts(printed);
  final fallbackBold = await receiptFallbackFonts(printed, bold: true);

  // Use Courier (monospace) for that authentic thermal-receipt look
  final monoStyle = pw.TextStyle(
    font: pw.Font.courier(),
    fontFallback: fallback,
    fontSize: bodySize,
  );
  final monoBold = pw.TextStyle(
    font: pw.Font.courierBold(),
    fontFallback: fallbackBold,
    fontSize: bodySize,
  );
  final monoSmall = pw.TextStyle(
    font: pw.Font.courier(),
    fontSize: bodySize - 1,
  );

  // Build the content as a column so we can measure it
  final content = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      // Header
      pw.Center(
        child: _anyText(displayTitle, monoBold.copyWith(fontSize: titleSize),
            align: pw.TextAlign.center),
      ),
      pw.SizedBox(height: 2),
      pw.Center(
        child: pw.Text('Powered by PYK',
            style: monoSmall),
      ),
      pw.SizedBox(height: 2),
      pw.Center(
        child: pw.Text('Restaurant & Cafe',
            style: monoSmall),
      ),
      pw.SizedBox(height: 6),
      _dashes(dashCount, bodySize),
      pw.SizedBox(height: 3),

      // Info section
      _infoRow('Receipt #', receipt.id, monoStyle),
      _infoRow('Type', receipt.orderType, monoStyle),
      _infoRow('Date', dateStr, monoStyle),
      if (tableLabel(receipt.orderType, receipt.tableNumber) != null)
        _infoRow('Table', receipt.tableNumber, monoStyle),
      _infoRow('Payment', receipt.paymentMethod, monoStyle),
      if (receipt.customerName.isNotEmpty)
        _infoRow('Customer', receipt.customerName, monoStyle),
      if (receipt.customerContact.isNotEmpty)
        _infoRow('Contact', receipt.customerContact, monoStyle),
      if (receipt.customerAddress.isNotEmpty)
        _infoRow('Address', receipt.customerAddress, monoStyle),
      pw.SizedBox(height: 3),
      _dashes(dashCount, bodySize),
      pw.SizedBox(height: 3),

      // Column headers
      pw.Row(children: [
        pw.Expanded(
          child: pw.Text('Item', style: monoBold),
        ),
        pw.SizedBox(
            width: qtyColW,
            child: pw.Text('Qty',
                style: monoBold, textAlign: pw.TextAlign.center)),
        pw.SizedBox(
            width: priceColW,
            child: pw.Text('Price',
                style: monoBold, textAlign: pw.TextAlign.right)),
        pw.SizedBox(
            width: totalColW,
            child: pw.Text('Total',
                style: monoBold, textAlign: pw.TextAlign.right)),
      ]),
      pw.SizedBox(height: 2),

      // Line items
      ...receipt.items.map((item) {
        // Truncate long names to avoid column overflow
        String name = item.menuItem.name;
        final maxNameLen = isNarrow ? 14 : 18;
        if (name.length > maxNameLen) {
          name = '${name.substring(0, maxNameLen - 3)}...';
        }
        return pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1),
          child: pw.Row(children: [
            pw.Expanded(
              child: _anyText(name, monoStyle, align: pw.TextAlign.left),
            ),
            pw.SizedBox(
                width: qtyColW,
                child: pw.Text('${item.quantity}',
                    style: monoStyle, textAlign: pw.TextAlign.center)),
            pw.SizedBox(
                width: priceColW,
                child: pw.Text(
                    item.menuItem.price.toStringAsFixed(2),
                    style: monoStyle,
                    textAlign: pw.TextAlign.right)),
            pw.SizedBox(
                width: totalColW,
                child: pw.Text(
                    item.lineTotal.toStringAsFixed(2),
                    style: monoStyle,
                    textAlign: pw.TextAlign.right)),
          ]),
        );
      }),
      pw.SizedBox(height: 3),
      _dashes(dashCount, bodySize),
      pw.SizedBox(height: 3),

      // Totals
      _totalRow('Subtotal', receipt.subtotal, totalLabelSize, currencySymbol, fallback),
      if (receipt.taxRate > 0)
        _totalRow('Tax (${receipt.taxRate}%)', receipt.taxAmount,
            totalLabelSize, currencySymbol, fallback),
      if (receipt.serviceChargeRate > 0)
        _totalRow(
            'Service (${receipt.serviceChargeRate}%)',
            receipt.serviceChargeAmount,
            totalLabelSize, currencySymbol, fallback),
      if (receipt.discountAmount > 0)
        _totalRow('Discount', -receipt.discountAmount, totalLabelSize, currencySymbol, fallback),
      pw.SizedBox(height: 3),
      _dashes(dashCount, bodySize),
      pw.SizedBox(height: 4),

      // Grand total
      pw.Row(
        children: [
          pw.Text('GRAND TOTAL',
              style: monoBold.copyWith(fontSize: grandTotalSize)),
          _amount('$currencySymbol${receipt.grandTotal.toStringAsFixed(2)}',
              monoBold.copyWith(fontSize: grandTotalSize)),
        ],
      ),
      pw.SizedBox(height: 8),
      _dashes(dashCount, bodySize),
      pw.SizedBox(height: 8),

      if (showQrCode) ...[
        // QR Code — same data as on-screen QR
        pw.Center(
          child: pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: qrData,
            width: qrSize,
            height: qrSize,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.Text('Scan for digital copy',
              style: monoSmall),
        ),
        pw.SizedBox(height: 6),
        _dashes(dashCount, bodySize),
        pw.SizedBox(height: 4),
      ],

      pw.Center(
        child: pw.Text('Thank you! Please visit again.',
            style: pw.TextStyle(
                font: pw.Font.courier(),
                fontSize: bodySize,
                fontStyle: pw.FontStyle.italic)),
      ),
      pw.SizedBox(height: 6),
    ],
  );

  // An endless page: the pdf package trims it to the content's height.
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat(
        paperWidthPt,
        double.infinity,
        marginLeft: marginPt,
        marginRight: marginPt,
        marginTop: marginPt,
        marginBottom: marginPt,
      ),
      // Never wider than tall: Windows printing would turn such a short
      // receipt sideways.
      build: (pw.Context context) => pw.ConstrainedBox(
        constraints: pw.BoxConstraints(
            minHeight: paperWidthPt - 2 * marginPt + PdfPageFormat.mm),
        child: content,
      ),
    ),
  );

  return pdf;
}

/// A receipt ready to print: the PDF and its real page size. The printer has
/// to be told this size, because it decides how much paper is fed.
Future<({Uint8List bytes, PdfPageFormat format})> renderReceipt(
    Receipt receipt, int paperWidthMm, String currencySymbol,
    {bool showQrCode = true,
    String restaurantName = 'QUICKBILL RESTAURANT'}) async {
  final doc = await buildReceiptPdf(receipt, paperWidthMm, currencySymbol,
      showQrCode: showQrCode, restaurantName: restaurantName);
  final bytes = await doc.save();
  return (
    bytes: bytes,
    format: doc.document.pdfPageList.pages.single.pageFormat,
  );
}

pw.Widget _dashes(int count, double fontSize) {
  return pw.Text(
    '-' * count,
    style: pw.TextStyle(font: pw.Font.courier(), fontSize: fontSize),
    maxLines: 1,
  );
}

/// Text the user typed, in any script.
///
/// Text with Urdu in it is laid out right to left and set entirely in the
/// Urdu-capable font: a fallback font is applied letter by letter, which
/// would print the letters separately instead of joined.
pw.Widget _anyText(String text, pw.TextStyle style,
    {required pw.TextAlign align}) {
  if (!hasUrdu(text)) return pw.Text(text, style: style, textAlign: align);
  final fonts = style.fontFallback;
  return pw.Text(text,
      style: fonts.isEmpty
          ? style
          : pw.TextStyle(font: fonts.first, fontSize: style.fontSize),
      textAlign: align,
      textDirection: pw.TextDirection.rtl);
}

/// An amount at the right edge, made smaller only if it wouldn't fit.
pw.Widget _amount(String text, pw.TextStyle style) => pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.only(left: 6),
        alignment: pw.Alignment.centerRight,
        child: pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          alignment: pw.Alignment.centerRight,
          child: pw.Text(text, style: style, maxLines: 1),
        ),
      ),
    );

pw.Widget _infoRow(String label, String value, pw.TextStyle style) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: style),
        pw.SizedBox(width: 8),
        // Long values (an address) wrap onto as many lines as they need.
        pw.Expanded(child: _anyText(value, style, align: pw.TextAlign.right)),
      ],
    ),
  );
}

pw.Widget _totalRow(String label, double amount, double fontSize, String currencySymbol,
    List<pw.Font> fallback) {
  final style = pw.TextStyle(
      font: pw.Font.courier(), fontFallback: fallback, fontSize: fontSize);
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(
      children: [
        pw.Text(label, style: style),
        _amount('$currencySymbol${amount.toStringAsFixed(2)}', style),
      ],
    ),
  );
}
