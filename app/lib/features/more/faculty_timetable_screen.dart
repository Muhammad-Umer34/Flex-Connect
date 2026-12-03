import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/timetable_models.dart';
import '../../services/timetable_storage.dart';
import '../../models/faculty.dart';
import '../../services/faculty_review_storage.dart';
import 'widgets/faculty_details_sheet.dart';
import 'widgets/faculty_avatar.dart';
import 'package:app/theme/tones.dart';
import 'package:app/widgets/hero_card.dart';

class FacultyTimetableScreen extends StatefulWidget {
  const FacultyTimetableScreen({super.key});

  @override
  State<FacultyTimetableScreen> createState() => _FacultyTimetableScreenState();
}

class _FacultyTimetableScreenState extends State<FacultyTimetableScreen> {
  bool _isLoading = true;
  bool _timetableNotConfigured = false;
  
  List<_TeacherItem> _allTeachers = [];
  List<_TeacherItem> _filteredTeachers = [];
  _TeacherItem? _selectedTeacher;
  
  final TextEditingController _searchController = TextEditingController();
  List<TimetableDayEvent> _teacherSchedule = [];
  List<TimetableDayEvent> _allEvents = [];


  @override
  void initState() {
    super.initState();
    _loadProfessors();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProfessors() async {
    try {
      final snapshot = await TimetableStorage.load();
      final allFaculty = await Faculty.loadFromAssets();
      
      final prefs = await SharedPreferences.getInstance();
      final studentCampus = prefs.getString('student_campus') ?? 'Islamabad';

      if (snapshot == null) {
        setState(() {
          _isLoading = false;
          _timetableNotConfigured = true;
        });
        return;
      }

      // Extract unique teacher names from timetable schedule events
      final uniqueNames = snapshot.schedule
          .map((e) => e.teacher.trim())
          .where((t) => t.isNotEmpty && t.toLowerCase() != 'staff' && t.toLowerCase() != 'n/a')
          .toSet()
          .toList();

      final resolvedTeachers = <_TeacherItem>[];

      for (final name in uniqueNames) {
        final matchedFaculty = _findMatchingFaculty(name, allFaculty);
        
        // Filter by user's campus if faculty directory details are available
        if (matchedFaculty != null) {
          if (matchedFaculty.campus.toLowerCase().trim() == studentCampus.toLowerCase().trim()) {
            resolvedTeachers.add(_TeacherItem(
              timetableName: name,
              faculty: matchedFaculty,
            ));
          }
        } else {
          // If no matching faculty in directory, default-keep them as we assume the timetable 
          // uploaded is specific to the student's campus anyway
          resolvedTeachers.add(_TeacherItem(
            timetableName: name,
            faculty: null,
          ));
        }
      }

      // Sort alphabetically
      resolvedTeachers.sort((a, b) => a.displayName.compareTo(b.displayName));

      if (mounted) {
        setState(() {
          _allTeachers = resolvedTeachers;
          _allEvents = snapshot.schedule;
          _filteredTeachers = resolvedTeachers;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading faculty timetable tracker: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase().trim();
    setState(() {
      _filteredTeachers = _allTeachers.where((teacher) {
        final matchesTimetableName = teacher.timetableName.toLowerCase().contains(query);
        final matchesFacultyName = teacher.faculty?.name.toLowerCase().contains(query) ?? false;
        final matchesEmail = teacher.faculty?.email.toLowerCase().contains(query) ?? false;
        return matchesTimetableName || matchesFacultyName || matchesEmail;
      }).toList();
    });
  }

  void _selectTeacher(_TeacherItem teacher) async {
    final snapshot = await TimetableStorage.load();
    if (snapshot == null) return;

    // Filter all events for this teacher
    final schedule = snapshot.schedule
        .where((e) => e.teacher.trim().toLowerCase() == teacher.timetableName.toLowerCase())
        .toList();

    setState(() {
      _selectedTeacher = teacher;
      _teacherSchedule = schedule;
      _searchController.clear();
    });
  }

  /// word-overlap matching logic to link timetable name to official faculty profile
  Faculty? _findMatchingFaculty(String timetableName, List<Faculty> facultyList) {
    final cleanTimetable = _normalizeName(timetableName);
    if (cleanTimetable.isEmpty) return null;

    // 1. Check exact match after normalization
    for (final f in facultyList) {
      final cleanFaculty = _normalizeName(f.name);
      if (cleanFaculty == cleanTimetable) return f;
    }

    // 2. Try word-overlap matching
    final timetableWords = cleanTimetable.split(' ');
    Faculty? bestMatch;
    double bestScore = 0.0;

    for (final f in facultyList) {
      final cleanFaculty = _normalizeName(f.name);
      final facultyWords = cleanFaculty.split(' ');
      
      int commonWords = 0;
      for (final tw in timetableWords) {
        if (facultyWords.contains(tw)) {
          commonWords++;
        }
      }

      if (commonWords > 0) {
        final score = commonWords / (timetableWords.length + facultyWords.length - commonWords);
        if (score > bestScore) {
          bestScore = score;
          bestMatch = f;
        }
      }
    }

    // Accept match if overlap similarity score is high (e.g. at least 40% match)
    if (bestScore >= 0.4) {
      return bestMatch;
    }
    return null;
  }

  String _normalizeName(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'\b(dr|mr|ms|mrs|prof|engr|phd)\.?\b'), '')
        .replaceAll(RegExp(r'[^a-zA-Z\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _launchEmail(String email) async {
    if (email.isEmpty) return;
    void fail() {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No email app found on this phone.')));
      }
    }

    try {
      if (!await launchUrl(Uri(scheme: 'mailto', path: email), mode: LaunchMode.externalApplication)) fail();
    } catch (_) {
      fail();
    }
  }

  void _showFacultyReviews(Faculty faculty) async {
    final reviewsMap = await FacultyReviewStorage.loadAllReviews();
    final reviews = reviewsMap[faculty.email.trim()] ?? [];
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => FacultyDetailsSheet(
        faculty: faculty,
        reviews: reviews,
        onReviewSubmitted: (_) {},
      ),
    );
  }

  /// Minutes since midnight for "h:mm"; afternoon hours 1-7 are read as PM, as the timetable does.
  static int? _clockMinutes(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length != 2) return null;
    var h = int.tryParse(parts[0].trim());
    final m = int.tryParse(parts[1].replaceAll(RegExp(r'\D'), ''));
    if (h == null || m == null) return null;
    if (h >= 1 && h <= 7) h += 12;
    return h * 60 + m;
  }

  static (int, int)? _range(String time) {
    final parts = time.split('-');
    if (parts.length != 2) return null;
    final s = _clockMinutes(parts[0]);
    final e = _clockMinutes(parts[1]);
    return (s == null || e == null) ? null : (s, e);
  }

  static String _clock(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$h12:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
  }

  bool _isClassCurrentlyActive(String timeStr) {
    final r = _range(timeStr);
    if (r == null) return false;
    final now = DateTime.now();
    final mins = now.hour * 60 + now.minute;
    return mins >= r.$1 && mins < r.$2;
  }

  String _getWeekdayName(int weekday) {
    const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return (weekday >= 1 && weekday <= 7) ? names[weekday - 1] : 'Monday';
  }

  /// Lower-cased timetable names of teachers who are in a class right now.
  Set<String> _busyNow() {
    final today = _getWeekdayName(DateTime.now().weekday).toLowerCase();
    return {
      for (final e in _allEvents)
        if (e.day.trim().toLowerCase() == today && _isClassCurrentlyActive(e.time)) e.teacher.trim().toLowerCase(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    final inDetail = _selectedTeacher != null;

    return PopScope(
      canPop: !inDetail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && inDetail) {
          setState(() {
            _selectedTeacher = null;
            _teacherSchedule = [];
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 4,
          title: Text(
            inDetail ? 'Teacher' : 'Find a teacher',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink),
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _timetableNotConfigured
                ? _buildNotConfiguredState(t)
                : inDetail
                    ? _buildTeacherDetailView(t)
                    : _buildTeacherSearchView(t),
      ),
    );
  }

  Widget _buildNotConfiguredState(Tones t) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_search_outlined, size: 40, color: t.muted),
            const SizedBox(height: 16),
            Text('Load your campus timetable first', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink)),
            const SizedBox(height: 6),
            Text(
              "Upload it from More, then Weekly timetable. Teachers' schedules are read from it.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.muted, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _initialsAvatar(Tones t, String name, double size) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: t.fill, shape: BoxShape.circle),
      child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: TextStyle(fontSize: size * 0.38, color: t.muted)),
    );
  }

  Widget _buildTeacherSearchView(Tones t) {
    final busy = _busyNow();
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('See where a teacher is and when they teach.', style: TextStyle(fontSize: 13, color: t.muted)),
                const SizedBox(height: 14),
                TextField(
                  controller: _searchController,
                  style: TextStyle(fontSize: 14, color: t.ink),
                  decoration: InputDecoration(
                    hintText: 'Search by name or email',
                    prefixIcon: Icon(Icons.search_rounded, size: 20, color: t.muted),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: Icon(Icons.close_rounded, size: 18, color: t.muted),
                            onPressed: _searchController.clear,
                          ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '${_filteredTeachers.length} ${_filteredTeachers.length == 1 ? 'teacher' : 'teachers'}, ${busy.length} in class now',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.muted),
                ),
              ],
            ),
          ),
        ),
        if (_filteredTeachers.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Icon(Icons.person_search_outlined, size: 32, color: t.muted),
                  const SizedBox(height: 10),
                  Text('No teachers match', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: DecoratedSliver(
              decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
              sliver: SliverList.separated(
                itemCount: _filteredTeachers.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: t.border, indent: 68),
                itemBuilder: (context, index) {
                  final item = _filteredTeachers[index];
                  final inClass = busy.contains(item.timetableName.trim().toLowerCase());
                  final sub = item.faculty == null
                      ? 'Not in the faculty directory'
                      : [item.faculty!.designation, item.faculty!.department].where((s) => s.trim().isNotEmpty).join(', ');
                  return InkWell(
                    onTap: () => _selectTeacher(item),
                    borderRadius: BorderRadius.vertical(
                      top: index == 0 ? const Radius.circular(22) : Radius.zero,
                      bottom: index == _filteredTeachers.length - 1 ? const Radius.circular(22) : Radius.zero,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                      child: Row(
                        children: [
                          item.faculty != null
                              ? FacultyAvatar(faculty: item.faculty!, size: 40)
                              : _initialsAvatar(t, item.displayName, 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.muted)),
                              ],
                            ),
                          ),
                          if (inClass)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(999)),
                              child: Text('In class', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: t.accent)),
                            ),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded, size: 20, color: t.faint),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStatusCard(Tones t, String todayName) {
    final now = DateTime.now();
    final mins = now.hour * 60 + now.minute;
    final today = _teacherSchedule.where((e) => e.day.trim().toLowerCase() == todayName.toLowerCase()).toList();

    TimetableDayEvent? current;
    TimetableDayEvent? next;
    int? nextStart;
    for (final e in today) {
      final r = _range(e.time);
      if (r == null) continue;
      if (mins >= r.$1 && mins < r.$2) current = e;
      if (r.$1 > mins && (nextStart == null || r.$1 < nextStart)) {
        nextStart = r.$1;
        next = e;
      }
    }

    if (current != null) {
      const fg = HeroCard.fg;
      final end = _range(current.time)!.$2;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: HeroCard.fill(Theme.of(context).brightness == Brightness.dark), borderRadius: BorderRadius.circular(26)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('In class until ${_clock(end)}', style: TextStyle(fontSize: 13, color: fg.withValues(alpha: 0.72))),
            const SizedBox(height: 6),
            Text(current.course, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.2, color: fg)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                for (final (label, value) in [
                  ('Room', current.room.isNotEmpty ? current.room : 'TBA'),
                  if (current.section.isNotEmpty) ('Section', current.section),
                ])
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: TextStyle(fontSize: 12, color: fg.withValues(alpha: 0.72))),
                      const SizedBox(height: 2),
                      Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: fg)),
                    ],
                  ),
              ],
            ),
          ],
        ),
      );
    }

    final String detail = next != null
        ? 'Next class at ${_clock(nextStart!)}: ${next.course}${next.room.isNotEmpty ? ' in ${next.room}' : ''}'
        : (today.isEmpty ? 'No classes today' : 'No more classes today');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 6),
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: t.success, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Not teaching right now', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                const SizedBox(height: 2),
                Text(detail, style: TextStyle(fontSize: 13, color: t.muted, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeacherDetailView(Tones t) {
    final teacher = _selectedTeacher!;
    final faculty = teacher.faculty;
    final todayName = _getWeekdayName(DateTime.now().weekday);

    const daysOfWeek = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final byDay = <String, List<TimetableDayEvent>>{
      for (final day in daysOfWeek)
        day: _teacherSchedule.where((e) => e.day.trim().toLowerCase() == day.toLowerCase()).toList()
          ..sort((a, b) => (_range(a.time)?.$1 ?? 0).compareTo(_range(b.time)?.$1 ?? 0)),
    }..removeWhere((_, events) => events.isEmpty);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Row(
          children: [
            faculty != null ? FacultyAvatar(faculty: faculty, size: 56) : _initialsAvatar(t, teacher.displayName, 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(teacher.displayName, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: t.ink)),
                  if (faculty != null) ...[
                    Text(faculty.designation, style: TextStyle(fontSize: 13, color: t.muted)),
                    if (faculty.department.isNotEmpty) Text(faculty.department, style: TextStyle(fontSize: 12, color: t.faint)),
                  ] else
                    Text('Not in the faculty directory', style: TextStyle(fontSize: 13, color: t.muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildStatusCard(t, todayName),
        if (faculty != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              if (faculty.email.trim().isNotEmpty) ...[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _launchEmail(faculty.email.trim()),
                    icon: const Icon(Icons.mail_outline_rounded, size: 18),
                    label: const Text('Email'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showFacultyReviews(faculty),
                  icon: const Icon(Icons.star_outline_rounded, size: 18),
                  label: const Text('Reviews'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 28),
        Text('This week', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: t.ink)),
        const SizedBox(height: 12),
        if (byDay.isEmpty)
          Text('No classes found for this teacher.', style: TextStyle(fontSize: 13, color: t.muted))
        else
          for (final entry in byDay.entries) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Row(
                children: [
                  Text(entry.key, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.muted)),
                  if (entry.key == todayName) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(999)),
                      child: Text('Today', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: t.accent)),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
              child: Column(
                children: [
                  for (var i = 0; i < entry.value.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: t.border, indent: 84),
                    _classRow(t, entry.value[i], entry.key == todayName && _isClassCurrentlyActive(entry.value[i].time)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
      ],
    );
  }

  Widget _classRow(Tones t, TimetableDayEvent e, bool now) {
    final r = _range(e.time);
    final details = [
      e.room.isNotEmpty ? e.room : 'Room TBA',
      if (e.section.isNotEmpty) e.section,
    ].join('   ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r != null ? _clock(r.$1).replaceAll(RegExp(r' [AP]M'), '') : e.time, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: t.ink)),
                if (r != null) Text(_clock(r.$2).replaceAll(RegExp(r' [AP]M'), ''), style: TextStyle(fontSize: 12, color: t.muted)),
              ],
            ),
          ),
          Container(
            width: 2,
            height: 36,
            margin: const EdgeInsets.only(right: 14),
            decoration: BoxDecoration(color: now ? t.accent : t.border, borderRadius: BorderRadius.circular(1)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.course, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.25, color: t.ink)),
                const SizedBox(height: 2),
                Text(details, style: TextStyle(fontSize: 12, color: t.muted)),
              ],
            ),
          ),
          if (now)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(999)),
              child: Text('Now', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: t.accent)),
            ),
        ],
      ),
    );
  }
}

class _TeacherItem {
  final String timetableName;
  final Faculty? faculty;

  _TeacherItem({
    required this.timetableName,
    required this.faculty,
  });

  String get displayName {
    if (faculty != null) {
      return faculty!.name.trim();
    }
    return timetableName;
  }
}
