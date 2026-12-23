import 'package:flutter/material.dart';

/// Shown instead of the till when the database can't be read, so a problem
/// with the file never looks like an empty menu.
class DatabaseErrorScreen extends StatefulWidget {
  const DatabaseErrorScreen({super.key, required this.error, required this.onRetry});

  final Object error;
  final Future<void> Function() onRetry;

  @override
  State<DatabaseErrorScreen> createState() => _DatabaseErrorScreenState();
}

class _DatabaseErrorScreenState extends State<DatabaseErrorScreen> {
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    await widget.onRetry();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              key: const Key('databaseError'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.storage_rounded, size: 56, color: Theme.of(context).colorScheme.error),
                const SizedBox(height: 16),
                Text('Your data could not be opened', style: text.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                const Text(
                  'Nothing has been changed or deleted. Close any other copy of '
                  'QuickBill and try again. If this keeps happening, keep the '
                  'data file as it is and contact support.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                SelectableText('${widget.error}', style: text.bodySmall, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _busy ? null : _retry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
