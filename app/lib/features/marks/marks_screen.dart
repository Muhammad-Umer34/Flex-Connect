import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/marks_models.dart';
import '../../models/marks_changelog.dart';
import '../../services/marks_storage.dart';
import '../../services/marks_changelog_storage.dart';
import '../../utils/grading_utils.dart';
import '../../services/semester_selection.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/threshold_bar.dart';
import 'package:app/widgets/hero_card.dart';
import 'package:app/widgets/page_header.dart';

class MarksScreen extends StatefulWidget {
  const MarksScreen({super.key});

  @override
  MarksScreenState createState() => MarksScreenState();
}

class MarksScreenState extends State<MarksScreen> {
  MarksSnapshot? _snapshot;
  bool _isLoading = true;
  List<String> _highlightedCourses = [];
  bool _showPlanner = false;
  Map<String, String> _targetGrades = {};
  Map<String, String> _gradingSchemes = {};
  Map<String, int> _courseMcas = {};

  static Color get _accent => AppPalette.accentNow; // Royal Blue
  Color get _ink => Theme.of(context).brightness == Brightness.dark ? AppPalette.dText : AppPalette.ink;
  Color get _muted => Theme.of(context).brightness == Brightness.dark ? AppPalette.dMuted : AppPalette.muted;

  @override
  void initState() {
    super.initState();
    _loadMarks();
    SemesterSelection.code.addListener(_loadMarks);
  }

  @override
  void dispose() {
    SemesterSelection.code.removeListener(_loadMarks);
    super.dispose();
  }

  Future<void> reload() => _loadMarks();

