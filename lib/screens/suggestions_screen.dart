import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../ai/suggestions.dart';
import '../providers/inventory_provider.dart';
import '../providers/kitchen_provider.dart';
import '../providers/menu_provider.dart';
import '../providers/settings_provider.dart';
import '../services/pin_service.dart';
import '../widgets/pin_dialog.dart';

/// Asks for the admin PIN before a suggestion is applied. If no PIN exists
/// yet, the owner must create one first: approval always needs a PIN.
Future<bool> confirmWithAdminPin(BuildContext context) async {
  if (await PinService().isPinSet()) {
    if (!context.mounted) return false;
    return PinDialog.show(context, title: 'Admin PIN to approve');
  }
  if (!context.mounted) return false;
  final created = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PinDialog(title: 'Create an Admin PIN to approve changes', isSettingNewPin: true),
  );
  return created == true;
}

/// Changes the AI proposed, waiting for the owner (ADR-010).
class SuggestionsScreen extends StatefulWidget {
  const SuggestionsScreen({super.key, this.confirmPin = confirmWithAdminPin});

  /// Tests replace the PIN step.
  final Future<bool> Function(BuildContext) confirmPin;

  @override
  State<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends State<SuggestionsScreen> {
  List<(Suggestion, SuggestionCheck?)> _pending = [];
  List<Suggestion> _history = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await SuggestionRepository.list();
    final pending = <(Suggestion, SuggestionCheck?)>[];
    for (final s in all.where((s) => s.isPending)) {
      pending.add((s, await SuggestionRepository.check(s)));
    }
    if (!mounted) return;
    setState(() {
      _pending = pending;
      _history = all.where((s) => !s.isPending).take(30).toList();
      _loading = false;
    });
  }

  Future<void> _approve(Suggestion s) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      if (!await widget.confirmPin(context)) return;
      final SuggestionCheck result;
      try {
        result = await SuggestionRepository.approve(s.id);
      } catch (e) {
        // The transaction rolled back, so nothing changed.
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Not applied, nothing changed: $e'),
          backgroundColor: Colors.red.shade700,
        ));
        await _load();
        return;
      }
      if (!mounted) return;
      if (result.ok) {
        try {
          await context.read<MenuProvider>().reload();
          if (mounted) await context.read<KitchenProvider>().reload();
          if (mounted) await context.read<InventoryProvider>().loadInventory();
        } catch (e) {
          debugPrint('Refresh after approval failed: $e');
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.ok ? 'Approved: ${s.title}' : 'Not applied: ${result.problems.join(' ')}'),
      ));
      await _load();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _reject(Suggestion s) async {
    await SuggestionRepository.reject(s.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.watch<SettingsProvider>().currencySymbol;
    return Scaffold(
      appBar: AppBar(title: const Text('Suggestions')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'The assistant can only suggest. Nothing changes until you approve with the admin PIN, '
                  'and the app checks each suggestion again before applying it.',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                if (_pending.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('No suggestions waiting. Ask the assistant for deal ideas or a price review.')),
                  ),
                for (final (s, check) in _pending)
                  _PendingCard(
                    suggestion: s,
                    check: check,
                    currency: currency,
                    busy: _working,
                    onApprove: () => _approve(s),
                    onReject: () => _reject(s),
                  ),
                if (_history.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Decided', style: Theme.of(context).textTheme.titleMedium),
                  for (final s in _history)
                    ListTile(
                      key: Key('history_${s.id}'),
                      dense: true,
                      leading: Icon(switch (s.status) {
                        SuggestionStatus.approved => Icons.check_circle_outline,
                        SuggestionStatus.rejected => Icons.cancel_outlined,
                        _ => Icons.error_outline,
                      }),
                      title: Text(s.title),
                      subtitle: Text('${s.status}${s.resultNote == null ? '' : ' - ${s.resultNote}'}'),
                    ),
                ],
              ],
            ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({
    required this.suggestion,
    required this.check,
    required this.currency,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final Suggestion suggestion;
  final SuggestionCheck? check;
  final String currency;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  String _money(Object? v) => v is num ? '$currency${SuggestionRepository.formatAmount(v)}' : 'unknown';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = check;
    final f = c?.facts ?? const {};
    final lines = <String>[
      if (suggestion.type == SuggestionType.newDeal) ...[
        'Contains: ${(f['contents'] as List?)?.join(', ') ?? '-'}',
        'Price ${_money(suggestion.details['price'])}; bought separately ${_money(f['price_if_bought_separately'])}; '
            'customer saves ${_money(f['customer_saves'])}',
        'Cost ${_money(f['cost'])}; margin ${f['margin_pct'] == null ? 'unknown' : '${f['margin_pct']}%'}',
      ],
      if (suggestion.type == SuggestionType.priceChange) ...[
        '${f['item']}: ${_money(f['current_price'])} -> ${_money(f['new_price'])} (${f['change_pct']}%)',
        'Cost ${_money(f['cost'])}; margin ${f['margin_pct_now'] ?? '?'}% -> ${f['margin_pct_new'] ?? '?'}%',
      ],
    ];
    return Card(
      key: Key('suggestion_${suggestion.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(suggestion.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(suggestion.reason),
            const SizedBox(height: 8),
            Text('Checked by the app', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary)),
            for (final l in lines) Text(l, style: const TextStyle(fontSize: 13)),
            for (final n in c?.notes ?? const <String>[])
              Text('Note: $n', style: TextStyle(fontSize: 13, color: cs.tertiary)),
            for (final p in c?.problems ?? const <String>[])
              Text('Can\'t apply: $p', style: TextStyle(fontSize: 13, color: cs.error)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: Key('reject_${suggestion.id}'),
                  onPressed: busy ? null : onReject,
                  child: const Text('Reject'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: Key('approve_${suggestion.id}'),
                  onPressed: busy || c == null || !c.ok ? null : onApprove,
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: const Text('Approve with PIN'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
