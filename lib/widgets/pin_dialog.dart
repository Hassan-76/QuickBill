import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/pin_service.dart';
import '../utils/restaurant_theme.dart';

class PinDialog extends StatefulWidget {
  final String title;
  final bool isSettingNewPin;

  const PinDialog({
    super.key,
    this.title = 'Enter Admin PIN',
    this.isSettingNewPin = false,
  });

  /// Helper to show the dialog and return true if authenticated
  static Future<bool> show(BuildContext context, {String title = 'Enter Admin PIN'}) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PinDialog(title: title),
    );
    return result ?? false;
  }

  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  final PinService _pinService = PinService();
  String _pin = '';
  String _errorMsg = '';
  int _lockoutSeconds = 0;
  Timer? _lockoutTimer;

  // For setting a new PIN
  String? _firstPinEntry;
  int _savedPinLength = 6;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _checkLockout();
    _fetchPinLength();
  }

  Future<void> _fetchPinLength() async {
    if (widget.isSettingNewPin) return;
    final length = await _pinService.getPinLength();
    if (mounted) {
      setState(() {
        _savedPinLength = length;
        // Clamp current PIN if it was somehow longer
        if (_pin.length > _savedPinLength) {
          _pin = _pin.substring(0, _savedPinLength);
        }
      });
    }
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkLockout() async {
    if (widget.isSettingNewPin) return; // Don't check lockout if just creating one
    
    final seconds = await _pinService.getRemainingLockoutSeconds();
    if (seconds > 0 && mounted) {
      setState(() {
        _lockoutSeconds = seconds;
        _errorMsg = 'Too many attempts.';
      });
      _startLockoutTimer();
    }
  }

  void _startLockoutTimer() {
    _lockoutTimer?.cancel();
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lockoutSeconds > 0) {
        setState(() {
          _lockoutSeconds--;
        });
      } else {
        timer.cancel();
        setState(() {
          _errorMsg = '';
        });
      }
    });
  }

  /// Calculates the strict maximum allowed PIN length for the current state.
  int get _maxPinLength {
    if (widget.isSettingNewPin) {
      if (_firstPinEntry != null) {
        return _firstPinEntry!.length;
      }
      return 6; // Up to 6 digits when creating a new PIN
    }
    return _savedPinLength; // Strictly match the configured PIN length
  }

  void _onKeyPress(String key) {
    if (_lockoutSeconds > 0 || _isSubmitting) return;

    if (key == 'delete') {
      setState(() {
        if (_pin.isNotEmpty) {
          _pin = _pin.substring(0, _pin.length - 1);
        }
        _errorMsg = '';
      });
      return;
    }

    if (key == 'cancel') {
      Navigator.pop(context, false);
      return;
    }

    // STRICT LIMIT: If current PIN already reached the maximum allowed length,
    // ignore any further number keypresses! Do NOT allow exceeding the limit.
    if (_pin.length >= _maxPinLength) {
      return;
    }

    setState(() {
      _pin += key;
      _errorMsg = '';
    });

    // Auto-submit as soon as the expected PIN length is reached
    if (!widget.isSettingNewPin && _pin.length == _savedPinLength) {
      _onSubmit();
    } else if (widget.isSettingNewPin &&
        _firstPinEntry != null &&
        _pin.length == _firstPinEntry!.length) {
      _onSubmit();
    }
  }

  Future<void> _onSubmit() async {
    if (_lockoutSeconds > 0 || _isSubmitting) return;
    if (_pin.length < 4) {
      setState(() => _errorMsg = 'PIN must be at least 4 digits');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (widget.isSettingNewPin) {
        if (_firstPinEntry == null) {
          // First step of setting new PIN
          setState(() {
            _firstPinEntry = _pin;
            _pin = '';
            _errorMsg = '';
          });
        } else {
          // Confirming new PIN
          if (_pin == _firstPinEntry) {
            await _pinService.setPin(_pin);
            if (mounted) Navigator.pop(context, true);
          } else {
            setState(() {
              _errorMsg = 'PINs do not match. Try again.';
              _firstPinEntry = null;
              _pin = '';
            });
          }
        }
      } else {
        // Verifying existing PIN
        final isValid = await _pinService.verifyPin(_pin);
        if (isValid) {
          if (mounted) Navigator.pop(context, true);
        } else {
          // Check if now locked out
          final lockout = await _pinService.getRemainingLockoutSeconds();
          if (mounted) {
            setState(() {
              _pin = '';
              if (lockout > 0) {
                _errorMsg = 'Too many attempts.';
                _lockoutSeconds = lockout;
                _startLockoutTimer();
              } else {
                _errorMsg = 'Incorrect PIN';
              }
            });
          }
        }
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _buildNumpadButton(String key, ColorScheme cs, {IconData? icon, Color? color}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onKeyPress(key),
        borderRadius: BorderRadius.circular(40),
        child: Container(
          width: 70,
          height: 70,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color ?? cs.surfaceContainerHighest.withValues(alpha: 0.5),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: icon != null
              ? Icon(icon, size: 22, color: cs.onSurface)
              : Text(
                  key,
                  style: GoogleFonts.outfit(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    
    String titleText = widget.title;
    if (widget.isSettingNewPin) {
      titleText = _firstPinEntry == null ? 'Create Admin PIN' : 'Confirm Admin PIN';
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            final key = event.logicalKey;
            final label = key.keyLabel;
            if (label.length == 1 && RegExp(r'[0-9]').hasMatch(label)) {
              _onKeyPress(label);
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
              _onKeyPress('delete');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
              if (_lockoutSeconds == 0 && _pin.length >= 4) {
                _onSubmit();
              }
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.escape) {
              _onKeyPress('cancel');
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: SingleChildScrollView(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 40, color: cs.primary),
            const SizedBox(height: 16),
            Text(titleText,
                style: GoogleFonts.outfit(
                    fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 24),
            
            // PIN dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                widget.isSettingNewPin 
                    ? (_firstPinEntry != null ? _firstPinEntry!.length : 6) 
                    : _savedPinLength, 
                (index) {
                final isFilled = index < _pin.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isFilled
                        ? RestaurantTheme.brand
                        : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                    border: Border.all(
                      color: isFilled
                          ? RestaurantTheme.brandLight
                          : cs.outlineVariant.withValues(alpha: 0.6),
                      width: 1.2,
                    ),
                    boxShadow: isFilled
                        ? [
                            BoxShadow(
                              color: RestaurantTheme.brand.withValues(alpha: 0.5),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            
            // Error or lockout message
            SizedBox(
              height: 20,
              child: _errorMsg.isNotEmpty
                  ? Text(
                      _lockoutSeconds > 0
                          ? '$_errorMsg Try again in ${_lockoutSeconds}s'
                          : _errorMsg,
                      style: GoogleFonts.inter(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 13,
                          fontWeight: FontWeight.w600),
                    )
                  : null,
            ),
            const SizedBox(height: 16),

            // Numpad
            SizedBox(
              width: 250,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildNumpadButton('1', cs),
                      _buildNumpadButton('2', cs),
                      _buildNumpadButton('3', cs),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildNumpadButton('4', cs),
                      _buildNumpadButton('5', cs),
                      _buildNumpadButton('6', cs),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildNumpadButton('7', cs),
                      _buildNumpadButton('8', cs),
                      _buildNumpadButton('9', cs),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildNumpadButton('cancel', cs, icon: Icons.close),
                      _buildNumpadButton('0', cs),
                      _buildNumpadButton('delete', cs, icon: Icons.backspace_outlined),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // Submit Button
            SizedBox(
              width: double.infinity,
              child: Container(
                decoration: BoxDecoration(
                  gradient: (_lockoutSeconds > 0 || _pin.length < 4)
                      ? null
                      : RestaurantTheme.buttonGradient,
                  color: (_lockoutSeconds > 0 || _pin.length < 4)
                      ? cs.surfaceContainerHighest.withValues(alpha: 0.5)
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: (_lockoutSeconds > 0 || _pin.length < 4)
                      ? null
                      : [
                          BoxShadow(
                            color: cs.primary.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                ),
                child: ElevatedButton(
                  onPressed: (_lockoutSeconds > 0 || _pin.length < 4 || _isSubmitting)
                      ? null
                      : _onSubmit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    disabledForegroundColor: cs.onSurface.withValues(alpha: 0.38),
                    shadowColor: Colors.transparent,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    _isSubmitting ? 'Verifying...' : 'Confirm',
                    style: GoogleFonts.inter(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
      ),
    );
  }
}
