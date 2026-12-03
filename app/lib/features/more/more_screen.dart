import 'package:app/services/flex_watch_service.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../timetable/timetable_screen.dart';
import '../timetable/today_timetable_screen.dart';
import 'past_papers_screen.dart';
import 'absolute_grading_calculator_screen.dart';
import 'relative_grading_calculator_screen.dart';
import 'faculty_review_screen.dart';
import 'faculty_timetable_screen.dart';
import 'free_room_finder_screen.dart';
import 'rechecking_schedule_screen.dart';
import 'datesheet_screen.dart';
import 'feedback_screen.dart';
import '../gpa/cgpa_roadmap_simulator_screen.dart';

import '../auth/credential_gate.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/page_header.dart';

/// Resolved colors for the active theme.
class _Tones {
  _Tones(bool d)
      : ink = d ? AppPalette.dText : AppPalette.ink,
        muted = d ? AppPalette.dMuted : AppPalette.muted,
        faint = d ? AppPalette.dFaint : AppPalette.faint,
        surface = d ? AppPalette.dSurface : AppPalette.surface,
        fill = d ? AppPalette.dRaised : AppPalette.fill,
        border = d ? AppPalette.dBorder : AppPalette.border,
        danger = d ? AppPalette.dDanger : AppPalette.danger;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, faint, surface, fill, border, danger;
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _showLogoutConfirmationDialog(BuildContext context) {
    final t = _Tones.of(context);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out and wipe this device?'),
        content: Text(
          'Your saved login, attendance, marks and transcript will be deleted from this phone. You can sync them again after you log back in.',
          style: TextStyle(color: t.muted, fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: t.muted),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await AppEntry.logoutAndReset(context);
            },
            style: FilledButton.styleFrom(
              backgroundColor: t.danger,
              foregroundColor: AppPalette.surface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            child: const Text('Log out and wipe'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            const PageHeader(title: 'More'),
            const SizedBox(height: 24),
            const _GroupHeading('Study tools'),
            _Group(children: [
              _NavRow(
                icon: Icons.schedule_rounded,
                title: "Today's classes",
                subtitle: "What's on now and next",
                onTap: () => _open(context, const TodayTimetableScreen()),
              ),
              _NavRow(
                icon: Icons.calendar_view_week_rounded,
                title: 'Weekly timetable',
                subtitle: 'Load your timetable and customise courses',
                onTap: () => _open(context, const TimetableScreen()),
              ),
              _NavRow(
                icon: Icons.event_note_rounded,
                title: 'Exam datesheet',
                subtitle: 'Your exam dates and times',
                onTap: () => _open(context, const DatesheetScreen()),
              ),
              _NavRow(
                icon: Icons.calculate_outlined,
                title: 'Absolute grade calculator',
                subtitle: 'Turn a percentage into a grade',
                onTap: () => _open(context, const AbsoluteGradingCalculatorScreen()),
              ),
              _NavRow(
                icon: Icons.stacked_bar_chart_rounded,
                title: 'Relative grade calculator',
                subtitle: 'Estimate a grade from the class average',
                onTap: () => _open(context, const RelativeGradingCalculatorScreen()),
              ),
              _NavRow(
                icon: Icons.auto_graph_rounded,
                title: 'Graduation CGPA planner',
                subtitle: 'The SGPA you need each remaining semester',
                onTap: () => _open(context, const CgpaRoadmapSimulatorScreen()),
              ),
            ]),
            const SizedBox(height: 28),
            const _GroupHeading('Campus'),
            _Group(children: [
              _NavRow(
                icon: Icons.menu_book_outlined,
                title: 'Past papers',
                subtitle: 'Old exams and assignments by course',
                onTap: () => _open(context, const PastPapersScreen()),
              ),
              _NavRow(
                icon: Icons.fact_check_outlined,
                title: 'Rechecking schedule',
                subtitle: 'Paper viewing and rechecking deadlines',
                onTap: () => _open(context, const RecheckingScheduleScreen()),
              ),
              _NavRow(
                icon: Icons.people_alt_outlined,
                title: 'Faculty reviews',
                subtitle: 'Read and write reviews of teachers',
                onTap: () => _open(context, const FacultyReviewScreen()),
              ),
              _NavRow(
                icon: Icons.person_search_outlined,
                title: 'Find a teacher',
                subtitle: "See where a teacher is right now",
                onTap: () => _open(context, const FacultyTimetableScreen()),
              ),
              _NavRow(
                icon: Icons.meeting_room_outlined,
                title: 'Free rooms',
                subtitle: 'Empty classrooms to study in',
                onTap: () => _open(context, const FreeRoomFinderScreen()),
              ),
            ]),
            const SizedBox(height: 28),
            const _GroupHeading('App'),
            _Group(children: [
              const _ThemeRow(),
              const _AutoSyncRow(),
              const _DailyCheckRow(),
              _NavRow(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'Send feedback',
                subtitle: 'Report a problem or suggest an idea',
                onTap: () => _open(context, const FeedbackScreen()),
              ),
            ]),
            const SizedBox(height: 16),
            _Group(children: [
              _NavRow(
                icon: Icons.logout_rounded,
                title: 'Log out',
                subtitle: 'Removes all your data from this phone',
                destructive: true,
                onTap: () => _showLogoutConfirmationDialog(context),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(title, style: TextStyle(color: t.muted, fontSize: 13, fontWeight: FontWeight.w500)),
    );
  }
}

/// A bordered sheet whose rows are separated by hairlines.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.border, indent: 64),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile(this.icon, {this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: t.fill, borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, size: 18, color: color ?? t.ink),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            _IconTile(icon, color: destructive ? t.danger : null),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: destructive ? t.danger : t.ink),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: t.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (!destructive) Icon(Icons.chevron_right_rounded, size: 20, color: t.faint),
          ],
        ),
      ),
    );
  }
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow();

  Future<void> _set(ThemeMode mode) async {
    AppEntry.themeNotifier.value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_theme', switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconTile(Icons.contrast_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Appearance', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                    const SizedBox(height: 1),
                    Text('Porcelain in light, Midnight in dark', style: TextStyle(fontSize: 12, color: t.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 48),
            child: ValueListenableBuilder<ThemeMode>(
              valueListenable: AppEntry.themeNotifier,
              builder: (context, current, _) {
                Widget option(String label, ThemeMode mode) {
                  final selected = current == mode;
                  return Expanded(
                    child: Semantics(
                      selected: selected,
                      button: true,
                      child: InkWell(
                        onTap: () => _set(mode),
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: selected ? t.surface : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            label,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: selected ? t.ink : t.muted),
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: t.fill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      option('System', ThemeMode.system),
                      option('Light', ThemeMode.light),
                      option('Dark', ThemeMode.dark),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AutoSyncRow extends StatefulWidget {
  const _AutoSyncRow();

  @override
  State<_AutoSyncRow> createState() => _AutoSyncRowState();
}

class _AutoSyncRowState extends State<_AutoSyncRow> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _enabled = prefs.getBool('auto_sync_on_launch') ?? false);
    });
  }

  Future<void> _toggle(bool value) async {
    setState(() => _enabled = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_sync_on_launch', value);
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        child: Row(
          children: [
            const _IconTile(Icons.autorenew_rounded),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sync when the app opens', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                  const SizedBox(height: 1),
                  Text('Fetch the latest from the portal on launch', style: TextStyle(fontSize: 12, color: t.muted)),
                ],
              ),
            ),
            Switch.adaptive(value: _enabled ?? false, onChanged: _enabled == null ? null : _toggle),
          ],
        ),
      ),
    );
  }
}

