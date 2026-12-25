import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:assessly_flutter/core/api_client.dart';
import 'package:assessly_flutter/core/theme.dart';
import 'package:assessly_flutter/features/auth/auth_state.dart';
import 'package:assessly_flutter/features/teacher/teacher_api.dart';
import 'package:assessly_flutter/features/teacher/teacher_dashboard.dart';
import 'package:assessly_flutter/features/teacher/teacher_home.dart';

http.Response _json(Object b, [int s = 200]) =>
    http.Response(jsonEncode(b), s, headers: {'content-type': 'application/json'});

const _klass = {
  'id': 'b1', 'name': 'CSE 2026', 'section': 'A', 'year': 2026, 'courseName': 'Data Structures',
  'studentCount': 40, 'submissions': 25, 'avgPct': 72.5,
};

MockClient _mock(List<http.Request> log) => MockClient((req) async {
      log.add(req);
      final p = req.url.path;
      if (p == '/api/teacher/dashboard') {
        return _json({
          'stats': {'students': 40, 'assessments': 3, 'published': 2, 'submissions': 25, 'avgPct': 72.5, 'passRate': 88},
          'trend': [
            {'assessmentId': 'a1', 'title': 'DevOps Quiz', 'avgPct': 70, 'submissions': 10},
            {'assessmentId': 'a2', 'title': 'Docker Basics', 'avgPct': 75, 'submissions': 15},
          ],
          'weakTopics': [
            {'topic': 'Networking', 'answered': 20, 'correct': 6, 'accuracyPct': 30},
          ],
          'classes': [_klass],
        });
      }
      if (p == '/api/teacher/classes') return _json({'classes': [_klass]});
      return _json({});
    });

Widget _wrap(MockClient c, Widget home) {
  final api = ApiClient(client: c);
  final auth = AuthState(api)..user = AppUser(id: 't1', email: 't@x.com', fullName: 'Tina Teacher', role: 'teacher');
  return MultiProvider(
    providers: [Provider<ApiClient>.value(value: api), ChangeNotifierProvider<AuthState>.value(value: auth)],
    child: MaterialApp(theme: AppTheme.light(), home: home),
  );
}

void _big(WidgetTester t) {
  t.view.physicalSize = const Size(1300, 2200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

void main() {
  testWidgets('dashboard shows stats, weak topics and class comparison', (t) async {
    _big(t);
    final api = ApiClient(client: _mock([]));
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: TeacherDashboard(api: TeacherApi(api), name: 'Tina Teacher')),
    ));
    await t.pumpAndSettle();
    expect(find.text('Welcome, Tina Teacher'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.text('72.5%'), findsOneWidget);
    expect(find.text('88%'), findsOneWidget);
    expect(find.text('Networking (6/20)'), findsOneWidget);
    expect(find.textContaining('40 students, 25 submissions'), findsOneWidget);
  });

  testWidgets('choosing a class reloads the dashboard for that class', (t) async {
    _big(t);
    final log = <http.Request>[];
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: TeacherDashboard(api: TeacherApi(ApiClient(client: _mock(log))), name: 'Tina')),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('class-selector')));
    await t.pumpAndSettle();
    await t.tap(find.text('CSE 2026 - A').last);
    await t.pumpAndSettle();
    expect(log.last.url.queryParameters['batchId'], 'b1');
  });

  testWidgets('the classes page lists a card per class', (t) async {
    _big(t);
    await t.pumpWidget(_wrap(_mock([]), const TeacherHome(initialPage: 2)));
    await t.pumpAndSettle();
    expect(find.text('Your classes'), findsOneWidget);
    expect(find.text('CSE 2026 - A'), findsOneWidget);
    expect(find.text('40 students'), findsOneWidget);
  });
}
