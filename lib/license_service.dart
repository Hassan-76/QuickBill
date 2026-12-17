import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

// ---------------------------------------------------------------------------
// PUBLIC KEY  — paste the value printed by `dart run tool/keygen.dart init`
// ---------------------------------------------------------------------------
const kPublicKeyBase64 = 'kQVCW8PAhMQ7cPmpjd1opeYIiYWc0kfZ7418iY8jyNk=';

// ---------------------------------------------------------------------------
// App salt — change this string to your own random value before releasing.
// It need not be secret; it just namespaces your machine codes.
// ---------------------------------------------------------------------------
// The restaurant edition has its own salt, so a PC shows a different machine
// code here than in the original QuickBill (perfume edition). A licence issued
// for one product therefore never unlocks the other. See docs/07-runbook.md.
const _kAppSalt = 'QUICKBILL-RESTAURANT-2026-87AB92DE813591F63AD15B75';

// ---------------------------------------------------------------------------
// License result
// ---------------------------------------------------------------------------
class LicenseStatus {
  final bool isValid;
  final String? restaurantName;
  final String? machineCode;
  final String? error;

  const LicenseStatus._({
    required this.isValid,
    this.restaurantName,
    this.machineCode,
    this.error,
  });

  factory LicenseStatus.valid(String restaurantName) =>
      LicenseStatus._(isValid: true, restaurantName: restaurantName);

  factory LicenseStatus.invalid({String? error, String? machineCode}) =>
      LicenseStatus._(isValid: false, error: error, machineCode: machineCode);
}

// ---------------------------------------------------------------------------
// Core service
// ---------------------------------------------------------------------------
class LicenseService {
  final Future<String> Function()? deviceIdOverride;
  final String? publicKeyBase64Override;

  LicenseService({this.deviceIdOverride, this.publicKeyBase64Override});

  static const _licenseFileName = 'license.key';

  // ---- Machine code --------------------------------------------------------

  /// Returns the raw Windows device ID string (or override for tests).
  Future<String> _rawDeviceId() async {
    if (deviceIdOverride != null) return deviceIdOverride!();
    final info = DeviceInfoPlugin();
    final win = await info.windowsInfo;
    return win.deviceId;
  }

  /// Computes the human-readable machine code for this PC.
  Future<String> getMachineCode() async {
    final raw = '$_kAppSalt|${await _rawDeviceId()}';
    final bytes = utf8.encode(raw);
    final digest = sha256.convert(bytes).bytes; // List<int>
    final first10 = Uint8List.fromList(digest.sublist(0, 10));
    final hex = first10
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();
    // Format as four groups of five: AAAAA-BBBBB-CCCCC-DDDDD
    final groups = <String>[
      hex.substring(0, 5),
      hex.substring(5, 10),
      hex.substring(10, 15),
      hex.substring(15, 20),
    ];
    return groups.join('-');
  }

  // ---- Verification --------------------------------------------------------

  /// Verifies [licenseString] and returns a [LicenseStatus].
  /// Never throws — all exceptions are caught and returned as invalid.
  Future<LicenseStatus> verify(String licenseString) async {
    try {
      // 1. Split into exactly two parts
      final parts = licenseString.trim().split('.');
      if (parts.length != 2) return LicenseStatus.invalid(error: 'Bad format');

      // 2. Decode payload & signature
      final payloadBytes = base64Url.decode(base64Url.normalize(parts[0]));
      final sigBytes = base64Url.decode(base64Url.normalize(parts[1]));

      // 3. Verify Ed25519 signature
      final pubKeyStr = publicKeyBase64Override ?? kPublicKeyBase64;
      final pubKeyBytes = base64.decode(pubKeyStr);
      final algorithm = Ed25519();
      final publicKey = SimplePublicKey(pubKeyBytes, type: KeyPairType.ed25519);
      final sig = Signature(sigBytes, publicKey: publicKey);
      final valid = await algorithm.verify(payloadBytes, signature: sig);
      if (!valid) return LicenseStatus.invalid(error: 'Invalid signature');

      // 4. Decode payload JSON
      final payloadJson = utf8.decode(payloadBytes);
      final payload = jsonDecode(payloadJson) as Map<String, dynamic>;

      // 5. Machine code check
      final myCode = await getMachineCode();
      final licenseCode = (payload['m'] as String?)?.toUpperCase() ?? '';
      if (licenseCode != myCode.toUpperCase()) {
        return LicenseStatus.invalid(error: 'Wrong machine');
      }

      // 6. Expiry check (optional)
      final expiry = payload['e'] as String?;
      if (expiry != null && expiry.isNotEmpty) {
        final expiryDate = DateTime.parse(expiry); // throws if malformed
        final endOfDay = DateTime(
            expiryDate.year, expiryDate.month, expiryDate.day, 23, 59, 59);
        if (DateTime.now().isAfter(endOfDay)) {
          return LicenseStatus.invalid(error: 'License expired');
        }
      }

      return LicenseStatus.valid(payload['r'] as String? ?? 'Restaurant');
    } catch (_) {
      return LicenseStatus.invalid(error: 'Verification failed');
    }
  }

  // ---- Persistence ---------------------------------------------------------

  Future<File> _licenseFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_licenseFileName');
  }

  Future<String?> _loadSaved() async {
    try {
      final file = await _licenseFile();
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  /// The saved licence string, sent to the AI server as proof of licence.
  /// Null if none is saved (e.g. a debug build that skipped activation).
  Future<String?> savedLicenseString() async => (await _loadSaved())?.trim();

  /// Loads and re-verifies the saved license.  Returns status with details.
  Future<LicenseStatus> checkSavedLicense() async {
    if (kDebugMode) {
      // Developer bypass — never active in release builds.
      return LicenseStatus.valid('POS & Billing');
    }

    final saved = await _loadSaved();
    if (saved == null || saved.isEmpty) {
      final mc = await getMachineCode();
      return LicenseStatus.invalid(machineCode: mc);
    }
    final status = await verify(saved);
    if (!status.isValid) {
      // Return machine code so activation screen can display it.
      final mc = await getMachineCode();
      return LicenseStatus.invalid(
          error: status.error, machineCode: mc);
    }
    return status;
  }

  /// Saves a license string after successful verification.
  Future<LicenseStatus> activate(String licenseString) async {
    final status = await verify(licenseString);
    if (!status.isValid) return status;
    try {
      final file = await _licenseFile();
      await file.writeAsString(licenseString.trim());
    } catch (_) {
      return LicenseStatus.invalid(error: 'Could not save license');
    }
    return status;
  }
}
