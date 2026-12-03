import 'package:flutter/material.dart';

import '../home/home_screen.dart';
import '../attendance/attendance_screen.dart';
import '../marks/marks_screen.dart';
import '../gpa/gpa_screen.dart';
import '../more/more_screen.dart';
import '../../services/update_service.dart';
import '../../services/marks_storage.dart';
import 'package:app/theme/app_palette.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int index = 0;
  final GlobalKey<AttendanceScreenState> _attendanceKey = GlobalKey();
  final GlobalKey<MarksScreenState> _marksKey = GlobalKey();
  final GlobalKey<GpaScreenState> _gpaKey = GlobalKey();

  /// Track which tabs have been visited so we only build them once needed.
  final Set<int> _visitedTabs = {0}; // Home is always visited

  @override
  void initState() {
    super.initState();
    MarksStorage.updateHighlightsNotifier();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UpdateService.checkForUpdates(context);
    });
  }

  late final List<Widget> pages = [
    const HomeScreen(),
    AttendanceScreen(key: _attendanceKey),
    MarksScreen(key: _marksKey),
    GpaScreen(key: _gpaKey),
    const MoreScreen(),
  ];

  void _select(int i) {
    setState(() {
      index = i;
      _visitedTabs.add(i);
    });
    if (i == 1) _attendanceKey.currentState?.reload();
    if (i == 2) _marksKey.currentState?.reload();
    if (i == 3) _gpaKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: IndexedStack(
        index: index,
        sizing: StackFit.expand,
        children: [
          for (int i = 0; i < pages.length; i++)
            _visitedTabs.contains(i) ? pages[i] : const SizedBox.shrink(),
        ],
      ),
      // Floating bar on the page colour, like the wallet mock.
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: isDark ? AppPalette.dSurface : AppPalette.lSurface,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              _buildNavItem(index: 0, selectedIcon: Icons.home_rounded, unselectedIcon: Icons.home_outlined, label: 'Home', isDark: isDark),
              _buildNavItem(index: 1, selectedIcon: Icons.fact_check_rounded, unselectedIcon: Icons.fact_check_outlined, label: 'Attendance', isDark: isDark),
              ValueListenableBuilder<List<String>>(
                valueListenable: MarksStorage.highlightedCoursesNotifier,
                builder: (context, highlighted, _) => _buildNavItem(
                  index: 2,
                  selectedIcon: Icons.bar_chart_rounded,
                  unselectedIcon: Icons.bar_chart_outlined,
                  label: 'Marks',
                  isDark: isDark,
                  hasBadge: highlighted.isNotEmpty,
                ),
              ),
              _buildNavItem(index: 3, selectedIcon: Icons.school_rounded, unselectedIcon: Icons.school_outlined, label: 'Grades', isDark: isDark),
              _buildNavItem(index: 4, selectedIcon: Icons.more_horiz_rounded, unselectedIcon: Icons.more_horiz_rounded, label: 'More', isDark: isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData selectedIcon,
    required IconData unselectedIcon,
    required String label,
    required bool isDark,
    bool hasBadge = false,
  }) {
    final isSelected = this.index == index;
    final color = isSelected ? AppPalette.accent(isDark) : (isDark ? AppPalette.dFaint : AppPalette.lFaint);

    return Expanded(
      child: Semantics(
        selected: isSelected,
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: () => _select(index),
          borderRadius: BorderRadius.circular(22),
          highlightColor: Colors.transparent,
          splashColor: Colors.transparent,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(isSelected ? selectedIcon : unselectedIcon, color: color, size: 24),
                  if (hasBadge)
                    Positioned(
                      top: -1,
                      right: -3,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: AppPalette.danger, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(color: color, fontSize: 10, fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
