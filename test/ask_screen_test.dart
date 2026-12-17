import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:quickbill/ai/assistant.dart';
import 'package:quickbill/ai/restaurant_tools.dart';
import 'package:quickbill/providers/settings_provider.dart';
import 'package:quickbill/screens/ask_screen.dart';
import 'package:quickbill/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/test_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(useFreshTestDatabase);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.resetForTesting();
  });

  Widget wrap(SettingsProvider settings, Widget child) => ChangeNotifierProvider.value(
        value: settings,
        child: MaterialApp(home: Scaffold(body: child)),
      );

  testWidgets('with no server set, shows the setup card and rejects plain http', (tester) async {
    final settings = SettingsProvider();
    await tester.pumpWidget(wrap(settings, AskScreen(restaurantName: 'Test', pendingCount: () async => 0)));
    await tester.pump();
    expect(find.text('AI assistant is off'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('aiServerUrl')), 'http://example.com');
    await tester.tap(find.byKey(const Key('aiServerSave')));
    await tester.pumpAndSettle();
    expect(find.textContaining('https://'), findsWidgets);
    expect(settings.aiEnabled, isFalse);

    await tester.enterText(find.byKey(const Key('aiServerUrl')), 'https://ai.example.com/');
    await tester.tap(find.byKey(const Key('aiServerSave')));
    await tester.pumpAndSettle();
    expect(settings.aiServerUrl, 'https://ai.example.com');
    expect(find.byKey(const Key('askInput')), findsOneWidget);
    expect(find.textContaining('never sent'), findsOneWidget);
  });

  testWidgets('asks a question and shows the answer with the tools it checked', (tester) async {
    final client = MockClient((req) async {
      final body = jsonDecode(req.body) as Map;
      final msgs = body['messages'] as List;
      final reply = msgs.length == 1
          ? {
              'content': [
                {'type': 'tool_use', 'id': 't1', 'name': 'sales_summary', 'input': {'start_date': '2026-12-17', 'end_date': '2026-12-17'}}
              ],
              'stop_reason': 'tool_use',
            }
          : {
              'content': [
                {'type': 'text', 'text': 'Aaj abhi tak koi order nahi hua.'}
              ],
              'stop_reason': 'end_turn',
            };
      return http.Response(jsonEncode({...reply, 'model': 'm', 'usage': {}, 'cost_usd': 0.01}), 200);
    });
    final assistant = Assistant(
      client: AiClient(baseUrl: 'https://ai.test', httpClient: client),
      tools: RestaurantTools(),
      licenseString: () async => 'L.S',
      context: () => AssistantContext(now: DateTime(2026, 12, 17, 20), currency: 'Rs.'),
    );
    await tester.pumpWidget(wrap(SettingsProvider(), AskScreen(restaurantName: 'Test', assistantOverride: assistant, pendingCount: () async => 0)));
    await tester.pump();
    expect(find.text('Ask your restaurant'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('How much did we sell today?'));
      await tester.pump();
      for (var i = 0; i < 50 && find.textContaining('koi order').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('How much did we sell today?'), findsOneWidget);
    expect(find.text('Aaj abhi tak koi order nahi hua.'), findsOneWidget);
    expect(find.text('Checked: sales summary'), findsOneWidget);
  });
}
