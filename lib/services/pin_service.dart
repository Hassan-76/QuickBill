import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinService {
  static const String _pinKey = 'admin_pin_hash';
  static const String _pinLengthKey = 'admin_pin_length';
  static const String _attemptsKey = 'pin_attempts';
  static const String _lockoutKey = 'pin_lockout_time';

  // Hashing the PIN for secure storage
  String _hashPin(String pin) {
    final bytes = utf8.encode(pin);
    final digest = sha256.convert(bytes);
    return digest.toString();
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
    await prefs.setString(_pinKey, _hashPin(pin));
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
        // Lockout expired
        await prefs.remove(_lockoutKey);
        await prefs.setInt(_attemptsKey, 0);
      }
    }

    final storedHash = prefs.getString(_pinKey);
    if (storedHash == null) return false;

    final isCorrect = _hashPin(pin) == storedHash;

    if (isCorrect) {
      // Reset attempts on success
      await prefs.setInt(_attemptsKey, 0);
      await prefs.remove(_lockoutKey);
      return true;
    } else {
      // Increment attempts
      int attempts = (prefs.getInt(_attemptsKey) ?? 0) + 1;
      await prefs.setInt(_attemptsKey, attempts);
      
      if (attempts >= 5) {
        // Lockout for 30 seconds
        final lockoutTime = DateTime.now().add(const Duration(seconds: 30));
        await prefs.setString(_lockoutKey, lockoutTime.toIso8601String());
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
