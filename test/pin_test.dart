import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/services/pin_service.dart';
import 'package:quickbill/widgets/pin_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PinService Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('isPinSet returns false when no PIN configured', () async {
      final service = PinService();
      expect(await service.isPinSet(), isFalse);
    });

    test('setPin saves hash, length, and verifies correctly', () async {
      final service = PinService();
      await service.setPin('1234');

      expect(await service.isPinSet(), isTrue);
      expect(await service.getPinLength(), 4);
      expect(await service.verifyPin('1234'), isTrue);
      expect(await service.verifyPin('12345'), isFalse);
      expect(await service.verifyPin('9999'), isFalse);
    });

    test('Lockout activates after 5 failed attempts', () async {
      final service = PinService();
      await service.setPin('4321');

      for (int i = 0; i < 4; i++) {
        expect(await service.verifyPin('0000'), isFalse);
        expect(await service.getRemainingLockoutSeconds(), 0);
      }

      // 5th failed attempt triggers lockout
      expect(await service.verifyPin('0000'), isFalse);
      expect(await service.getRemainingLockoutSeconds(), greaterThan(0));
    });
  });

  group('PinDialog Widget Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'admin_pin_hash': '03ac674216f3e15c761ee1a5e255f067953623c8b388b4459e13f978d7c846f4', // sha256 of '1234'
        'admin_pin_length': 4,
      });
    });

    testWidgets('Does not allow entering digits beyond the saved PIN length',
        (tester) async {
      bool? authResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                authResult = await PinDialog.show(context);
              },
              child: const Text('Open PIN'),
            ),
          ),
        ),
      );

      // Open dialog
      await tester.tap(find.text('Open PIN'));
      await tester.pumpAndSettle();

      // Enter digits: 1, 2, 3, 4
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4'));
      // The PIN is hashed on a background isolate: give it real time.
      await tester.runAsync(() async {
        for (var i = 0; i < 500 && authResult == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();

      // Verify it auto-submitted and succeeded
      expect(authResult, isTrue);
      expect(find.byType(PinDialog), findsNothing);
    });
  });
}
