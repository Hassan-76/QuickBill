import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../services/database_helper.dart';
import 'restaurant_tools.dart';

/// Talks to the owner's AI server (server/, ADR-007). The server holds the
/// Claude key; this app holds the data.
class AiClient {
  AiClient({required this.baseUrl, http.Client? httpClient, this.timeout = const Duration(seconds: 75)})
      : _http = httpClient ?? http.Client();

  final String baseUrl;
  final Duration timeout;
  final http.Client _http;

  /// POSTs [body] to /api/chat. Returns the decoded JSON and HTTP status.
  Future<(int, Map<String, dynamic>)> chat(Map<String, dynamic> body) async {
    final res = await _http
        .post(Uri.parse('$baseUrl/api/chat'),
            headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
        .timeout(timeout);
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      decoded = {
        'error': {'code': 'bad_response', 'message': 'The AI server sent an unreadable reply.'}
      };
    }
    return (res.statusCode, decoded);
  }
}

/// One finished answer (or a friendly failure).
class AssistantReply {
  AssistantReply({
    required this.text,
    this.toolsUsed = const [],
    this.steps = 0,
    this.costUsd,
    this.errorCode,
  });

  final String text;
  final List<String> toolsUsed;
  final int steps;
  final double? costUsd;

  /// Null when the assistant answered; otherwise a server or local error code.
  final String? errorCode;
  bool get isError => errorCode != null;
}

/// Facts the server puts in the `<context>` block.
class AssistantContext {
  AssistantContext({required this.now, required this.currency, this.restaurant});
  final DateTime now;
  final String currency;
  final String? restaurant;

  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  Map<String, Object?> toJson() {
    String two(int v) => v.toString().padLeft(2, '0');
    return {
      'today': '${now.year}-${two(now.month)}-${two(now.day)}',
      'weekday': _days[now.weekday - 1],
      'time': '${two(now.hour)}:${two(now.minute)}',
      'currency': currency.trim().isEmpty ? 'Rs.' : currency.trim(),
      'restaurant': restaurant,
    };
  }
}

/// Runs the agent loop on this PC: send the conversation, run any tools the
/// model asks for against local SQLite, send the results back, repeat until
/// it answers. The server keeps no state, so the conversation lives here.
class Assistant {
  Assistant({
    required this.client,
    required this.tools,
    required this.licenseString,
    required this.context,
    this.maxSteps = 8,
    this.maxHistoryMessages = 40,
    this.maxHistoryBytes = 200 * 1024,
  });

  final AiClient client;
  final RestaurantTools tools;
  final Future<String?> Function() licenseString;
  final AssistantContext Function() context;
  final int maxSteps;
  final int maxHistoryMessages;

  /// Start a fresh conversation once the stored history passes this many
  /// bytes of JSON, so a request stays under the server's 256 KB limit.
  final int maxHistoryBytes;

  /// Raw API messages. Assistant content is kept exactly as received
  /// (thinking and fallback blocks included); the API requires that.
  final List<Map<String, dynamic>> _messages = [];

  /// Context fixed for one conversation so the server's cached prefix holds.
  Map<String, Object?>? _context;

  int get historyLength => _messages.length;

  void reset() {
    _messages.clear();
    _context = null;
  }

  Future<AssistantReply> ask(String question) => _ask(question, allowRetry: true);

