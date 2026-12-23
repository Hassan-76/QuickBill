import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quickbill/ai/assistant.dart';
import 'package:quickbill/ai/restaurant_tools.dart';
import 'package:quickbill/ai/suggestions.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

Map<String, dynamic> _reply(List<Map<String, dynamic>> content, String stop, {double cost = 0.01}) => {
      'content': content,
      'stop_reason': stop,
      'model': 'claude-opus-5-5',
      'usage': {'input_tokens': 10, 'output_tokens': 5, 'cache_read_input_tokens': 100, 'cache_creation_input_tokens': 0},
      'cost_usd': cost,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  late List<Map<String, dynamic>> sent;

  Assistant make(List<(int, Map<String, dynamic>)> replies, {String? license = 'LIC.SIG'}) {
    sent = [];
    var i = 0;
    final client = MockClient((req) async {
      sent.add(jsonDecode(req.body) as Map<String, dynamic>);
      final (status, body) = replies[i++];
      return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
    });
    return Assistant(
      client: AiClient(baseUrl: 'https://ai.test', httpClient: client),
      tools: RestaurantTools(now: () => DateTime(2026, 12, 17, 21)),
      licenseString: () async => license,
      context: () => AssistantContext(now: DateTime(2026, 12, 17, 21, 5), currency: 'Rs. ', restaurant: 'Test Cafe'),
    );
  }

  final thinking = {'type': 'thinking', 'thinking': '', 'signature': 'sig-123'};
  final toolUse = {
    'type': 'tool_use',
    'id': 'toolu_1',
    'name': 'sales_summary',
    'input': {'start_date': '2026-12-17', 'end_date': '2026-12-17'},
  };

  test('runs the tool loop: tool on this PC, result sent back, answer returned', () async {
    final a = make([
      (200, _reply([thinking, toolUse], 'tool_use')),
      (200, _reply([{'type': 'text', 'text': 'Aaj 0 orders hue.'}], 'end_turn')),
    ]);
    final r = await a.ask('Aaj kitni sale hui?');
    expect(r.isError, isFalse);
    expect(r.text, 'Aaj 0 orders hue.');
    expect(r.toolsUsed, ['sales_summary']);
    expect(r.steps, 2);
    expect(r.costUsd, closeTo(0.02, 1e-9));

    expect(sent[0]['license'], 'LIC.SIG');
    expect(sent[0]['context'], {
      'today': '2026-12-17', 'weekday': 'Thursday', 'time': '21:05', 'currency': 'Rs.', 'restaurant': 'Test Cafe',
    });
    final second = (sent[1]['messages'] as List).cast<Map>();
    expect(second, hasLength(3));
    expect(second[1]['content'], [thinking, toolUse], reason: 'assistant content echoed unchanged');
    final result = (second[2]['content'] as List).single as Map;
    expect(result['tool_use_id'], 'toolu_1');
    expect(jsonDecode(result['content'] as String)['orders'], 0);
  });

  test('keeps the conversation for follow-up questions, with the same context', () async {
    final a = make([
      (200, _reply([{'type': 'text', 'text': 'One'}], 'end_turn')),
      (200, _reply([{'type': 'text', 'text': 'Two'}], 'end_turn')),
    ]);
    await a.ask('first');
    await a.ask('and yesterday?');
    expect((sent[1]['messages'] as List), hasLength(3));
    expect(sent[1]['context'], sent[0]['context']);
  });

  test('bad tool input goes back as an error result, not a crash', () async {
    final a = make([
      (200, _reply([{...toolUse, 'input': {'start_date': 'yesterday', 'end_date': 'today'}}], 'tool_use')),
      (200, _reply([{'type': 'text', 'text': 'Sorry'}], 'end_turn')),
    ]);
    await a.ask('q');
    final result = ((sent[1]['messages'] as List).last['content'] as List).single as Map;
    expect(result['is_error'], isTrue);
    expect(result['content'], contains('start_date'));
  });

  test('an unfinished reply is left out, so the next question still works', () async {
    for (final (content, stop) in [
      (<Map<String, dynamic>>[], 'end_turn'),
      ([thinking], 'max_tokens'),
      ([{'type': 'text', 'text': 'Let me check'}, toolUse], 'max_tokens'),
    ]) {
      final a = make([
        (200, _reply([{'type': 'text', 'text': 'One'}], 'end_turn')),
        (200, _reply(content, stop)),
        (200, _reply([{'type': 'text', 'text': 'Three'}], 'end_turn')),
      ]);
      await a.ask('q1');
      expect((await a.ask('q2')).errorCode, 'no_answer');
      expect((await a.ask('q3')).text, 'Three');
      final last = (sent[2]['messages'] as List).cast<Map>();
      expect(last.map((m) => m['content']), isNot(contains('q2')));
      expect(last, hasLength(3));
    }
  });

  test('a history the server rejects is dropped and the question asked again', () async {
    final a = make([
      (200, _reply([{'type': 'text', 'text': 'One'}], 'end_turn')),
      (400, {'error': {'code': 'invalid_messages', 'message': 'no'}}),
      (200, _reply([{'type': 'text', 'text': 'Two'}], 'end_turn')),
    ]);
    await a.ask('q1');
    expect((await a.ask('q2')).text, 'Two');
    expect((sent[2]['messages'] as List).single['content'], 'q2');
  });

  test('a suggestion is never filed twice when the conversation gets too big', () async {
    final propose = {
      'type': 'tool_use', 'id': 'toolu_9', 'name': 'propose_price_change',
      'input': {'item_id': '1', 'new_price': 700, 'reason': 'r'},
    };
    final a = make([
      (200, _reply([{'type': 'text', 'text': 'hi'}], 'end_turn')),
      (200, _reply([propose], 'tool_use')),
      (413, {'error': {'code': 'too_large', 'message': 'Too large'}}),
    ]);
    await a.ask('hello');
    expect((await a.ask('raise zinger to 700')).errorCode, 'too_large');
    expect(sent, hasLength(3));
    expect(await SuggestionRepository.pendingCount(), 1);
  });

  test('a server error is shown and the turn is undone', () async {
    final a = make([
      (429, {'error': {'code': 'daily_limit', 'message': "Today's AI limit is used up."}}),
      (200, _reply([{'type': 'text', 'text': 'ok'}], 'end_turn')),
    ]);
    final r = await a.ask('q1');
    expect(r.errorCode, 'daily_limit');
    expect(r.text, contains('limit'));
    expect(a.historyLength, 0);
    await a.ask('q2');
    expect((sent[1]['messages'] as List).single['content'], 'q2');
  });

  test('a refusal is explained and dropped from the history', () async {
    final a = make([(200, _reply([], 'refusal'))]);
    final r = await a.ask('something odd');
    expect(r.errorCode, 'refusal');
    expect(a.historyLength, 0);
  });

  test('without a licence nothing is sent', () async {
    final a = make([], license: null);
    final r = await a.ask('q');
    expect(r.errorCode, 'missing_license');
    expect(sent, isEmpty);
  });

  test('stops after too many tool steps', () async {
    final a = make(List.generate(8, (_) => (200, _reply([toolUse], 'tool_use'))));
    final r = await a.ask('loop');
    expect(r.errorCode, 'too_many_steps');
    expect(sent, hasLength(8));
    expect(a.historyLength, 0);
  });

  test('network failure: friendly message, billing unaffected', () async {
    final a = Assistant(
      client: AiClient(baseUrl: 'https://ai.test', httpClient: MockClient((_) async => throw http.ClientException('offline'))),
      tools: RestaurantTools(),
      licenseString: () async => 'L.S',
      context: () => AssistantContext(now: DateTime(2026, 12, 17), currency: 'Rs.'),
    );
    final r = await a.ask('q');
    expect(r.errorCode, 'unreachable');
    expect(r.text, contains('Billing works normally'));
    expect(r.text, contains('https://ai.test'), reason: 'names the address it tried');
  });

  test('every run is logged on this PC with tools, tokens and cost', () async {
    final a = make([
      (200, _reply([toolUse], 'tool_use')),
      (200, _reply([{'type': 'text', 'text': 'done'}], 'end_turn')),
    ]);
    await a.ask('Aaj kitni sale hui?');
    final db = await DatabaseHelper.instance.database;
    final row = (await db.query('ai_log')).single;
    expect(row['question'], 'Aaj kitni sale hui?');
    expect(row['tools'], 'sales_summary');
    expect(row['steps'], 2);
    expect(row['cache_read_tokens'], 200);
    expect(row['outcome'], 'ok');
  });
}
