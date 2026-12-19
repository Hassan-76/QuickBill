import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../ai/assistant.dart';
import '../ai/restaurant_tools.dart';
import '../ai/suggestions.dart';
import 'suggestions_screen.dart';
import '../license_service.dart';
import '../providers/settings_provider.dart';

/// "Ask your restaurant": questions in English, Urdu or Roman Urdu, answered
/// from this PC's own data (ADR-007). PIN-gated by the app shell.
class AskScreen extends StatefulWidget {
  const AskScreen({
    super.key,
    required this.restaurantName,
    this.assistantOverride,
    this.pendingCount = SuggestionRepository.pendingCount,
  });

  final String restaurantName;

  /// Tests inject an assistant with a fake server.
  final Assistant? assistantOverride;

  /// How many suggestions wait for approval (tests pass a stub).
  final Future<int> Function() pendingCount;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _Turn {
  _Turn(this.question);
  final String question;
  AssistantReply? reply;
}

class _AskScreenState extends State<AskScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Turn> _turns = [];
  Assistant? _assistant;
  String _builtFor = '';
  bool _busy = false;
  int _pendingSuggestions = 0;

  @override
  void initState() {
    super.initState();
    _refreshPending();
  }

  Future<void> _refreshPending() async {
    try {
      final n = await widget.pendingCount();
      if (mounted) setState(() => _pendingSuggestions = n);
    } catch (_) {
      // The badge is a convenience; never block the screen on it.
    }
  }

  Future<void> _openSuggestions() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SuggestionsScreen()));
    await _refreshPending();
  }

  static const examples = [
    'How much did we sell today?',
    'Top 5 items this week',
    'Which hours are busiest?',
    "What's running low in the kitchen?",
    'Compare this week with last week',
    'Which deal sells the most?',
  ];

  /// Debug builds only: a licence given at build time
  /// (`--dart-define=AI_DEV_LICENSE=...`, from eval/make-eval-license.mjs)
  /// so the assistant can be tried against the local dev server in eval
  /// mode without activating. Release builds always use the saved licence.
  static const _devLicense = String.fromEnvironment('AI_DEV_LICENSE');

  static Future<String?> _licenseString() async {
    final saved = await LicenseService().savedLicenseString();
    if ((saved == null || saved.isEmpty) && kDebugMode && _devLicense.isNotEmpty) return _devLicense;
    return saved;
  }

  Assistant _assistantFor(SettingsProvider settings) {
    if (widget.assistantOverride != null) return widget.assistantOverride!;
    if (_assistant == null || _builtFor != settings.aiServerUrl) {
      _builtFor = settings.aiServerUrl;
      _assistant = Assistant(
        client: AiClient(baseUrl: settings.aiServerUrl),
        tools: RestaurantTools(),
        licenseString: _licenseString,
        context: () => AssistantContext(
          now: DateTime.now(),
          currency: settings.currencySymbol,
          restaurant: widget.restaurantName,
        ),
      );
    }
    return _assistant!;
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _busy) return;
    final settings = context.read<SettingsProvider>();
    final assistant = _assistantFor(settings);
    final turn = _Turn(q);
    setState(() {
      _turns.add(turn);
      _busy = true;
      _input.clear();
    });
    _scrollToEnd();
    final reply = await assistant.ask(q);
    if (!mounted) return;
    setState(() {
      turn.reply = reply;
      _busy = false;
    });
    _scrollToEnd();
    if (reply.toolsUsed.any((t) => t.startsWith('propose_'))) await _refreshPending();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  void _newConversation() {
    _assistant?.reset();
    widget.assistantOverride?.reset();
    setState(_turns.clear);
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final scheme = Theme.of(context).colorScheme;
    if (!settings.aiEnabled && widget.assistantOverride == null) {
      return _SetupCard(onSave: (url) => settings.setAiServerUrl(url));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Icon(Icons.lock_outline, size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "Answers come from this computer's sales data. Customer names and numbers are never sent, so don't type them here.",
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              TextButton.icon(
                key: const Key('openSuggestions'),
                onPressed: _openSuggestions,
                icon: Badge(
                  isLabelVisible: _pendingSuggestions > 0,
                  label: Text('$_pendingSuggestions'),
                  child: const Icon(Icons.fact_check_outlined),
                ),
                label: const Text('Suggestions'),
              ),
              IconButton(
                key: const Key('askSettings'),
                tooltip: 'AI server',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => _editServer(context, settings),
              ),
              IconButton(
                key: const Key('askNew'),
                tooltip: 'New conversation',
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: _busy ? null : _newConversation,
              ),
            ],
          ),
        ),
        Expanded(
          child: _turns.isEmpty
              ? _Examples(onPick: _send)
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  itemCount: _turns.length,
                  itemBuilder: (_, i) => _TurnView(turn: _turns[i]),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('askInput'),
                    controller: _input,
                    enabled: !_busy,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: const InputDecoration(
                      hintText: 'Ask about sales, items, stock or deals…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('askSend'),
                  onPressed: _busy ? null : () => _send(_input.text),
                  icon: _busy
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send),
                  label: const Text('Ask'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _editServer(BuildContext context, SettingsProvider settings) =>
      showDialog<void>(context: context, builder: (_) => _ServerDialog(settings: settings));
}

/// Edits the AI server address. Owns its text field so it is disposed with
/// the dialog, after the closing animation.
class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.settings});
  final SettingsProvider settings;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final _ctrl = TextEditingController(text: widget.settings.aiServerUrl);
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('AI server'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: _ctrl,
            decoration: InputDecoration(
              labelText: 'Server address',
              hintText: 'https://your-server.vercel.app',
              helperText: 'Leave empty to turn the assistant off.',
              errorText: _error,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final e = await widget.settings.setAiServerUrl(_ctrl.text);
              if (!mounted) return;
              if (e != null) {
                setState(() => _error = e);
              } else {
                Navigator.pop(this.context);
              }
            },
            child: const Text('Save'),
          ),
        ],
      );
}