  Future<AssistantReply> _ask(String question, {required bool allowRetry}) async {
    final q = question.trim();
    if (q.isEmpty) return AssistantReply(text: 'Type a question first.', errorCode: 'empty');
    final started = DateTime.now();
    final license = await licenseString();
    if (license == null || license.isEmpty) {
      return _fail(q, started, 'missing_license',
          'The AI assistant needs an activated licence on this computer.');
    }
    if (_messages.length >= maxHistoryMessages) reset();
    if (_messages.isNotEmpty &&
        utf8.encode(jsonEncode(_messages)).length > maxHistoryBytes) {
      reset();
    }
    final fresh = context().toJson();
    // Past midnight "today" must move on. A new context costs one cache miss.
    if (_context != null && _context!['today'] != fresh['today']) _context = null;
    _context ??= fresh;

    final turnStart = _messages.length;
    _messages.add({'role': 'user', 'content': q});
    final used = <String>[];
    var steps = 0;
    double cost = 0;
    final tokens = {'input': 0, 'output': 0, 'cache_read': 0, 'cache_write': 0};
    String? model;

    try {
      while (true) {
        if (steps >= maxSteps) {
          _rollback(turnStart);
          return _fail(q, started, 'too_many_steps',
              'That question needed too many steps. Try asking it in a simpler way.',
              tools: used, steps: steps, cost: cost, tokens: tokens, model: model);
        }
        steps++;
        final (status, body) = await client.chat({
          'license': license,
          'context': _context,
          'messages': _messages,
        });
        if (status != 200) {
          _rollback(turnStart);
          final err = (body['error'] as Map?) ?? const {};
          final code = err['code'] as String?;
          // The history grew too big for the server: start over with just
          // this question instead of failing every later one.
          // The same goes for a history the server or Claude won't accept,
          // but only on the first step. Never after a suggestion was filed,
          // because asking again would file it twice.
          if (allowRetry &&
              turnStart > 0 &&
              !used.any((t) => t.startsWith('propose_')) &&
              (code == 'too_large' ||
                  code == 'conversation_too_long' ||
                  (steps == 1 &&
                      (code == 'invalid_messages' ||
                          code == 'ai_rejected_request')))) {
            reset();
            return _ask(q, allowRetry: false);
          }
          return _fail(q, started, code ?? 'http_$status',
              (err['message'] as String?) ?? 'The AI server returned an error ($status).',
              tools: used, steps: steps, cost: cost, tokens: tokens, model: model);
        }

        model = body['model'] as String?;
        cost += (body['cost_usd'] as num?)?.toDouble() ?? 0;
        final usage = (body['usage'] as Map?) ?? const {};
        tokens['input'] = tokens['input']! + ((usage['input_tokens'] as num?)?.toInt() ?? 0);
        tokens['output'] = tokens['output']! + ((usage['output_tokens'] as num?)?.toInt() ?? 0);
        tokens['cache_read'] = tokens['cache_read']! + ((usage['cache_read_input_tokens'] as num?)?.toInt() ?? 0);
        tokens['cache_write'] = tokens['cache_write']! + ((usage['cache_creation_input_tokens'] as num?)?.toInt() ?? 0);

        final content = (body['content'] as List?)?.cast<dynamic>() ?? const [];
        final stop = body['stop_reason'] as String?;

        if (stop == 'refusal') {
          _rollback(turnStart);
          return _fail(q, started, 'refusal',
              "The assistant can't help with that question. Try asking about sales, items, stock or deals.",
              tools: used, steps: steps, cost: cost, tokens: tokens, model: model);
        }

        final text = content
            .whereType<Map>()
            .where((b) => b['type'] == 'text')
            .map((b) => b['text'] as String)
            .join('\n')
            .trim();
        // Only a complete turn may stay in the history. A reply with no
        // answer, or one cut off in the middle of a tool call, would make the
        // server reject every later question.
        if (stop != 'tool_use' &&
            (text.isEmpty ||
                content.any((b) => b is Map && b['type'] == 'tool_use'))) {
          _rollback(turnStart);
          return _fail(q, started, 'no_answer',
              'The assistant did not finish its answer. Please ask again.',
              tools: used, steps: steps, cost: cost, tokens: tokens, model: model);
        }

        _messages.add({'role': 'assistant', 'content': content});

        if (stop == 'tool_use') {
          final results = <Map<String, dynamic>>[];
          for (final block in content) {
            if (block is! Map || block['type'] != 'tool_use') continue;
            final name = block['name'] as String;
            used.add(name);
            results.add(await _runTool(block['id'] as String, name,
                (block['input'] as Map?)?.cast<String, dynamic>() ?? {}));
          }
          if (results.isEmpty) {
            _rollback(turnStart);
            return _fail(q, started, 'bad_response', 'The assistant asked for a tool but named none.',
                tools: used, steps: steps, cost: cost, tokens: tokens, model: model);
          }
          _messages.add({'role': 'user', 'content': results});
          continue;
        }

        final note = stop == 'max_tokens' ? '\n\n(The answer was cut short.)' : '';
        await _log(q, started, 'ok', used, steps, cost, tokens, model);
        return AssistantReply(
            text: text + note, toolsUsed: used, steps: steps, costUsd: cost);
      }
    } on TimeoutException {
      _rollback(turnStart);
      return _fail(q, started, 'timeout', 'The AI server took too long. Billing is not affected; try again.',
          tools: used, steps: steps, cost: cost, tokens: tokens, model: model);
    } catch (e) {
      _rollback(turnStart);
      return _fail(q, started, 'unreachable',
          "Couldn't reach the AI server at ${client.baseUrl}. Check the server address and the internet "
          'connection. Billing works normally without it.',
          tools: used, steps: steps, cost: cost, tokens: tokens, model: model);
    }
  }

  Future<Map<String, dynamic>> _runTool(String id, String name, Map<String, dynamic> input) async {
    try {
      final result = await tools.run(name, input);
      return {'type': 'tool_result', 'tool_use_id': id, 'content': jsonEncode(result)};
    } on ToolInputError catch (e) {
      return {'type': 'tool_result', 'tool_use_id': id, 'content': 'Error: ${e.message}', 'is_error': true};
    } catch (e) {
      return {
        'type': 'tool_result',
        'tool_use_id': id,
        'content': 'Error: the app could not read this data.',
        'is_error': true,
      };
    }
  }

  void _rollback(int turnStart) {
    if (_messages.length > turnStart) _messages.removeRange(turnStart, _messages.length);
  }

  Future<AssistantReply> _fail(String q, DateTime started, String code, String message,
      {List<String> tools = const [],
      int steps = 0,
      double cost = 0,
      Map<String, int>? tokens,
      String? model}) async {
    await _log(q, started, code, tools, steps, cost, tokens ?? const {}, model);
    return AssistantReply(text: message, toolsUsed: tools, steps: steps, costUsd: cost, errorCode: code);
  }

  Future<void> _log(String q, DateTime started, String outcome, List<String> used, int steps,
      double cost, Map<String, int> tokens, String? model) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.insert('ai_log', {
        'created_at': started.toIso8601String(),
        'kind': 'ask',
        'question': q,
        'tools': used.join(','),
        'steps': steps,
        'input_tokens': tokens['input'] ?? 0,
        'output_tokens': tokens['output'] ?? 0,
        'cache_read_tokens': tokens['cache_read'] ?? 0,
        'cache_write_tokens': tokens['cache_write'] ?? 0,
        'cost_usd': cost,
        'model': model,
        'outcome': outcome,
        'ms': DateTime.now().difference(started).inMilliseconds,
      });
    } catch (_) {
      // Logging must never break the assistant.
    }
  }
}
