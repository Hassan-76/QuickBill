import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinService {
  static const String _pinKey = 'admin_pin_hash';
  static const String _pinLengthKey = 'admin_pin_length';
  static const String _attemptsKey = 'pin_attempts';
  static const String _lockoutKey = 'pin_lockout_time';

  /// Wrong tries allowed before the first lockout.
  static const int freeAttempts = 5;

  /// PBKDF2 rounds. A 4–6 digit PIN has at most a million values, so each
  /// guess has to be slow to make copying the hash and brute-forcing it
  /// costly.
  static const int _iterations = 60000;

  static const String _prefix = 'pbkdf2';

  /// Stored as `pbkdf2:<iterations>:<salt b64>:<hash b64>`. Older installs
  /// stored a plain SHA-256 hex digest; that is still accepted and upgraded
  /// on the next correct entry.
  ///
  /// The 60,000 rounds run on a background isolate so the PIN dialog keeps
  /// drawing ("Verifying...") instead of freezing.
  Future<String> _hashPin(String pin, {List<int>? salt, int iterations = _iterations}) async {
    final s = salt ??
        List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final hash = await Isolate.run(() => pbkdf2Sha256(utf8.encode(pin), s, iterations));
    return [_prefix, '$iterations', base64.encode(s), base64.encode(hash)]
        .join(':');
  }

  Future<bool> _matches(String pin, String stored) async {
    if (!stored.startsWith('$_prefix:')) {
      return sha256.convert(utf8.encode(pin)).toString() == stored;
    }
    final parts = stored.split(':');
    if (parts.length != 4) return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1) return false;
    final List<int> salt;
    try {
      salt = base64.decode(parts[2]);
    } on FormatException {
      return false;
    }
    return await _hashPin(pin, salt: salt, iterations: iterations) == stored;
  }

  /// PBKDF2-HMAC-SHA256 with a 32-byte output (one block).
  @visibleForTesting
  static Uint8List pbkdf2Sha256(
      List<int> password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, password);
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  /// Lockout after the [attempts]-th wrong try: none for the first four,
  /// then 30 s, doubling with every further wrong try, up to one hour.
  @visibleForTesting
  static Duration lockoutFor(int attempts) {
    if (attempts < freeAttempts) return Duration.zero;
    final seconds = 30 * pow(2, min(attempts - freeAttempts, 7)).toInt();
    return Duration(seconds: min(seconds, 3600));
  }

  Future<bool> isPinSet() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_pinKey);
  }

  Future<int> getPinLength() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_pinLengthKey) ?? 6; // fallback to 6 if not found
  }

  Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinKey, await _hashPin(pin));
    await prefs.setInt(_pinLengthKey, pin.length);
    // Reset attempts when setting a new PIN
    await prefs.remove(_attemptsKey);
    await prefs.remove(_lockoutKey);
  }

  Future<bool> verifyPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();

    // Check lockout
    final lockoutTimeString = prefs.getString(_lockoutKey);
    if (lockoutTimeString != null) {
      final lockoutTime = DateTime.parse(lockoutTimeString);
      if (DateTime.now().isBefore(lockoutTime)) {
        return false; // Still locked out
      } else {
        // Lockout over. The wrong-try count is kept, so the next wrong
        // try locks for longer; only a correct PIN clears it.
        await prefs.remove(_lockoutKey);
      }
    }

    final storedHash = prefs.getString(_pinKey);
    if (storedHash == null) return false;

    if (await _matches(pin, storedHash)) {
      // Reset attempts on success
      await prefs.setInt(_attemptsKey, 0);
      await prefs.remove(_lockoutKey);
      // Upgrade a hash saved by an older version.
      if (!storedHash.startsWith('$_prefix:')) {
        await prefs.setString(_pinKey, await _hashPin(pin));
      }
      return true;
    } else {
      final attempts = (prefs.getInt(_attemptsKey) ?? 0) + 1;
      await prefs.setInt(_attemptsKey, attempts);
      final lock = lockoutFor(attempts);
      if (lock > Duration.zero) {
        await prefs.setString(
            _lockoutKey, DateTime.now().add(lock).toIso8601String());
      }
      return false;
    }
  }

  Future<int> getRemainingLockoutSeconds() async {
    final prefs = await SharedPreferences.getInstance();
    final lockoutTimeString = prefs.getString(_lockoutKey);
    if (lockoutTimeString != null) {
      final lockoutTime = DateTime.parse(lockoutTimeString);
      final diff = lockoutTime.difference(DateTime.now()).inSeconds;
      return diff > 0 ? diff : 0;
    }
    return 0;
  }
}
