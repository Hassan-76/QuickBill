import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'license_service.dart';

class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key, this.machineCode});
  final String? machineCode;

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final _licenseController = TextEditingController();
  final _service = LicenseService();
  late String _machineCode;
  bool _loading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _machineCode = widget.machineCode ?? '';
    if (_machineCode.isEmpty || _machineCode == '…') {
      _loadMachineCode();
    }
  }

  Future<void> _loadMachineCode() async {
    final code = await _service.getMachineCode();
    if (mounted) {
      setState(() => _machineCode = code);
    }
  }

  @override
  void dispose() {
    _licenseController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final input = _licenseController.text.trim();
    if (input.isEmpty) {
      setState(() => _errorMessage = 'Please paste your license key.');
      return;
    }
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    final status = await _service.activate(input);

    if (!mounted) return;
    if (status.isValid) {
      // Replace the route so Back won't return to activation.
      Navigator.of(context).pushReplacementNamed('/home',
          arguments: status.restaurantName);
    } else {
      setState(() {
        _loading = false;
        _errorMessage = 'Invalid license for this computer.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Logo / brand
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.receipt_long,
                      color: Colors.white, size: 48),
                ),
                const SizedBox(height: 24),

                Text(
                  'QuickBill',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                      fontSize: 28, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Software Activation Required',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                      fontSize: 15, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 40),

                // Instructions card
                Card(
                  elevation: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Your Machine Code',
                            style: GoogleFonts.outfit(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant)),
                        const SizedBox(height: 10),

                        // Machine code display
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(10),
                            border:
                                Border.all(color: cs.outlineVariant, width: 1),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _machineCode.isEmpty ? 'Loading…' : _machineCode,
                                  style: GoogleFonts.robotoMono(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 2,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Copy to clipboard',
                                icon: const Icon(Icons.copy, size: 20),
                                onPressed: (_machineCode.isEmpty || _machineCode == '…')
                                    ? null
                                    : () {
                                        Clipboard.setData(ClipboardData(
                                            text: _machineCode));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                              content:
                                                  Text('Machine code copied!')),
                                        );
                                      },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        Text(
                          '1. Send this code to your provider.\n'
                          '2. Paste the license key you receive below.',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // License input
                TextField(
                  controller: _licenseController,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: 'License Key',
                    hintText: 'Paste your license here…',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    errorText: _errorMessage,
                    alignLabelWithHint: true,
                  ),
                  style: GoogleFonts.robotoMono(fontSize: 12),
                ),
                const SizedBox(height: 16),

                // Activate button
                FilledButton.icon(
                  onPressed: _loading ? null : _activate,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child:
                              CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_open),
                  label: Text(
                    _loading ? 'Activating…' : 'Activate',
                    style: GoogleFonts.outfit(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
