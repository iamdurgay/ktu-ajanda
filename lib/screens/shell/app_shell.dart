import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/ktu_theme.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';
import '../attendance/attendance_screen.dart';
import '../courses/courses_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../exams/exams_screen.dart';
import '../notes/notes_screen.dart';
import '../settings/settings_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  static const _destinations = <({
    String label,
    IconData icon,
    IconData selectedIcon,
  })>[
    (
      label: 'Özet',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard_rounded,
    ),
    (
      label: 'Dersler',
      icon: Icons.menu_book_outlined,
      selectedIcon: Icons.menu_book_rounded,
    ),
    (
      label: 'Sınavlar',
      icon: Icons.event_note_outlined,
      selectedIcon: Icons.event_note_rounded,
    ),
    (
      label: 'Devamsızlık',
      icon: Icons.fact_check_outlined,
      selectedIcon: Icons.fact_check_rounded,
    ),
    (
      label: 'Notlar',
      icon: Icons.description_outlined,
      selectedIcon: Icons.description_rounded,
    ),
  ];

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  void _navigateToTab(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDesktop = MediaQuery.sizeOf(context).width >= 800;

    final pages = <Widget>[
      DashboardScreen(onNavigate: _navigateToTab),
      const CoursesScreen(),
      const ExamsScreen(),
      const AttendanceScreen(),
      const NotesScreen(),
    ];

    final activeSemester = state.activeSemester;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: isDesktop ? 20 : 12,
        title: Row(
          children: [
            if (!isDesktop) ...[
              const KtuLogoMark(size: 32),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isDesktop
                        ? _destinations[_selectedIndex].label
                        : 'Üniversite Ajandam',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (activeSemester != null)
                    Text(
                      activeSemester.name,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (state.semesters.length > 1 && isDesktop)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: isDark ? KtuColors.surfaceDark : KtuColors.iceBlue,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: activeSemester?.id,
                    isDense: true,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    items: state.semesters
                        .map(
                          (s) => DropdownMenuItem<String>(
                            value: s.id,
                            child: Text(s.name),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      if (id != null) state.selectSemester(id);
                    },
                  ),
                ),
              ),
            ),
          if (state.isDemoMode)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Chip(
                visualDensity: VisualDensity.compact,
                label: const Text('Demo', style: TextStyle(fontSize: 11)),
                backgroundColor:
                    isDark ? const Color(0xFF1A3A5C) : KtuColors.iceBlue,
                side: BorderSide.none,
              ),
            ),
          IconButton(
            tooltip: 'Senkronize Et',
            onPressed: state.busy ? null : () => state.refreshData(),
            icon: state.busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded, size: 21),
          ),
          IconButton(
            tooltip: isDark ? 'Açık Tema' : 'Koyu Tema',
            onPressed: () {
              state.setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);
            },
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 21,
            ),
          ),
          IconButton(
            tooltip: 'Ayarlar',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined, size: 21),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Row(
        children: [
          if (isDesktop) ...[
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _navigateToTab,
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.only(top: 12, bottom: 20),
                child: Column(
                  children: [
                    KtuLogoMark(size: 40),
                    SizedBox(height: 6),
                    Text(
                      'AJANDA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              destinations: _destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1),
          ],
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: pages,
            ),
          ),
        ],
      ),
      bottomNavigationBar: isDesktop
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color:
                        isDark ? KtuColors.borderDark : KtuColors.borderLight,
                  ),
                ),
              ),
              child: NavigationBar(
                selectedIndex: _selectedIndex,
                onDestinationSelected: _navigateToTab,
                destinations: _destinations
                    .map(
                      (d) => NavigationDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: d.label,
                      ),
                    )
                    .toList(),
              ),
            ),
    );
  }
}
