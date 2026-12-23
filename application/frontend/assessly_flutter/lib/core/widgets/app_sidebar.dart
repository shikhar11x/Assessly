import 'package:flutter/material.dart';
import '../brand.dart';
import '../theme.dart';

class NavItem {
  final IconData icon;
  final String label;
  final bool enabled;
  const NavItem(this.icon, this.label, {this.enabled = false});
}

/// 240px side navigation. Items that are not built yet are shown disabled with a "Soon" tag.
class AppSidebar extends StatelessWidget {
  final List<NavItem> items;
  final int selected;
  final String workspace;
  final String userName;
  final String roleLabel;
  final ValueChanged<int>? onSelect;
  const AppSidebar({
    super.key,
    required this.items,
    required this.workspace,
    required this.userName,
    this.roleLabel = '',
    this.selected = 0,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: AppSpacing.sidebarWidth,
      decoration: BoxDecoration(color: c.sidebar, border: Border(right: BorderSide(color: c.border))),
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.sm),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.school_rounded, size: 20, color: Theme.of(context).colorScheme.onPrimary),
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Brand.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: c.text)),
                  Text(workspace,
                      overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.textSecondary)),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.sm + 2),
              decoration: BoxDecoration(color: c.secondarySurface, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: c.primarySoft,
                  child: Text(userName.isEmpty ? '?' : userName[0].toUpperCase(),
                      style: TextStyle(color: c.primary, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(userName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 13)),
                    if (roleLabel.isNotEmpty)
                      Text(roleLabel, style: TextStyle(color: c.textSecondary, fontSize: 11)),
                  ]),
                ),
              ]),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(AppSpacing.sm + 2, AppSpacing.sm, AppSpacing.sm + 2, AppSpacing.sm),
              itemCount: items.length,
              itemBuilder: (context, i) => _tile(context, i, c),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _tile(BuildContext context, int i, AppColors c) {
    final item = items[i];
    final active = i == selected;
    final color = !item.enabled ? c.textMuted : (active ? c.primary : c.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? c.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key('nav-item-$i'),
          borderRadius: BorderRadius.circular(10),
          onTap: item.enabled ? () => onSelect?.call(i) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 4, vertical: AppSpacing.sm + 3),
            child: Row(children: [
              Icon(item.icon, size: 18, color: color),
              const SizedBox(width: AppSpacing.sm + 4),
              Expanded(
                child: Text(item.label,
                    style: TextStyle(color: color, fontSize: 13.5, fontWeight: active ? FontWeight.w600 : FontWeight.w500)),
              ),
              if (!item.enabled) Text('Soon', style: TextStyle(color: c.textMuted, fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}
