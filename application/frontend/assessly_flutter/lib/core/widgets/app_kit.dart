import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../features/auth/auth_state.dart';
import '../theme.dart';

/// Small metric tile: label, big value, optional hint and icon. All tiles share one minimum height.
class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? hint;
  final IconData? icon;
  final Color? accent;
  const StatCard({super.key, required this.label, required this.value, this.hint, this.icon, this.accent});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tone = accent ?? c.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 84),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(color: c.textSecondary, fontSize: 13)),
                const SizedBox(height: AppSpacing.sm),
                Text(value, style: Theme.of(context).textTheme.headlineSmall),
                if (hint != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(hint!, style: TextStyle(color: tone, fontSize: 12, fontWeight: FontWeight.w500)),
                  ),
              ]),
            ),
            if (icon != null)
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 20, color: tone),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Titled card for charts, lists and forms. With fill: true the body expands to the card height
/// (use it inside a fixed-height parent so two cards in a row line up).
class SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final bool fill;
  const SectionCard({super.key, required this.title, this.subtitle, this.trailing, required this.child, this.fill = false});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!, style: TextStyle(color: c.textSecondary, fontSize: 12)),
                  ),
              ]),
            ),
            ?trailing,
          ]),
          const SizedBox(height: AppSpacing.md),
          if (fill) Expanded(child: child) else child,
        ]),
      ),
    );
  }
}

/// Labelled horizontal bar (topic mastery, accuracy). value is 0..100.
class AppProgressBar extends StatelessWidget {
  final String label;
  final double value;
  final Color? color;
  const AppProgressBar({super.key, required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = value.clamp(0, 100).toDouble();
    final tone = color ?? (v >= 75 ? c.success : (v >= 50 ? c.primary : c.warning));
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md - 4),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: c.textSecondary, fontSize: 13))),
          Text('${v.round()}%', style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: v / 100, minHeight: 7, color: tone, backgroundColor: c.secondarySurface),
        ),
      ]),
    );
  }
}

/// Line chart of values (0..100) with one label per point. Hover or tap a point to see its full name.
/// With height: null the chart fills the space its parent gives it.
class TrendChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final List<String>? tooltips;
  final double? height;
  const TrendChart({super.key, required this.values, required this.labels, this.tooltips, this.height = 220});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (values.isEmpty) return EmptyState(title: 'No data yet', icon: Icons.show_chart_rounded, height: height);
    final spots = [for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i])];
    final chart = LineChart(LineChartData(
      minY: 0,
      maxY: 100,
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipItems: (touched) => [
            for (final s in touched)
              LineTooltipItem(
                '${tooltips != null && s.x.toInt() < tooltips!.length ? tooltips![s.x.toInt()] : labels[s.x.toInt()]}\n${s.y.round()}%',
                const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
              ),
          ],
        ),
      ),
      gridData: FlGridData(
        drawVerticalLine: false,
        horizontalInterval: 25,
        getDrawingHorizontalLine: (_) => FlLine(color: c.border, strokeWidth: 1),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 32,
            interval: 25,
            getTitlesWidget: (v, _) => Text('${v.toInt()}', style: TextStyle(color: c.textMuted, fontSize: 11)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 26,
            interval: 1,
            getTitlesWidget: (v, _) {
              final i = v.toInt();
              if (i < 0 || i >= labels.length || v != i.toDouble()) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(labels[i], style: TextStyle(color: c.textMuted, fontSize: 11)),
              );
            },
          ),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          preventCurveOverShooting: true,
          color: c.primary,
          barWidth: 3,
          dotData: FlDotData(
            getDotPainter: (a, b, d, e) =>
                FlDotCirclePainter(radius: 4, color: c.surface, strokeWidth: 2.5, strokeColor: c.primary),
          ),
          belowBarData: BarAreaData(show: true, color: c.primary.withValues(alpha: 0.08)),
        ),
      ],
    ));
    return height == null ? chart : SizedBox(height: height, child: chart);
  }
}

/// Friendly placeholder for lists and charts with nothing to show.
class EmptyState extends StatelessWidget {
  final String title;
  final String? message;
  final IconData icon;
  final double? height;
  const EmptyState({super.key, required this.title, this.message, this.icon = Icons.inbox_outlined, this.height});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: height,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: c.primary),
            ),
            const SizedBox(height: AppSpacing.md - 4),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(message!, textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary, fontSize: 13)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Same top-bar controls on every screen: theme toggle, notifications and the user menu with Sign out.
class AppBarActions extends StatelessWidget {
  const AppBarActions({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final auth = context.read<AuthState>();
    final name = auth.user?.fullName ?? '';
    final role = auth.user?.role ?? '';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const ThemeToggleButton(),
      IconButton(
        key: const Key('bell'),
        tooltip: 'Notifications',
        icon: const Icon(Icons.notifications_none_rounded),
        onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notifications are coming soon'))),
      ),
      PopupMenuButton<String>(
        key: const Key('user-menu'),
        tooltip: 'Account',
        offset: const Offset(0, 48),
        onSelected: (v) {
          if (v == 'out') auth.logout();
        },
        itemBuilder: (_) => [
          PopupMenuItem<String>(
            enabled: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
              Text(role, style: TextStyle(color: c.textSecondary, fontSize: 12)),
            ]),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem<String>(value: 'out', child: Text('Sign out')),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: CircleAvatar(
            radius: 16,
            backgroundColor: c.primarySoft,
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(color: c.primary, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
    ]);
  }
}
