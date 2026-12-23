import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:assessly_flutter/core/brand.dart';
import 'package:assessly_flutter/core/theme.dart';
import 'package:assessly_flutter/core/widgets/app_kit.dart';

Widget _wrap(Widget child, {ThemeData? theme}) => MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 500, child: child))),
    );

void main() {
  testWidgets('StatCard and SectionCard show their content', (t) async {
    await t.pumpWidget(_wrap(const Column(children: [
      StatCard(label: 'Students', value: '128', hint: '+12 this week', icon: Icons.group_outlined),
      SectionCard(title: 'Weak topics', subtitle: 'Last 30 days', child: Text('body')),
    ])));
    expect(find.text('Students'), findsOneWidget);
    expect(find.text('128'), findsOneWidget);
    expect(find.text('+12 this week'), findsOneWidget);
    expect(find.text('Weak topics'), findsOneWidget);
    expect(find.text('body'), findsOneWidget);
  });

  testWidgets('AppProgressBar clamps the value and EmptyState shows a message', (t) async {
    await t.pumpWidget(_wrap(const Column(children: [
      AppProgressBar(label: 'Algorithms', value: 140),
      EmptyState(title: 'Nothing here', message: 'Add something first'),
    ])));
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Add something first'), findsOneWidget);
  });

  testWidgets('TrendChart renders a chart, or an empty state without data', (t) async {
    await t.pumpWidget(_wrap(const TrendChart(values: [50, 65, 80], labels: ['Mon', 'Tue', 'Wed']), theme: AppTheme.dark()));
    await t.pump();
    expect(find.byType(TrendChart), findsOneWidget);
    await t.pumpWidget(_wrap(const TrendChart(values: [], labels: [])));
    expect(find.text('No data yet'), findsOneWidget);
  });

  test('brand accent feeds the theme', () {
    expect(AppTheme.light().colorScheme.primary, Brand.accent);
    expect(AppTheme.dark().colorScheme.primary, Brand.accentDark);
  });
}
