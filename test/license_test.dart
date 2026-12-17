import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickbill/license_service.dart';

// ---------------------------------------------------------------------------
// Helper: generate a real Ed25519 key pair and sign a payload
// ---------------------------------------------------------------------------
Future<(String licenseString, List<int> publicKeyBytes)> _signPayload(
    Map<String, dynamic> payloadMap) async {
  final algorithm = Ed25519();
  final keyPair = await algorithm.newKeyPair();
  final publicKey = await keyPair.extractPublicKey();

  final payloadBytes = utf8.encode(jsonEncode(payloadMap));
  final sig = await algorithm.sign(payloadBytes, keyPair: keyPair);

  final encodedPayload =
      base64Url.encode(payloadBytes).replaceAll('=', '');
  final encodedSig =
      base64Url.encode(sig.bytes).replaceAll('=', '');

  return ('$encodedPayload.$encodedSig', publicKey.bytes);
}

/// Helper to create a LicenseService with injected device ID and public key.
LicenseService _makeService(String deviceId, List<int> pubKeyBytes) {
  return LicenseService(
    deviceIdOverride: () async => deviceId,
    publicKeyBase64Override: base64.encode(pubKeyBytes),
  );
}

Future<String> _machineCode(String deviceId) =>
    LicenseService(deviceIdOverride: () async => deviceId).getMachineCode();

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------
void main() {
  const deviceA = 'device-aaa-111';
  const deviceB = 'device-bbb-222';

  test('1. Valid license for the correct machine verifies', () async {
    final codeA = await _machineCode(deviceA);
    final (license, pubKey) = await _signPayload({'m': codeA, 'r': 'Alpha'});
    final svc = _makeService(deviceA, pubKey);
    final status = await svc.verify(license);
    expect(status.isValid, isTrue);
    expect(status.restaurantName, 'Alpha');
  });

  test('2. License for a different machine code is rejected', () async {
    final codeA = await _machineCode(deviceA);
    final (license, pubKey) = await _signPayload({'m': codeA, 'r': 'Alpha'});
    // Service uses deviceB — different machine
    final svc = _makeService(deviceB, pubKey);
    final status = await svc.verify(license);
    expect(status.isValid, isFalse);
    expect(status.error, 'Wrong machine');
  });

  test('3. Edited payload (one character changed) is rejected', () async {
    final codeA = await _machineCode(deviceA);
    final (license, pubKey) = await _signPayload({'m': codeA, 'r': 'Alpha'});
    final parts = license.split('.');
    // Flip one character in the payload
    final payloadB64 = parts[0];
    final tampered = payloadB64.substring(0, payloadB64.length - 1) +
        (payloadB64.endsWith('A') ? 'B' : 'A');
    final tamperedLicense = '$tampered.${parts[1]}';
    final svc = _makeService(deviceA, pubKey);
    final status = await svc.verify(tamperedLicense);
    expect(status.isValid, isFalse);
  });

  test('4. Edited signature is rejected', () async {
    final codeA = await _machineCode(deviceA);
    final (license, pubKey) = await _signPayload({'m': codeA, 'r': 'Alpha'});
    final parts = license.split('.');
    final sigB64 = parts[1];
    final tampered = sigB64.substring(0, sigB64.length - 1) +
        (sigB64.endsWith('A') ? 'B' : 'A');
    final tamperedLicense = '${parts[0]}.$tampered';
    final svc = _makeService(deviceA, pubKey);
    final status = await svc.verify(tamperedLicense);
    expect(status.isValid, isFalse);
  });

  test('5. Expired license is rejected; expiring today is accepted', () async {
    final codeA = await _machineCode(deviceA);

    // Yesterday → expired
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final expiryPast =
        '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';
    final (licenseExp, pubKeyPast) =
        await _signPayload({'m': codeA, 'r': 'Beta', 'e': expiryPast});
    final svcPast = _makeService(deviceA, pubKeyPast);
    final expiredStatus = await svcPast.verify(licenseExp);
    expect(expiredStatus.isValid, isFalse);
    expect(expiredStatus.error, 'License expired');

    // Today → still valid (end of day)
    final today = DateTime.now();
    final expiryToday =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final (licenseTod, pubKeyTod) =
        await _signPayload({'m': codeA, 'r': 'Beta', 'e': expiryToday});
    final svcTod = _makeService(deviceA, pubKeyTod);
    final todayStatus = await svcTod.verify(licenseTod);
    expect(todayStatus.isValid, isTrue);
  });

  test('6. Garbage input is rejected without throwing', () async {
    final svc = _makeService(deviceA, List.filled(32, 0));
    expect((await svc.verify('')).isValid, isFalse);
    expect((await svc.verify('not-a-license')).isValid, isFalse);
    expect((await svc.verify('abc.def.ghi')).isValid, isFalse);
    expect((await svc.verify('random garbage @@@ !!!')).isValid, isFalse);
    expect((await svc.verify('.')).isValid, isFalse);
  });

  test('Licence issued for the original QuickBill (perfume) is rejected',
      () async {
    // Machine code as the original QuickBill computes it, with its old salt.
    String originalMachineCode(String deviceId) {
      final digest = crypto.sha256
          .convert(utf8.encode('QUICKBILL-ORIGINAL-2026-X9K2P4L7R1M8B3W6Q5Z0|$deviceId'))
          .bytes
          .sublist(0, 10);
      final hex = digest
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join();
      return [for (var i = 0; i < 20; i += 5) hex.substring(i, i + 5)]
          .join('-');
    }

    final perfumeCode = originalMachineCode(deviceA);
    expect(await _machineCode(deviceA), isNot(perfumeCode));

    final (license, pubKey) =
        await _signPayload({'m': perfumeCode, 'r': 'Original Shop'});
    final status = await _makeService(deviceA, pubKey).verify(license);
    expect(status.isValid, isFalse);
  });
}