  Future<void> _loadMarks() async {
    final prefs = await SharedPreferences.getInstance();
    final selectedSemester = prefs.getString('flex_selected_sync_semester');
    MarksSnapshot? snapshot = await MarksStorage.load(selectedSemester);
    if (snapshot == null || snapshot.courses.isEmpty) {
      snapshot = MarksSnapshot.mockData();
    }
    final highlights = prefs.getStringList('flex_highlighted_courses') ?? [];

    final targetGrades = <String, String>{};
    final gradingSchemes = <String, String>{};
    final courseMcas = <String, int>{};

    for (final course in snapshot.courses) {
      final code = course.courseCode.isNotEmpty ? course.courseCode : course.paneId;
      targetGrades[code] = prefs.getString('flex_target_grade_$code') ?? 'A';
      gradingSchemes[code] = prefs.getString('flex_grading_scheme_$code') ?? 'absolute';

      final scores = course.weightedScore;
      final totalWeight = scores['totalWeight'] ?? 0.0;
      final average = scores['average'] ?? 0.0;
      int autoPredictedMca = 60;
      if (totalWeight > 0) {
        autoPredictedMca = ((average / totalWeight) * 100).round().clamp(30, 91);
      }
      courseMcas[code] = prefs.getInt('flex_grading_mca_$code') ?? autoPredictedMca;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _snapshot = snapshot;
      _highlightedCourses = highlights;
      _targetGrades = targetGrades;
      _gradingSchemes = gradingSchemes;
      _courseMcas = courseMcas;
      _isLoading = false;
    });
    MarksStorage.highlightedCoursesNotifier.value = highlights;
  }

  /// Opens the subject's own marks page; seeing it clears its "New" tag.
  Future<void> _openCourse(MarksCourse course) async {
    Navigator.push(context, MaterialPageRoute(builder: (_) => _CourseMarksScreen(course: course)));
    if (!_highlightedCourses.contains(course.displayTitle)) return;
    setState(() => _highlightedCourses.remove(course.displayTitle));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('flex_highlighted_courses', _highlightedCourses);
    MarksStorage.highlightedCoursesNotifier.value = List.from(_highlightedCourses);
  }

  @override
  Widget build(BuildContext context) {
    final hasData = _snapshot != null && _snapshot!.courses.isNotEmpty;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadMarks,
                color: _accent,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  children: [
                    _buildAcademicMarksHeader(context),
                    if (!hasData) ...[
                      const SizedBox(height: 96),
                      const _EmptyMarksState(),
                    ] else ...[
                      const SizedBox(height: 20),
                      _buildStatsSection(context),
                      const SizedBox(height: 20),
                      _buildTabControls(context),
                      const SizedBox(height: 16),
                      _showPlanner ? _buildGradePlanner(context) : _buildCoursesList(context),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _updateTargetGrade(String code, String grade) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('flex_target_grade_$code', grade);
    setState(() {
      _targetGrades[code] = grade;
    });
  }

  Future<void> _updateGradingScheme(String code, String scheme) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('flex_grading_scheme_$code', scheme);
    setState(() {
      _gradingSchemes[code] = scheme;
    });
  }

  Future<void> _updateCourseMca(String code, int mca) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('flex_grading_mca_$code', mca);
    setState(() {
      _courseMcas[code] = mca;
    });
  }

  Widget _buildTabControls(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget segment(String label, bool selected, VoidCallback onTap) {
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: selected ? AppPalette.accent(isDark) : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? AppPalette.onAccent(isDark) : _muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.dSurface : AppPalette.lSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          segment('Your marks', !_showPlanner, () => setState(() => _showPlanner = false)),
          segment('Needed in the final', _showPlanner, () => setState(() => _showPlanner = true)),
        ],
      ),
    );
  }

  Widget _buildGradePlanner(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < _snapshot!.courses.length; index++) ...[
          if (index > 0) const SizedBox(height: 16),
          _buildPlannerCard(_snapshot!.courses[index]),
        ],
      ],
    );
  }

  Widget _buildPlannerCard(MarksCourse course) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? AppPalette.dSurface : AppPalette.surface;
    final Color cardBorder = isDark ? AppPalette.dBorder : AppPalette.border;
    final Color dropdownBg = isDark ? AppPalette.dBg : AppPalette.fill;

    final code = course.courseCode.isNotEmpty ? course.courseCode : course.paneId;
    final targetGrade = _targetGrades[code] ?? 'A';
    final scheme = _gradingSchemes[code] ?? 'absolute';
    final isAbsolute = scheme == 'absolute';
    final mca = _courseMcas[code] ?? 60;

    final scores = course.weightedScore;
    final double obtained = scores['obtained'] ?? 0.0;
    final double totalWeight = scores['totalWeight'] ?? 0.0;
    final double remainingWeight = 100.0 - totalWeight;

    final double targetScore = GradingUtils.getMinThreshold(targetGrade, isAbsolute, mca);
    final double requiredPercentage = remainingWeight > 0 ? ((targetScore - obtained) / remainingWeight) * 100 : 0.0;
    final double maxPossibleScore = obtained + remainingWeight;

    final String maxGrade = isAbsolute
        ? GradingUtils.calculateAbsoluteGrade(maxPossibleScore)
        : GradingUtils.calculateRelativeGrade(maxPossibleScore, mca);

    final double predictedScore = totalWeight > 0 ? (obtained / totalWeight) * 100 : 0.0;
    final String predictedGrade = totalWeight > 0
        ? (isAbsolute
            ? GradingUtils.calculateAbsoluteGrade(predictedScore)
            : GradingUtils.calculateRelativeGrade(predictedScore, mca))
        : '—';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.displayTitle,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (course.subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        course.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${obtained.toStringAsFixed(1)} / ${totalWeight.toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: _accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Obtained so far',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: cardBorder, height: 1),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Grading',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: dropdownBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: scheme,
                          isExpanded: true,
                          style: TextStyle(fontFamily: 'Manrope', color: _ink, fontSize: 13, fontWeight: FontWeight.w600),
                          dropdownColor: dropdownBg,
                          items: const [
                            DropdownMenuItem(value: 'absolute', child: Text('Absolute')),
                            DropdownMenuItem(value: 'relative', child: Text('Relative')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              _updateGradingScheme(code, val);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!isAbsolute) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mean class avg (MCA)',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: dropdownBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: mca,
                            isExpanded: true,
                            style: TextStyle(fontFamily: 'Manrope', color: _ink, fontSize: 13, fontWeight: FontWeight.w600),
                            dropdownColor: dropdownBg,
                            items: List.generate(62, (idx) {
                              final val = 30 + idx;
                              return DropdownMenuItem(
                                value: val,
                                child: Text('$val%'),
                              );
                            }),
                            onChanged: (val) {
                              if (val != null) {
                                _updateCourseMca(code, val);
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Target grade',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: dropdownBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: targetGrade,
                          isExpanded: true,
                          style: TextStyle(fontFamily: 'Manrope', color: _ink, fontSize: 13, fontWeight: FontWeight.w600),
                          dropdownColor: dropdownBg,
                          items: const [
                            'A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D+', 'D'
                          ].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              _updateTargetGrade(code, val);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Needed in the final',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: remainingWeight <= 0
                            ? (isDark ? AppPalette.dBorder : AppPalette.fill)
                            : (requiredPercentage <= 0
                                ? (isDark ? AppPalette.dSuccessSoft : AppPalette.successSoft)
                                : (requiredPercentage > 100
                                    ? (isDark ? AppPalette.dDangerSoft : AppPalette.dangerSoft)
                                    : (isDark ? AppPalette.dAccentSoft : AppPalette.accentSoft))),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        remainingWeight <= 0
                            ? 'Closed'
                            : (requiredPercentage <= 0
                                ? 'Guaranteed'
                                : (requiredPercentage > 100
                                    ? 'Impossible'
                                    : '${requiredPercentage.toStringAsFixed(1)}%')),
                        style: TextStyle(
                          color: remainingWeight <= 0
                              ? (isDark ? AppPalette.dMuted : AppPalette.muted)
                              : (requiredPercentage <= 0
                                  ? (isDark ? AppPalette.dSuccess : AppPalette.successDeep)
                                  : (requiredPercentage > 100
                                      ? (isDark ? AppPalette.dDanger : AppPalette.dangerDeep)
                                      : (isDark ? Theme.of(context).colorScheme.primary : _accent))),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildGradeBadge('Best possible', maxGrade),
              const SizedBox(width: 8),
              _buildGradeBadge('Predicted', predictedGrade),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGradeBadge(String label, String grade) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color badgeColor = isDark ? AppPalette.dBorder : AppPalette.border;
    Color textColor = isDark ? AppPalette.dMuted : AppPalette.muted;

    if (grade != '—' && grade != 'Invalid') {
      if (grade.startsWith('A')) {
        badgeColor = isDark ? AppPalette.dSuccessSoft : AppPalette.successSoft;
        textColor = isDark ? AppPalette.dSuccess : AppPalette.successDeep;
      } else if (grade.startsWith('B')) {
        badgeColor = isDark ? AppPalette.dAccentSoft : AppPalette.accentSoft;
        textColor = isDark ? AppPalette.dAccent : AppPalette.accentDeep;
      } else if (grade.startsWith('C')) {
        badgeColor = isDark ? AppPalette.dAccentSoft : AppPalette.accentSoft;
        textColor = isDark ? AppPalette.dAccent : AppPalette.accentDeep;
      } else if (grade.startsWith('D')) {
        badgeColor = isDark ? AppPalette.dWarningSoft : AppPalette.warningSoft;
        textColor = isDark ? AppPalette.dWarning : AppPalette.warningDeep;
      } else {
        badgeColor = isDark ? AppPalette.dDangerSoft : AppPalette.dangerSoft;
        textColor = isDark ? AppPalette.dDanger : AppPalette.dangerDeep;
      }
    }

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: badgeColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                color: textColor.withValues(alpha: 0.8),
                fontSize: 11,
              ),
            ),
            Text(
              grade,
              style: TextStyle(
                color: textColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAcademicMarksHeader(BuildContext context) {
    return PageHeader(
      title: 'Marks',
      subtitle: _snapshot?.semester?.name.trim() ?? '',
      trailing: CircleAction(
        icon: Icons.history_rounded,
        tooltip: 'Marks history',
        onTap: () => _showChangelogBottomSheet(context),
      ),
    );
  }

  Widget _buildStatsSection(BuildContext context) {
    final coursesCount = _snapshot?.courses.length ?? 0;

    double studentSum = 0.0;
    double classSum = 0.0;
    int evaluated = 0;
    for (final course in _snapshot?.courses ?? const <MarksCourse>[]) {
      final scores = course.weightedScore;
      final totalWeight = scores['totalWeight'] ?? 0.0;
      if (totalWeight > 0) {
        studentSum += ((scores['obtained'] ?? 0.0) / totalWeight) * 100;
        classSum += ((scores['average'] ?? 0.0) / totalWeight) * 100;
        evaluated++;
      }
    }
    final you = evaluated > 0 ? studentSum / evaluated : 0.0;
    final cls = evaluated > 0 ? classSum / evaluated : 0.0;
    final diff = you - cls;

    final String comparison;
    if (evaluated == 0) {
      comparison = 'No marks uploaded yet';
    } else if (diff.abs() < 0.5) {
      comparison = 'Level with the class average';
    } else {
      comparison = '${diff.abs().toStringAsFixed(1)} points ${diff > 0 ? 'above' : 'below'} the class average, across $coursesCount ${coursesCount == 1 ? 'course' : 'courses'}';
    }

    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How am I doing?', style: TextStyle(color: HeroCard.sub, fontSize: 13)),
          const SizedBox(height: 6),
          Text(
            evaluated > 0 ? '${you.toStringAsFixed(1)}% so far' : 'No marks yet',
            style: TextStyle(color: HeroCard.fg, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.15),
          ),
          const SizedBox(height: 4),
          Text(
            comparison,
            style: TextStyle(
              color: evaluated > 0 && diff < -0.5 ? HeroCard.care : HeroCard.sub,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoursesList(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppPalette.dBorder : AppPalette.border;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppPalette.dSurface : AppPalette.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < _snapshot!.courses.length; index++) ...[
            if (index > 0) Divider(height: 1, color: border),
            _CourseRow(
              course: _snapshot!.courses[index],
              isHighlighted: _highlightedCourses.contains(_snapshot!.courses[index].displayTitle),
              onTap: () => _openCourse(_snapshot!.courses[index]),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showChangelogBottomSheet(BuildContext context) async {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final initialLogs = await MarksChangelogStorage.load();

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      showDragHandle: false,
      backgroundColor: isDark ? AppPalette.dBg : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return FutureBuilder<List<MarksChangelogEntry>>(
              future: MarksChangelogStorage.load(),
              builder: (context, snapshot) {
                final logs = snapshot.data ?? initialLogs;
                final bool isEmpty = logs.isEmpty;

                return DraggableScrollableSheet(
                  initialChildSize: 0.6,
                  minChildSize: 0.4,
                  maxChildSize: 0.85,
                  expand: false,
                  builder: (context, scrollController) {
                    return Column(
                      children: [
                        const SizedBox(height: 8),
                        Container(
                          width: 40,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isDark ? AppPalette.dBorder : AppPalette.border,
                            borderRadius: BorderRadius.circular(2.5),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: isDark ? AppPalette.dAccent.withValues(alpha: 0.15) : AppPalette.accentSoft,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      Icons.notifications_active_outlined,
                                      color: _accent,
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Marks changelog',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppPalette.dText : AppPalette.ink,
                                    ),
                                  ),
                                ],
                              ),
                              if (!isEmpty)
                                TextButton.icon(
                                  onPressed: () => _confirmClearChangelog(sheetContext, setSheetState),
                                  icon: Icon(Icons.delete_sweep_outlined, size: 16, color: AppPalette.danger),
                                  label: Text(
                                    'Clear',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppPalette.danger,
                                    ),
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Divider(
                          color: isDark ? AppPalette.dSurface : AppPalette.fill,
                          height: 1,
                        ),
                        Expanded(
                          child: isEmpty
                              ? _buildEmptyChangelogState(isDark)
                              : ListView.builder(
                                  controller: scrollController,
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                                  itemCount: logs.length,
                                  itemBuilder: (context, index) {
                                    final entry = logs[index];
                                    return _buildChangelogItem(entry, isDark);
                                  },
                                ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildEmptyChangelogState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 48,
              decoration: BoxDecoration(
                color: isDark ? AppPalette.dRaised : AppPalette.bg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_circle_outline_rounded,
                color: isDark ? AppPalette.dFaint : AppPalette.faint,
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No marks changes yet',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isDark ? AppPalette.dText : AppPalette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Flex Connect automatically logs modifications or additions to your scores whenever you sync.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppPalette.dMuted : AppPalette.muted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChangelogItem(MarksChangelogEntry entry, bool isDark) {
    final bool isUpdate = entry.changeType == 'updated';
    final Color badgeBgColor = isUpdate
        ? (isDark ? AppPalette.dWarningSoft.withValues(alpha: 0.3) : AppPalette.warningSoft)
        : (isDark ? AppPalette.dSuccessSoft.withValues(alpha: 0.3) : AppPalette.successSoft);
    final Color badgeTextColor = isUpdate
        ? (isDark ? AppPalette.dWarning : AppPalette.warning)
        : (isDark ? AppPalette.dSuccess : AppPalette.success);

    final String badgeText = isUpdate ? 'Updated' : 'New mark';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.dRaised : AppPalette.bg,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  entry.itemNo,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppPalette.dText : AppPalette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: badgeTextColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            entry.courseTitle,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppPalette.dMuted : AppPalette.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  if (isUpdate && entry.oldObtained != null) ...[
                    Text(
                      '${entry.oldObtained}',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? AppPalette.dFaint : AppPalette.faint,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: isDark ? AppPalette.dMuted : AppPalette.muted,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    '${entry.newObtained} / ${entry.total}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppPalette.dAccent : AppPalette.lAccent,
                    ),
                  ),
                ],
              ),
              Text(
                _formatLogTimestamp(entry.timestamp),
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? AppPalette.dFaint : AppPalette.faint,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatLogTimestamp(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    
    if (diff.inMinutes < 1) {
      return 'Just now';
    } else if (diff.inHours < 1) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inDays < 1 && time.day == now.day) {
      final hour = time.hour.toString().padLeft(2, '0');
      final minute = time.minute.toString().padLeft(2, '0');
      return 'Today, $hour:$minute';
    } else if (diff.inDays < 2 && time.day == now.subtract(const Duration(days: 1)).day) {
      final hour = time.hour.toString().padLeft(2, '0');
      final minute = time.minute.toString().padLeft(2, '0');
      return 'Yesterday, $hour:$minute';
    } else {
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final month = months[time.month - 1];
      final day = time.day;
      final hour = time.hour.toString().padLeft(2, '0');
      final minute = time.minute.toString().padLeft(2, '0');
      return '$month $day, $hour:$minute';
    }
  }

  Future<void> _confirmClearChangelog(BuildContext sheetContext, StateSetter setSheetState) async {
    final theme = Theme.of(sheetContext);
    final isDark = theme.brightness == Brightness.dark;

    return showDialog<void>(
      context: sheetContext,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: isDark ? AppPalette.dSurface : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('Clear changelog', style: TextStyle(fontWeight: FontWeight.w600)),
          content: const Text('Are you sure you want to clear all stored marks history? This cannot be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: isDark ? AppPalette.dMuted : AppPalette.text2),
              ),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await MarksChangelogStorage.clear();
                setSheetState(() {});
              },
              child: Text('Clear all', style: TextStyle(color: AppPalette.danger, fontWeight: FontWeight.w600)),
            ),
          ],
        );
      },
    );
  }
}

/// Resolved colors for the active theme.
class _Tones {
  _Tones(bool d)
      : ink = d ? AppPalette.dText : AppPalette.ink,
        muted = d ? AppPalette.dMuted : AppPalette.muted,
        surface = d ? AppPalette.dSurface : AppPalette.surface,
        fill = d ? AppPalette.dBg : AppPalette.fill,
        border = d ? AppPalette.dBorder : AppPalette.border,
        accent = AppPalette.accent(d),
        accentSoft = d ? AppPalette.dAccentSoft : AppPalette.accentSoft,
        success = d ? AppPalette.dSuccess : AppPalette.success,
        danger = d ? AppPalette.dDanger : AppPalette.danger;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, surface, fill, border, accent, accentSoft, success, danger;
}

String _formatScore(double value) {
  final formatted = value.toStringAsFixed(2);
  return formatted.endsWith('.00') ? formatted.substring(0, formatted.length - 3) : formatted;
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {required this.fg, required this.bg});

  final String label;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w500)),
    );
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({
    required this.course,
    required this.isHighlighted,
    required this.onTap,
  });

  final MarksCourse course;
  final bool isHighlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final scores = course.weightedScore;
    final weight = scores['totalWeight'] ?? 0.0;
    final obtained = scores['obtained'] ?? 0.0;
    final average = scores['average'] ?? 0.0;
    final hasScores = weight > 0;

    final diff = obtained - average;
    final ahead = diff >= 0;
    final diffColor = diff.abs() < 0.05 ? t.muted : (ahead ? t.success : t.danger);
    // Name without the "(BCS-7B)" section suffix; fall back to the code.
    final name = course.subtitle?.replaceFirst(RegExp(r'\s*\([^)]*\)\s*$'), '').trim();
    final title = (name == null || name.isEmpty) ? course.displayTitle : name;
    final code = title == course.displayTitle ? null : course.displayTitle;

    return Semantics(
      button: true,
      label: hasScores
          ? '${course.displayTitle}, ${_formatScore(obtained)} of ${_formatScore(weight)}, class average ${_formatScore(average)}'
          : '${course.displayTitle}, nothing uploaded yet',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.ink, fontSize: 15, fontWeight: FontWeight.w600, height: 1.25),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        ?code,
                        hasScores ? '${_formatScore(obtained)} of ${_formatScore(weight)} · avg ${_formatScore(average)}' : 'Nothing uploaded yet',
                      ].join(' · '),
                      style: TextStyle(color: t.muted, fontSize: 12),
                    ),
                    if (isHighlighted) ...[
                      const SizedBox(height: 3),
                      Text('New marks since you last looked', style: TextStyle(color: t.accent, fontSize: 12, fontWeight: FontWeight.w500)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (hasScores)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      diff.abs() < 0.05 ? '0' : '${ahead ? '+' : '−'}${_formatScore(diff.abs())}',
                      style: TextStyle(
                        color: diffColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text('vs average', style: TextStyle(color: t.muted, fontSize: 11)),
                  ],
                ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: t.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full page of one subject's marks, opened from the course list.
class _CourseMarksScreen extends StatelessWidget {
  const _CourseMarksScreen({required this.course});

  final MarksCourse course;

  static bool _isTotalRow(MarksRow r) => r.itemNo.trim().isEmpty || r.itemNo.toLowerCase().contains('total');

  static List<MarksRow> _items(MarksSection s) => s.rows.where((r) => !_isTotalRow(r)).toList();

  /// Our own Total row, already in weighted marks; dropped items don't count.
  static _Weighted _sectionTotal(MarksSection s) {
    var o = 0.0, w = 0.0, a = 0.0, mn = 0.0, mx = 0.0;
    for (final r in s.activeItemRows) {
      final x = _Weighted.of(r);
      o += x.obtained ?? 0;
      w += x.weight;
      a += x.average ?? 0;
      mn += x.minimum ?? 0;
      mx += x.maximum ?? 0;
    }
    return _Weighted(obtained: o, weight: w, average: a, minimum: mn, maximum: mx);
  }

  static bool _isGrandTotal(MarksSection s) {
    final n = s.sectionName.toLowerCase();
    return n.contains('grand total') || n.contains('grand_total');
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final scores = course.weightedScore;
    final weight = scores['totalWeight'] ?? 0.0;
    final obtained = scores['obtained'] ?? 0.0;
    final average = scores['average'] ?? 0.0;
    final hasScores = weight > 0;
    final diff = obtained - average;
    // The hero already shows the calculated grand total.
    final sections = course.sections.where((s) => !_isGrandTotal(s)).toList();

    final String comparison;
    if (!hasScores) {
      comparison = 'No marks uploaded yet';
    } else if (diff.abs() < 0.05) {
      comparison = 'Level with the class average';
    } else {
      comparison = '${_formatScore(double.parse(diff.abs().toStringAsFixed(2)))} ${diff > 0 ? 'above' : 'below'} the class average';
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text(
          course.displayTitle,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          if (course.subtitle != null && course.subtitle!.isNotEmpty) ...[
            Text(course.subtitle!, style: TextStyle(fontSize: 13, color: t.muted)),
            const SizedBox(height: 16),
          ],
          HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your marks so far', style: TextStyle(color: HeroCard.sub, fontSize: 13)),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      hasScores ? _formatScore(obtained) : '—',
                      style: TextStyle(color: HeroCard.fg, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1.4, height: 1.1),
                    ),
                    if (hasScores) ...[
                      const SizedBox(width: 6),
                      Text('of ${_formatScore(weight)}', style: TextStyle(color: HeroCard.sub, fontSize: 15)),
                      const Spacer(),
                      Text(
                        '${(obtained / weight * 100).toStringAsFixed(1)}%',
                        style: TextStyle(color: HeroCard.fg, fontSize: 17, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  comparison,
                  style: TextStyle(color: hasScores && diff < -0.05 ? HeroCard.care : HeroCard.sub, fontSize: 13),
                ),
                if (hasScores) ...[
                  const SizedBox(height: 16),
                  ThresholdBar(
                    value: obtained / weight,
                    threshold: (average / weight).clamp(0.0, 1.0),
                    color: HeroCard.fg,
                    track: HeroCard.track,
                    tick: HeroCard.care,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'The mark on the bar is the class average, ${_formatScore(average)}. '
                    '${_formatScore(100 - weight)} marks are still to come.',
                    style: TextStyle(color: HeroCard.sub, fontSize: 11, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Assessments', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: t.ink)),
          const SizedBox(height: 12),
          if (sections.isEmpty)
            Text('No assessments recorded for this course yet.', style: TextStyle(color: t.muted, fontSize: 13))
          else
            for (final section in sections) ...[
              Builder(builder: (_) {
                final w = _sectionTotal(section).weight;
                return Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        section.sectionName.trim().isEmpty ? 'Section' : section.sectionName.trim(),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: t.ink),
                      ),
                    ),
                    if (w > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                        child: Text('${_formatScore(w)}% weightage', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.accent)),
                      ),
                  ],
                ),
              );
              }),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: _items(section).isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text('No marks recorded yet.', style: TextStyle(color: t.muted, fontSize: 12)),
                      )
                    : Column(
                        children: [
                          for (final (i, row) in _items(section).indexed) ...[
                            if (i > 0) Divider(height: 1, color: t.border),
                            _MarkRowTile(
                              row: row,
                              itemLabel: section.itemLabel,
                              isDropped: section.isRowDropped(row),
                            ),
                          ],
                          Divider(height: 1, color: t.border),
                          _MarkRowTile(row: _sectionTotal(section), itemLabel: ''),
                        ],
                      ),
              ),
              const SizedBox(height: 20),
            ],
        ],
      ),
    );
  }
}

/// A row in weighted marks: raw value / total × weightage.
class _Weighted {
  const _Weighted({this.raw, this.obtained, required this.weight, this.average, this.minimum, this.maximum});

  factory _Weighted.of(MarksRow r) {
    double? n(String v) => double.tryParse(v.replaceAll('%', '').trim());
    final w = n(r.weightage) ?? 0;
    final tot = n(r.total);
    double? scale(String v) => (tot == null || tot <= 0 || n(v) == null) ? null : n(v)! / tot * w;
    return _Weighted(raw: r, obtained: scale(r.obtained), weight: w, average: scale(r.average), minimum: scale(r.minimum), maximum: scale(r.maximum));
  }

  final MarksRow? raw;
  final double? obtained, average, minimum, maximum;
  final double weight;
}

class _MarkRowTile extends StatelessWidget {
  const _MarkRowTile({
    required this.row,
    required this.itemLabel,
    this.isDropped = false,
  });

  /// A portal [MarksRow], or a computed section total as [_Weighted].
  final Object row;
  final String itemLabel;
  final bool isDropped;

  static bool _has(String v) => v.trim().isNotEmpty && v.trim() != '-';
  static String _f(double v) => v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final r = row is MarksRow ? row as MarksRow : null;
    final x = r == null ? row as _Weighted : _Weighted.of(r);
    final isTotal = r == null;

    final label = isTotal ? 'Total' : '$itemLabel ${r.itemNo}'.trim();
    final score = x.obtained != null && x.weight > 0
        ? '${_f(x.obtained!)} / ${_formatScore(x.weight)}'
        : (r != null && _has(r.total) ? '${r.obtained} / ${r.total}' : r?.obtained ?? '');

    final details = [
      if (r != null && _has(r.total)) '${r.obtained} / ${r.total}',
      if (x.average != null) 'avg ${_f(x.average!)}',
      if (x.minimum != null) 'min ${_f(x.minimum!)}',
      if (x.maximum != null) 'max ${_f(x.maximum!)}',
    ];

    final strike = isDropped ? TextDecoration.lineThrough : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: isDropped ? t.muted : t.ink,
                        fontSize: 13,
                        fontWeight: isTotal ? FontWeight.w600 : FontWeight.w500,
                        decoration: strike,
                      ),
                    ),
                    if (isDropped) _Tag('Dropped', fg: t.muted, bg: t.fill),
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(details.join(' · '), style: TextStyle(color: t.muted, fontSize: 11)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            score,
            style: TextStyle(
              color: isDropped ? t.muted : t.accent,
              fontSize: 14,
              fontWeight: isTotal ? FontWeight.w700 : FontWeight.w600,
              decoration: strike,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyMarksState extends StatelessWidget {
  const _EmptyMarksState();

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Column(
      children: [
        Icon(Icons.grading_outlined, size: 40, color: t.muted),
        const SizedBox(height: 16),
        Text(
          'Your marks show up here',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.ink, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          'Sync with the portal from Home to load this semester.',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.muted, fontSize: 13, height: 1.5),
        ),
      ],
    );
  }
}