class _Examples extends StatelessWidget {
  const _Examples({required this.onPick});
  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, size: 40, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text('Ask your restaurant', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text('English, Urdu or Roman Urdu. Every number comes from your own records.'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final e in _AskScreenState.examples)
                  ActionChip(label: Text(e), onPressed: () => onPick(e)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TurnView extends StatelessWidget {
  const _TurnView({required this.turn});
  final _Turn turn;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reply = turn.reply;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8, left: 64),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: SelectableText(turn.question,
                style: TextStyle(color: scheme.onPrimaryContainer)),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 16, right: 64),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: reply?.isError == true
                  ? scheme.errorContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: reply == null
                ? const Row(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 10),
                    Text('Looking at your records…'),
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(reply.text),
                      if (reply.toolsUsed.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Checked: ${reply.toolsUsed.toSet().map((t) => t.replaceAll('_', ' ')).join(', ')}',
                          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _SetupCard extends StatefulWidget {
  const _SetupCard({required this.onSave});
  final Future<String?> Function(String) onSave;

  @override
  State<_SetupCard> createState() => _SetupCardState();
}

class _SetupCardState extends State<_SetupCard> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AI assistant is off', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text(
                  'The assistant answers questions about your sales, items and stock. '
                  'It needs the internet and your AI server address. Billing never needs either.',
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('aiServerUrl'),
                  controller: _ctrl,
                  decoration: InputDecoration(
                    labelText: 'AI server address',
                    hintText: 'https://your-server.vercel.app',
                    errorText: _error,
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const Key('aiServerSave'),
                    onPressed: () async {
                      final e = await widget.onSave(_ctrl.text);
                      if (mounted) setState(() => _error = e);
                    },
                    child: const Text('Turn on'),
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
