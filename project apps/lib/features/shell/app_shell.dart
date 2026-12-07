import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/widgets.dart';
import '../home/home_screen.dart';
import '../reports/reports_screen.dart';
import '../schedule/schedule_screen.dart';
import '../settings/settings_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: GlowBackground(
        child: IndexedStack(
          index: _index,
          children: const [
            HomeScreen(),
            ScheduleScreen(),
            ComingSoon(title: 'Tasks', step: 'পরের আপডেট'),
            ReportsScreen(),
            SettingsScreen(),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: _FloatingNav(index: _index, onTap: (i) => setState(() => _index = i)),
      ),
    );
  }
}

class _FloatingNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _FloatingNav({required this.index, required this.onTap});

  static const _items = [
    (Icons.home_rounded, 'Home'),
    (Icons.calendar_month_rounded, 'Schedule'),
    (Icons.checklist_rounded, 'Tasks'),
    (Icons.bar_chart_rounded, 'Reports'),
    (Icons.settings_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.card.withAlpha(240),
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: p.outline),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < _items.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                height: 48,
                padding: EdgeInsets.symmetric(horizontal: i == index ? 16 : 12),
                decoration: BoxDecoration(
                  color: i == index ? AppColors.lime : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_items[i].$1, color: i == index ? AppColors.onLime : p.muted, size: 24),
                    if (i == index) ...[
                      const SizedBox(width: 6),
                      Text(_items[i].$2,
                          style: const TextStyle(color: AppColors.onLime, fontWeight: FontWeight.w700, fontSize: 13)),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
