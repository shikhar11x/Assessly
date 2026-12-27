import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:assessly_flutter/core/api_client.dart';
import 'package:assessly_flutter/core/theme.dart';
import 'package:assessly_flutter/features/student/exam_page.dart';

http.Response _json(Map<String, dynamic> b) => http.Response(jsonEncode(b), 200, headers: {'content-type': 'application/json'});

List<Map<String, dynamic>> _questions() => [
      {'id': 'q1', 'type': 'msq', 'prompt': 'Pick the tools', 'options': ['A1', 'B1', 'C1'], 'marks': 2, 'sampleCases': []},
      {'id': 'q2', 'type': 'fill_blank', 'prompt': 'Fill it', 'options': null, 'marks': 1, 'sampleCases': []},
      {'id': 'q3', 'type': 'numeric', 'prompt': 'Pi?', 'options': null, 'marks': 1, 'sampleCases': []},
      {'id': 'q4', 'type': 'truefalse', 'prompt': 'Is it true?', 'options': ['True', 'False'], 'marks': 1, 'sampleCases': []},
    ];

MockClient _mock(List<http.Request> log) => MockClient((req) async {
      log.add(req);
      if (req.method == 'GET') {
        return _json({
          'attempt': {'id': 'att1', 'status': 'in_progress', 'remainingSeconds': 1800, 'tabSwitches': 0},
          'questions': _questions(),
          'answers': [],
        });
      }
      if (req.method == 'PUT') return _json({'saved': true, 'remainingSeconds': 1800});
      return _json({});
    });

Future<void> _open(WidgetTester t, List<http.Request> log, {Size size = const Size(800, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(Provider<ApiClient>.value(
    value: ApiClient(client: _mock(log)),
    child: MaterialApp(theme: AppTheme.light(), home: const ExamPage(attemptId: 'att1')),
  ));
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _wait(WidgetTester t, [int ms = 1200]) async {
  await t.pump(Duration(milliseconds: ms));
  await t.pump(const Duration(milliseconds: 50));
}

Map<String, dynamic> _lastPut(List<http.Request> log) =>
    jsonDecode(log.lastWhere((r) => r.method == 'PUT').body) as Map<String, dynamic>;

void main() {
  testWidgets('multiple select saves the list of chosen options', (t) async {
    final log = <http.Request>[];
    await _open(t, log);
    await t.tap(find.byKey(const Key('opt-0')));
    await _wait(t, 100);
    await t.tap(find.byKey(const Key('opt-2')));
    await _wait(t, 100);
    expect(_lastPut(log)['selectedOptions'], [0, 2]);
    await t.tap(find.byKey(const Key('opt-0')));
    await _wait(t, 100);
    expect(_lastPut(log)['selectedOptions'], [2]);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('fill in the blank and numeric save typed text after a pause', (t) async {
    final log = <http.Request>[];
    await _open(t, log);
    await t.tap(find.byKey(const Key('nav-1')));
    await _wait(t, 100);
    await t.enterText(find.byKey(const Key('text-answer')), 'docker');
    await _wait(t);
    expect(_lastPut(log)['textAnswer'], 'docker');
    await t.tap(find.byKey(const Key('nav-2')));
    await _wait(t, 100);
    await t.enterText(find.byKey(const Key('text-answer')), '3.14');
    await _wait(t);
    expect(_lastPut(log)['textAnswer'], '3.14');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Clear Response empties the answer and saves it', (t) async {
    final log = <http.Request>[];
    await _open(t, log);
    await t.tap(find.byKey(const Key('nav-3')));
    await _wait(t, 100);
    await t.tap(find.byKey(const Key('opt-1')));
    await _wait(t, 100);
    expect(_lastPut(log)['selectedOption'], 1);
    await t.tap(find.byKey(const Key('clear')));
    await _wait(t, 100);
    expect(_lastPut(log)['selectedOption'], isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('wide screens show the palette and Exam Summary counts', (t) async {
    final log = <http.Request>[];
    await _open(t, log, size: const Size(1400, 900));
    expect(find.text('Exam Summary'), findsOneWidget);
    expect(find.text('Question palette'), findsOneWidget);
    await t.tap(find.byKey(const Key('opt-1')));
    await _wait(t, 100);
    await t.tap(find.byKey(const Key('nav-1')));
    await _wait(t, 100);
    // q1 answered, q2 visited but unanswered, q3 and q4 not visited
    expect(find.text('Answered'), findsWidgets);
    expect(find.text('Not visited'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
