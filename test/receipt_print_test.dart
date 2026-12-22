import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:provider/provider.dart';
import 'package:quickbill/models/cart_item.dart';
import 'package:quickbill/models/menu_item.dart';
import 'package:quickbill/models/receipt.dart';
import 'package:quickbill/providers/cart_provider.dart';
import 'package:quickbill/providers/settings_provider.dart';
import 'package:quickbill/screens/receipt_screen.dart';
import 'package:quickbill/widgets/receipt_fonts.dart';
import 'package:quickbill/widgets/receipt_pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = 'House 12, Street 5, Block C, DHA Phase 6, Lahore Cantt, near the park';

Receipt _receipt({String name = 'Ali', String item = 'Chicken Karahi', int extraLines = 0}) => Receipt(
      id: 'AA11BB22CC',
      dateTime: DateTime(2026, 12, 17, 20),
      tableNumber: 'N/A',
      items: [
        CartItem(menuItem: MenuItem(id: '1', name: item, price: 1250, category: 'D'), quantity: 10),
        CartItem(menuItem: MenuItem(id: '2', name: 'Naan', price: 50, category: 'D'), quantity: 4),
        for (var i = 0; i < extraLines; i++)
          CartItem(menuItem: MenuItem(id: 'x$i', name: 'Dish $i', price: 10, category: 'D')),
      ],
      subtotal: 12700,
      taxRate: 0,
      taxAmount: 0,
      serviceChargeRate: 0,
      serviceChargeAmount: 0,
      discountAmount: 0,
      grandTotal: 12700,
      paymentMethod: 'Cash',
      customerName: name,
      customerContact: '0300',
      customerAddress: _address,
      orderType: 'Delivery',
    );

void main() {
  test('Latin receipts need no extra font; Urdu ones get one', () async {
    expect(await receiptFallbackFonts(['Chicken Karahi', 'Café']), isEmpty);
    expect(await receiptFallbackFonts(['چکن کڑاہی']), hasLength(1));
    expect(hasUrdu('Chicken کڑاہی'), isTrue);
    expect(hasUrdu('Chicken'), isFalse);
  }, skip: !Platform.isWindows);

  // With RECEIPT_OUT set, also writes the PDFs there to look at.
  test('builds 80 mm and 58 mm receipts with Urdu names and a long address', () async {
    // The PDF library prints a line for every letter it has no font for.
    final printed = <String>[];
    await runZoned(() async {
      for (final mm in [80, 58]) {
        final doc = await buildReceiptPdf(
            _receipt(name: 'محمد علی', item: 'چکن کڑاہی “Half”'), mm, 'Rs. ');
        final bytes = await doc.save();
        const out = String.fromEnvironment('RECEIPT_OUT');
        if (out.isNotEmpty) File('$out/receipt$mm.pdf').writeAsBytesSync(bytes);
      }
    }, zoneSpecification: ZoneSpecification(print: (_, _, _, line) => printed.add(line)));
    expect(printed.where((l) => l.contains('Unable to find a font')), isEmpty);
  }, skip: !Platform.isWindows);

  test('the page is as tall as the receipt, and never sideways', () async {
    for (final mm in [80, 58]) {
      final short = await renderReceipt(_receipt(), mm, 'Rs. ', showQrCode: false);
      final normal = await renderReceipt(_receipt(), mm, 'Rs. ');
      final long = await renderReceipt(_receipt(extraLines: 200), mm, 'Rs. ');
      double tall(PdfPageFormat f) => f.height / PdfPageFormat.mm;
      for (final r in [short, normal, long]) {
        expect(r.format.width / PdfPageFormat.mm, closeTo(mm, 0.01));
        expect(r.format.height, greaterThan(r.format.width));
      }
      expect(tall(short.format), lessThan(125));
      expect(tall(normal.format), lessThan(170));
      expect(tall(normal.format), greaterThan(tall(short.format)));
      expect(tall(long.format), greaterThan(600), reason: 'nothing is cut off');
      const out = String.fromEnvironment('RECEIPT_OUT');
      if (out.isNotEmpty) {
        File('$out/fit$mm.pdf').writeAsBytesSync(normal.bytes);
        File('$out/long$mm.pdf').writeAsBytesSync(long.bytes);
      }
    }
  });

  testWidgets('the on-screen receipt shows a long address in full', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ],
      child: MaterialApp(home: ReceiptScreen(receipt: _receipt(), restaurantName: 'Test Cafe')),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.text(_address), findsOneWidget);
  });
}
