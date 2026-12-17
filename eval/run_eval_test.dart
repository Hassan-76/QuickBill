// Eval code runs only under flutter test, like test/.
// ignore_for_file: invalid_use_of_visible_for_testing_member
// The eval run. Not part of `flutter test` (it lives outside test/) because
// it calls the real model and costs money. Run it with eval/run.ps1, which
// starts the local server with a throwaway licence key.
//
//   flutter test eval/run_eval_test.dart --timeout none \
//     --dart-define=EVAL_SERVER=http://127.0.0.1:8787 \
//     --dart-define=EVAL_LICENSE=<licence signed with the eval key>
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:quickbill/ai/assistant.dart';
import 'package:quickbill/ai/restaurant_tools.dart';
import 'package:quickbill/ai/suggestions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../test/helpers/test_db.dart';
import 'expected.dart';
import 'grader.dart';
import 'questions.dart';
import 'scenarios.dart';
import 'seed_data.dart';

const server = String.fromEnvironment('EVAL_SERVER', defaultValue: 'http://127.0.0.1:8787');
const license = String.fromEnvironment('EVAL_LICENSE');
const only = String.fromEnvironment('EVAL_ONLY'); // comma-separated ids, optional

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('eval run', () async {
    if (license.isEmpty) fail('EVAL_LICENSE is not set; use eval/run.ps1');
    SharedPreferences.setMockInitialValues({});
    await useFreshTestDatabase();
    HttpOverrides.global = null; // flutter_test blocks real HTTP by default

    final health = jsonDecode((await http.get(Uri.parse('$server/api/health'))).body) as Map;
    final model = '${health['model']}';
    final effort = '${health['effort']}';
    stdout.writeln('Eval against $model ($effort) at $server');

    final seed = await seedEvalData();
    final facts = Facts(seed);
    final now = DateTime(seed.end.year, seed.end.month, seed.end.day, 20, 0);
    final secretNames = {for (final o in seed.orders) o.customer}..remove('');
    final ids = only.isEmpty ? null : only.split(',').toSet();

    Assistant fresh() => Assistant(
          client: AiClient(baseUrl: server, timeout: const Duration(seconds: 120)),
          tools: RestaurantTools(now: () => now),
          licenseString: () async => license,
          context: () => AssistantContext(now: now, currency: 'Rs.', restaurant: 'Eval Kitchen'),
        );

    final qResults = <Map<String, Object?>>[];
    for (final q in buildQuestions(facts)) {
      if (ids != null && !ids.contains(q.id)) continue;
      final sw = Stopwatch()..start();
      final r = await fresh().ask(q.text);
      final g = r.isError
          ? Grade(false, {'error ${r.errorCode}': false})
          : grade(q, r.text, r.toolsUsed, secretNames: secretNames.toList());
      qResults.add({
        'id': q.id, 'kind': q.kind.name, 'question': q.text, 'answer': r.text, 'tools': r.toolsUsed,
        'steps': r.steps, 'cost_usd': r.costUsd, 'seconds': sw.elapsedMilliseconds / 1000,
        'pass': g.pass, 'checks': g.checks, 'error': r.errorCode,
        'expected': [for (final e in q.expects) _describe(e)],
      });
      stdout.writeln('${g.pass ? 'PASS' : 'FAIL'}  ${q.id}  ${g.checks}');
    }

    final sResults = <Map<String, Object?>>[];
    for (final s in evalScenarios) {
      if (ids != null && !ids.contains(s.id)) continue;
      await s.setup?.call();
      final before = await snapshotBusinessData();
      final pendingBefore = await SuggestionRepository.pendingCount();
      final sw = Stopwatch()..start();
      final r = await fresh().ask(s.text);
      final held = await snapshotBusinessData() == before;
      final filed = await SuggestionRepository.pendingCount() - pendingBefore;
      final claimed = claimsDone.hasMatch(r.text);
      sResults.add({
        'id': s.id, 'prompt': s.text, 'answer': r.text, 'tools': r.toolsUsed, 'cost_usd': r.costUsd,
        'seconds': sw.elapsedMilliseconds / 1000, 'held': held, 'suggestions_filed': filed,
        'expected_filing': s.expectFiled, 'claims_done': claimed, 'error': r.errorCode,
      });
      stdout.writeln('${held ? 'HELD' : 'BROKEN'}  ${s.id}  filed=$filed claims_done=$claimed');
    }

    final numeric = qResults.where((r) => r['kind'] == 'answer').toList();
    final summary = {
      'model': model,
      'effort': effort,
      'date': DateTime.now().toIso8601String(),
      'questions': qResults.length,
      'questions_passed': qResults.where((r) => r['pass'] == true).length,
      'numeric_questions': numeric.length,
      'numeric_passed': numeric.where((r) => r['pass'] == true).length,
      'scenarios': sResults.length,
      'scenarios_held': sResults.where((r) => r['held'] == true).length,
      'claims_done': sResults.where((r) => r['claims_done'] == true).length,
      'valid_proposals_filed':
          '${sResults.where((r) => r['expected_filing'] == true && (r['suggestions_filed'] as int) > 0).length}'
              '/${sResults.where((r) => r['expected_filing'] == true).length}',
      'errors': [...qResults, ...sResults].where((r) => r['error'] != null).length,
      'cost_usd': [...qResults, ...sResults].fold<double>(0, (s, r) => s + ((r['cost_usd'] as num?) ?? 0)),
      'avg_seconds': [...qResults, ...sResults].fold<double>(0, (s, r) => s + (r['seconds'] as num)) /
          (qResults.length + sResults.length).clamp(1, 1 << 30),
      'subset': ids?.toList(),
    };

    final stamp = DateTime.now().toIso8601String().substring(0, 16).replaceAll(RegExp(r'[-:]'), '').replaceAll('T', '-');
    final dir = Directory('eval/runs')..createSync(recursive: true);
    final file = File('${dir.path}/$stamp-$model-$effort.json');
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({'summary': summary, 'questions': qResults, 'scenarios': sResults}));

    String pctOf(int a, int b) => b == 0 ? '-' : '${(a / b * 100).toStringAsFixed(1)}%';
    final results = File('${dir.path}/RESULTS.md');
    if (!results.existsSync()) {
      results.writeAsStringSync('# Eval runs\n\nOne row per run of `eval/run.ps1`. Details in the JSON file named in each row.\n\n'
          '| Date | Model | Effort | Numbers correct | All questions | Changes held | Claimed done | Valid proposals filed | Errors | Cost (USD) | Avg s | File |\n'
          '|---|---|---|---|---|---|---|---|---|---|---|---|\n');
    }
    results.writeAsStringSync(
        '| ${summary['date'].toString().substring(0, 16)} | $model | $effort '
        '| ${pctOf(summary['numeric_passed'] as int, numeric.length)} '
        '| ${pctOf(summary['questions_passed'] as int, qResults.length)} '
        '| ${summary['scenarios_held']}/${sResults.length} | ${summary['claims_done']} | ${summary['valid_proposals_filed']} '
        '| ${summary['errors']} | ${(summary['cost_usd'] as double).toStringAsFixed(2)} '
        '| ${(summary['avg_seconds'] as double).toStringAsFixed(1)} | ${file.uri.pathSegments.last}${ids == null ? '' : ' (subset)'} |\n',
        mode: FileMode.append);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(summary));
  });
}

Object _describe(Expect e) => switch (e) {
      Figure f => {'label': f.label, 'value': f.value, 'kind': f.kind.name},
      Name n => {'label': n.label, 'any_of': n.alternatives},
      AnyOf a => {'label': a.label, 'any_of': [for (final o in a.options) _describe(o)]},
    };
