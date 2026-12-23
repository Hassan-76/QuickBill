import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../providers/settings_provider.dart';
import '../reports/closing_report.dart';

/// Shows the day's closing report with language choice, Copy and Share
/// (Share opens the system share sheet, where WhatsApp appears if installed).
class ClosingReportDialog extends StatefulWidget {
  const ClosingReportDialog({super.key, required this.day, required this.restaurantName});

  final DateTime day;
  final String restaurantName;

  static Future<void> show(BuildContext context, DateTime day, String restaurantName) =>
      showDialog<void>(
        context: context,
        builder: (_) => ClosingReportDialog(day: day, restaurantName: restaurantName),
      );

  @override
  State<ClosingReportDialog> createState() => _ClosingReportDialogState();
}

class _ClosingReportDialogState extends State<ClosingReportDialog> {
  ClosingReport? _report;
  bool _failed = false;
  ReportLanguage _lang = ReportLanguage.english;

  @override
  void initState() {
    super.initState();
    ClosingReport.build(widget.day).then((r) {
      if (mounted) setState(() => _report = r);
    }).catchError((Object e) {
      debugPrint('Closing report failed: $e');
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final text = _report?.render(_lang, currency: currency, restaurant: widget.restaurantName);
    return AlertDialog(
      title: const Text('Closing report'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<ReportLanguage>(
              segments: const [
                ButtonSegment(value: ReportLanguage.english, label: Text('English')),
                ButtonSegment(value: ReportLanguage.romanUrdu, label: Text('Roman Urdu')),
                ButtonSegment(value: ReportLanguage.urdu, label: Text('اردو')),
              ],
              selected: {_lang},
              onSelectionChanged: (s) => setState(() => _lang = s.first),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: _failed
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'The report for this day could not be made. '
                        'Your orders are safe.',
                        key: Key('closingReportFailed'),
                      ),
                    )
                  : text == null
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : SingleChildScrollView(
                      child: SelectableText(
                        text,
                        key: const Key('closingReportText'),
                        textDirection: _lang == ReportLanguage.urdu ? TextDirection.rtl : TextDirection.ltr,
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            Text('No customer details are included.',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        TextButton.icon(
          onPressed: text == null
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report copied')));
                  }
                },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
        FilledButton.icon(
          onPressed: text == null ? null : () => SharePlus.instance.share(ShareParams(text: text)),
          icon: const Icon(Icons.share, size: 18),
          label: const Text('Share (WhatsApp)'),
        ),
      ],
    );
  }
}