class _DailyCheckRow extends StatefulWidget {
  const _DailyCheckRow();

  @override
  State<_DailyCheckRow> createState() => _DailyCheckRowState();
}

class _DailyCheckRowState extends State<_DailyCheckRow> {
  TimeOfDay? _time;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    FlexWatch.time().then((t) {
      if (mounted) setState(() { _time = t; _loaded = true; });
    });
  }

  Future<void> _pick() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 20, minute: 0),
      helpText: 'Check Flex every day at',
    );
    if (t == null) return;
    await FlexWatch.setTime(t);
    if (mounted) setState(() => _time = t);
  }

  Future<void> _turnOff() async {
    await FlexWatch.setTime(null);
    if (mounted) setState(() => _time = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final on = _time != null;
    return MergeSemantics(
      child: InkWell(
        onTap: _loaded ? _pick : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          child: Row(
            children: [
              const _IconTile(Icons.notifications_active_outlined),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Check for new marks', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                    const SizedBox(height: 1),
                    Text(
                      on ? 'Every day around ${_time!.format(context)}. Tap to change' : 'Get a notification when marks or attendance change',
                      style: TextStyle(fontSize: 12, color: t.muted),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(value: on, onChanged: !_loaded ? null : (v) => v ? _pick() : _turnOff()),
            ],
          ),
        ),
      ),
    );
  }
}
