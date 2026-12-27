import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:assessly_flutter/core/api_client.dart';
import 'package:assessly_flutter/core/theme.dart';
import 'package:assessly_flutter/features/auth/auth_state.dart';
import 'package:assessly_flutter/features/student/student_home.dart';

http.Response _json(Object b) => http.Response(jsonEncode(b), 200, headers: {'content-type': 'application/json'});

void main() {
  testWidgets('shows progress cards, trend and topic mastery from the dashboard endpoint', (t) async {
    t.view.physicalSize = const Size(1300, 2200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final client = MockClient((req) async {
      if (req.url.path == '/api/student/dashboard') {
        return _json({
          'stats': {'completed': 4, 'avgPct': 78, 'bestPct': 92, 'pending': 2},
          'trend': [
            {'title': 'Quiz one', 'pct': 60}, {'title': 'Quiz two', 'pct': 78},
          ],
          'topics': [
            {'topic': 'Kubernetes', 'answered': 5, 'correct': 1, 'accuracyPct': 20},
          ],
        });
      }
      return _json({'attendancePct': 92, 'assessments': []});
    });
    final api = ApiClient(client: client);
    final auth = AuthState(api)..user = AppUser(id: '1', email: 's@x.com', fullName: 'Asha Verma', role: 'student');
    await t.pumpWidget(MultiProvider(
      providers: [Provider<ApiClient>.value(value: api), ChangeNotifierProvider<AuthState>.value(value: auth)],
      child: MaterialApp(theme: AppTheme.light(), home: const StudentHome()),
    ));
    await t.pumpAndSettle();
    expect(find.text('Average score'), findsOneWidget);
    expect(find.text('78%'), findsOneWidget);
    expect(find.text('92%'), findsWidgets);
    expect(find.text('Kubernetes'), findsOneWidget);
    expect(find.text('No assessments assigned yet'), findsOneWidget);
  });
}
