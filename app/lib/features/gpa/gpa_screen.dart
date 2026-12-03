import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/transcript_models.dart';
import '../../services/transcript_storage.dart';
import '../../models/marks_models.dart';
import '../../services/marks_storage.dart';
import '../../utils/grading_utils.dart';
import 'academic_report_screen.dart';
import 'cgpa_roadmap_simulator_screen.dart';
import 'package:app/theme/app_palette.dart';
import '../../models/semester_info.dart';
import '../../services/semester_selection.dart';
import '../transcript/transcript_screen.dart';
import 'package:app/widgets/hero_card.dart';
import 'package:app/widgets/page_header.dart';

class GpaScreen extends StatefulWidget {
  const GpaScreen({super.key});

  @override
  State<GpaScreen> createState() => GpaScreenState();
}

class GpaScreenState extends State<GpaScreen> {
  TranscriptSnapshot? _snapshot;
  bool _isLoading = true;
  int _selectedSemesterIndex = -1;
  List<String?> _selectedGrades = const [];
  MarksSnapshot? _marksSnapshot;
  Map<String, String> _gradingSchemes = {};
  Map<String, int> _courseMcas = {};

  static Color get _accent => AppPalette.accentNow;

  static const List<String> _gradeOptions = [
    'A+',
    'A',
    'A-',
    'B+',
    'B',
    'B-',
    'C+',
    'C',
    'C-',
    'D+',
    'D',
    'F',
  ];

  static const Map<String, double> _gradePoints = {
    'A+': 4.0,
    'A': 4.0,
    'A-': 3.67,
    'B+': 3.33,
    'B': 3.0,
    'B-': 2.67,
    'C+': 2.33,
    'C': 2.0,
    'C-': 1.67,
    'D+': 1.33,
    'D': 1.0,
    'F': 0.0,
  };

  @override
  void initState() {
    super.initState();
    _loadSnapshot();
    SemesterSelection.code.addListener(_loadSnapshot);
  }

  @override
  void dispose() {
    SemesterSelection.code.removeListener(_loadSnapshot);
    super.dispose();
  }

  Future<void> reload() => _loadSnapshot();

  Future<void> _loadSnapshot() async {
    final snapshot = await TranscriptStorage.load();
    final marksSnapshot = await MarksStorage.load();
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) {
      return;
    }

    // Use the semester picked on Home; fall back to the latest one.
    final selectedCode = await SemesterSelection.saved();
    var semesterIndex = snapshot == null || snapshot.semesters.isEmpty ? -1 : snapshot.semesters.length - 1;
    if (snapshot != null && selectedCode != null) {
      final match = snapshot.semesters.indexWhere((s) => SemesterInfo.codeFromName(s.name) == selectedCode);
      if (match >= 0) semesterIndex = match;
    }
    final selectedGrades = semesterIndex >= 0
        ? snapshot!.semesters[semesterIndex].courses
              .map((course) {
                final normalized = _normalizeGrade(course.grade);
                return _gradePoints.containsKey(normalized) ? normalized : null;
              })
              .toList(growable: false)
        : const <String?>[];

    final gradingSchemes = <String, String>{};
    final courseMcas = <String, int>{};

    if (snapshot != null && semesterIndex >= 0) {
      final semester = snapshot.semesters[semesterIndex];
      for (final course in semester.courses) {
        final code = course.code.trim().toUpperCase();
        gradingSchemes[code] = prefs.getString('flex_grading_scheme_$code') ?? 'absolute';

        MarksCourse? mc;
        if (marksSnapshot != null) {
          final tcNormalizedCode = course.code.trim().toLowerCase().replaceAll(' ', '');
          final tcNormalizedName = course.courseName.trim().toLowerCase().replaceAll(' ', '');
          for (final c in marksSnapshot.courses) {
            final mcNormalizedCode = c.courseCode.trim().toLowerCase().replaceAll(' ', '');
            final mcNormalizedName = c.courseTitle.trim().toLowerCase().replaceAll(' ', '');
            if (tcNormalizedCode == mcNormalizedCode || tcNormalizedName == mcNormalizedName) {
              mc = c;
              break;
            }
          }
        }

        int autoPredictedMca = 60;
        if (mc != null) {
          final scores = mc.weightedScore;
          final totalWeight = scores['totalWeight'] ?? 0.0;
          final average = scores['average'] ?? 0.0;
          if (totalWeight > 0) {
            autoPredictedMca = ((average / totalWeight) * 100).round().clamp(30, 91);
          }
        }
        courseMcas[code] = prefs.getInt('flex_grading_mca_$code') ?? autoPredictedMca;
      }
    }

    setState(() {
      _snapshot = snapshot;
      _marksSnapshot = marksSnapshot;
      _gradingSchemes = gradingSchemes;
      _courseMcas = courseMcas;
      _isLoading = false;
      _selectedSemesterIndex = semesterIndex;
      _selectedGrades = selectedGrades;
    });
  }

  void _updateGrade(int courseIndex, String? grade) {
    setState(() {
      final next = List<String?>.from(_selectedGrades);
      if (courseIndex >= 0 && courseIndex < next.length) {
        next[courseIndex] = grade;
      }
      _selectedGrades = next;
    });
  }

  String _normalizeGrade(String grade) {
    return grade.replaceAll(' ', '').replaceAll('.', '').toUpperCase().trim();
  }

  double? _creditHoursFor(String creditHours) {
    final parsed = double.tryParse(creditHours.trim());
    if (parsed == null || parsed <= 0) {
      return null;
    }
    return parsed;
  }

  double? _gradePointFor(String? grade) {
    if (grade == null) {
      return null;
    }
    return _gradePoints[_normalizeGrade(grade)];
  }

  double? _semesterGpa(
    TranscriptSemester semester, {
    List<String?>? selectedGrades,
  }) {
    var totalQualityPoints = 0.0;
    var totalCreditHours = 0.0;

    for (var index = 0; index < semester.courses.length; index++) {
      final course = semester.courses[index];
      final creditHours = _creditHoursFor(course.creditHours);
      if (creditHours == null) {
        continue;
      }

      final gradeToUse = (selectedGrades != null && index < selectedGrades.length)
          ? selectedGrades[index]
          : course.grade;
      final gradePoint = _gradePointFor(gradeToUse);
      if (gradePoint == null) {
        continue;
      }

      totalQualityPoints += creditHours * gradePoint;
      totalCreditHours += creditHours;
    }

    if (totalCreditHours <= 0) {
      return null;
    }

    return totalQualityPoints / totalCreditHours;
  }

  double? _currentSemesterGpa() {
    final snapshot = _snapshot;
    if (snapshot == null || _selectedSemesterIndex < 0) {
      return null;
    }

    return _semesterGpa(
      snapshot.semesters[_selectedSemesterIndex],
      selectedGrades: _selectedGrades,
    );
  }

  double? _overallCgpa() {
    final snapshot = _snapshot;
    if (snapshot == null || snapshot.semesters.isEmpty) {
      return null;
    }

    var totalQualityPoints = 0.0;
    var totalCreditHours = 0.0;

    for (
      var semesterIndex = 0;
      semesterIndex < snapshot.semesters.length;
      semesterIndex++
    ) {
      final semester = snapshot.semesters[semesterIndex];
      for (
        var courseIndex = 0;
        courseIndex < semester.courses.length;
        courseIndex++
      ) {
        final course = semester.courses[courseIndex];
        final creditHours = _creditHoursFor(course.creditHours);
        if (creditHours == null) {
          continue;
        }

        String? gradeToUse;
        if (semesterIndex == _selectedSemesterIndex &&
            courseIndex < _selectedGrades.length) {
          gradeToUse = _selectedGrades[courseIndex];
        } else {
          gradeToUse = course.grade;
        }

        final gradePoint = _gradePointFor(gradeToUse);
        if (gradePoint == null) {
          continue;
        }

        totalQualityPoints += creditHours * gradePoint;
        totalCreditHours += creditHours;
      }
    }

    if (totalCreditHours <= 0) {
      return null;
    }

    return totalQualityPoints / totalCreditHours;
  }

  @override
  Widget build(BuildContext context) {
    final hasData = _snapshot != null && _snapshot!.semesters.isNotEmpty;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadSnapshot,
                color: _accent,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  children: [
                    _buildHeader(context),
                    if (!hasData) ...[
                      const SizedBox(height: 96),
                      const _EmptyGpaState(),
                    ] else ...[
                      const SizedBox(height: 28),
                      _buildGpaSection(context),
                      const SizedBox(height: 12),
                      _buildLinks(context),
                      const SizedBox(height: 32),
                      _LatestSemesterCalculator(
                        semester: _snapshot!.semesters[_selectedSemesterIndex],
                        selectedGrades: _selectedGrades,
                        gradeOptions: _gradeOptions,
                        gradePoints: _gradePoints,
                        onGradeChanged: _updateGrade,
                        marksSnapshot: _marksSnapshot,
                        gradingSchemes: _gradingSchemes,
                        courseMcas: _courseMcas,
                        onSchemeChanged: _updateGradingScheme,
                        onMcaChanged: _updateCourseMca,
                        onGenerateReport: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => AcademicReportScreen(
                                snapshot: _snapshot!,
                                selectedSemesterIndex: _selectedSemesterIndex,
                                selectedGrades: _selectedGrades,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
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

  Widget _buildHeader(BuildContext context) {
    final semesters = _snapshot?.semesters ?? const <TranscriptSemester>[];
    final semesterName = _selectedSemesterIndex >= 0 && _selectedSemesterIndex < semesters.length
        ? semesters[_selectedSemesterIndex].name.trim()
        : '';

    return PageHeader(title: 'Grades', subtitle: semesterName);
  }

  Widget _buildGpaSection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final semesterGpa = _currentSemesterGpa();
    final cgpa = _overallCgpa();
    final semesterCount = _snapshot?.semesters.length ?? 0;

    Widget figure(String label, String value, String note) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: HeroCard.sub, fontSize: 13)),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  color: HeroCard.fg,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.8,
                  height: 1.15,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(note, style: TextStyle(color: HeroCard.sub, fontSize: 12)),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: HeroCard.fill(isDark), borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What will my GPA be?', style: TextStyle(color: HeroCard.sub, fontSize: 13)),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              semesterGpa == null
                  ? figure('This semester', '—', 'Pick your grades below to see your SGPA')
                  : figure('This semester', _formatFixedDecimal(semesterGpa), 'SGPA if you get these grades'),
              const SizedBox(width: 16),
              figure('Overall', _formatFixedDecimal(cgpa),
                  'CGPA after $semesterCount ${semesterCount == 1 ? 'semester' : 'semesters'}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLinks(BuildContext context) {
    final t = _Tones.of(context);
    Widget row(IconData icon, String title, String note, Widget Function(BuildContext) page) => InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: page)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Icon(icon, size: 20, color: t.muted),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(color: t.ink, fontSize: 14, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 2),
                      Text(note, style: TextStyle(color: t.muted, fontSize: 12)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: t.muted),
              ],
            ),
          ),
        );
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          row(Icons.auto_graph_rounded, 'Plan your graduation CGPA', 'The SGPA you need in each remaining semester',
              (_) => CgpaRoadmapSimulatorScreen(snapshot: _snapshot)),
          Divider(height: 1, color: t.border),
          row(Icons.receipt_long_outlined, 'Transcript', 'All past semesters and grades',
              (_) => Scaffold(appBar: AppBar(titleSpacing: 4, title: const Text('Transcript')), body: const TranscriptScreen())),
        ],
      ),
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
        accent = AppPalette.accent(d);

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, surface, fill, border, accent;
}

class _LatestSemesterCalculator extends StatelessWidget {
  const _LatestSemesterCalculator({
    required this.semester,
    required this.selectedGrades,
    required this.gradeOptions,
    required this.gradePoints,
    required this.onGradeChanged,
    required this.marksSnapshot,
    required this.gradingSchemes,
    required this.courseMcas,
    required this.onSchemeChanged,
    required this.onMcaChanged,
    required this.onGenerateReport,
  });

  final TranscriptSemester semester;
  final List<String?> selectedGrades;
  final List<String> gradeOptions;
  final Map<String, double> gradePoints;
  final ValueChanged2<int, String?> onGradeChanged;
  final MarksSnapshot? marksSnapshot;
  final Map<String, String> gradingSchemes;
  final Map<String, int> courseMcas;
  final ValueChanged2<String, String> onSchemeChanged;
  final ValueChanged2<String, int> onMcaChanged;
  final VoidCallback onGenerateReport;

  double? _pointFor(int index) {
    final grade = index < selectedGrades.length ? selectedGrades[index] : null;
    if (grade == null) return null;
    return gradePoints[grade.replaceAll(' ', '').replaceAll('.', '').toUpperCase()];
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    var totalCreditHours = 0.0;
    var totalQualityPoints = 0.0;
    for (var index = 0; index < semester.courses.length; index++) {
      final creditHours = double.tryParse(semester.courses[index].creditHours.trim()) ?? 0.0;
      final gradePoint = _pointFor(index);
      if (creditHours <= 0 || gradePoint == null) continue;
      totalCreditHours += creditHours;
      totalQualityPoints += creditHours * gradePoint;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your courses', style: TextStyle(color: t.ink, fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4)),
        const SizedBox(height: 2),
        Text('Pick the grade you expect. Your GPA above updates as you go.', style: TextStyle(color: t.muted, fontSize: 13)),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              for (var index = 0; index < semester.courses.length; index++) ...[
                if (index > 0) Divider(height: 1, color: t.border),
                _GradeRow(
                  course: semester.courses[index],
                  selectedGrade: index < selectedGrades.length ? selectedGrades[index] : null,
                  gradeOptions: gradeOptions,
                  gradePoints: gradePoints,
                  onChanged: (grade) => onGradeChanged(index, grade),
                  marksSnapshot: marksSnapshot,
                  gradingSchemes: gradingSchemes,
                  courseMcas: courseMcas,
                  onSchemeChanged: onSchemeChanged,
                  onMcaChanged: onMcaChanged,
                ),
              ],
              Divider(height: 1, color: t.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    Expanded(child: Text('Credits counted', style: TextStyle(color: t.muted, fontSize: 13))),
                    Text(totalCreditHours.toStringAsFixed(1), style: TextStyle(color: t.ink, fontSize: 13, fontWeight: FontWeight.w500)),
                    const SizedBox(width: 24),
                    Text('Quality points', style: TextStyle(color: t.muted, fontSize: 13)),
                    const SizedBox(width: 8),
                    Text(totalQualityPoints.toStringAsFixed(1), style: TextStyle(color: t.ink, fontSize: 13, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onGenerateReport,
            icon: const Icon(Icons.description_outlined, size: 18),
            label: const Text('Generate report'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({
    required this.course,
    required this.selectedGrade,
    required this.gradeOptions,
    required this.gradePoints,
    required this.onChanged,
    required this.marksSnapshot,
    required this.gradingSchemes,
    required this.courseMcas,
    required this.onSchemeChanged,
    required this.onMcaChanged,
  });

  final TranscriptCourse course;
  final String? selectedGrade;
  final List<String> gradeOptions;
  final Map<String, double> gradePoints;
  final ValueChanged<String?> onChanged;
  final MarksSnapshot? marksSnapshot;
  final Map<String, String> gradingSchemes;
  final Map<String, int> courseMcas;
  final ValueChanged2<String, String> onSchemeChanged;
  final ValueChanged2<String, int> onMcaChanged;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dropdownBg = isDark ? AppPalette.dRaised : AppPalette.surface;

    final credits = double.tryParse(course.creditHours)?.toStringAsFixed(1) ?? course.creditHours;

    final normalizedCode = course.code.trim().toUpperCase();
    final scheme = gradingSchemes[normalizedCode] ?? 'absolute';
    final isAbsolute = scheme == 'absolute';
    final mca = courseMcas[normalizedCode] ?? 60;

    MarksCourse? mc;
    if (marksSnapshot != null) {
      final tcCode = course.code.trim().toLowerCase().replaceAll(' ', '');
      final tcName = course.courseName.trim().toLowerCase().replaceAll(' ', '');
      for (final c in marksSnapshot!.courses) {
        if (tcCode == c.courseCode.trim().toLowerCase().replaceAll(' ', '') ||
            tcName == c.courseTitle.trim().toLowerCase().replaceAll(' ', '')) {
          mc = c;
          break;
        }
      }
    }

    double obtained = 0.0;
    double totalWeight = 0.0;
    if (mc != null) {
      final scores = mc.weightedScore;
      obtained = scores['obtained'] ?? 0.0;
      totalWeight = scores['totalWeight'] ?? 0.0;
    }
    final maxPossibleScore = obtained + (100.0 - totalWeight);
    final maxGrade = mc != null
        ? (isAbsolute
            ? GradingUtils.calculateAbsoluteGrade(maxPossibleScore)
            : GradingUtils.calculateRelativeGrade(maxPossibleScore, mca))
        : '—';
    final predictedScore = totalWeight > 0 ? (obtained / totalWeight) * 100 : 0.0;
    final predictedGrade = (mc != null && totalWeight > 0)
        ? (isAbsolute
            ? GradingUtils.calculateAbsoluteGrade(predictedScore)
            : GradingUtils.calculateRelativeGrade(predictedScore, mca))
        : '—';

    final smallStyle = TextStyle(fontFamily: 'Manrope', color: t.ink, fontSize: 12, fontWeight: FontWeight.w500);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(course.courseName, style: TextStyle(color: t.ink, fontSize: 15, fontWeight: FontWeight.w600, height: 1.25)),
                    const SizedBox(height: 2),
                    Text(
                      mc == null
                          ? '$credits credits · no marks yet'
                          : '$credits credits · on track for $predictedGrade, best $maxGrade',
                      style: TextStyle(color: t.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                height: 36,
                padding: const EdgeInsets.only(left: 12, right: 6),
                decoration: BoxDecoration(
                  color: t.fill,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedGrade,
                    isDense: true,
                    dropdownColor: dropdownBg,
                    borderRadius: BorderRadius.circular(22),
                    icon: Icon(Icons.keyboard_arrow_down_rounded, color: t.muted, size: 18),
                    style: TextStyle(fontFamily: 'Manrope', color: t.ink, fontSize: 15, fontWeight: FontWeight.w600),
                    hint: Text('Grade', style: TextStyle(color: t.muted, fontSize: 13)),
                    items: [
                      for (final grade in gradeOptions) DropdownMenuItem<String>(value: grade, child: Text(grade)),
                    ],
                    onChanged: onChanged,
                  ),
                ),
              ),
            ],
          ),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              dense: true,
              visualDensity: VisualDensity.compact,
              minTileHeight: 32,
              shape: const Border(),
              collapsedShape: const Border(),
              iconColor: t.muted,
              collapsedIconColor: t.muted,
              expandedAlignment: Alignment.centerLeft,
              title: Text(
                isAbsolute ? 'Graded absolute' : 'Graded relative, class average $mca%',
                style: TextStyle(color: t.muted, fontSize: 12),
              ),
              children: [
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Grading ', style: TextStyle(color: t.muted, fontSize: 12)),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: scheme,
                      isDense: true,
                      style: smallStyle,
                      dropdownColor: dropdownBg,
                      icon: Icon(Icons.keyboard_arrow_down_rounded, color: t.muted, size: 16),
                      items: const [
                        DropdownMenuItem(value: 'absolute', child: Text('Absolute')),
                        DropdownMenuItem(value: 'relative', child: Text('Relative')),
                      ],
                      onChanged: (val) {
                        if (val != null) onSchemeChanged(normalizedCode, val);
                      },
                    ),
                  ),
                ],
              ),
              if (!isAbsolute)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Class average ', style: TextStyle(color: t.muted, fontSize: 12)),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: mca,
                        isDense: true,
                        style: smallStyle,
                        dropdownColor: dropdownBg,
                        menuMaxHeight: 320,
                        icon: Icon(Icons.keyboard_arrow_down_rounded, color: t.muted, size: 16),
                        items: [
                          for (var val = 30; val <= 91; val++) DropdownMenuItem(value: val, child: Text('$val%')),
                        ],
                        onChanged: (val) {
                          if (val != null) onMcaChanged(normalizedCode, val);
                        },
                      ),
                    ),
                  ],
                ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyGpaState extends StatelessWidget {
  const _EmptyGpaState();

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Column(
      children: [
        Icon(Icons.calculate_outlined, size: 48, color: t.muted),
        const SizedBox(height: 16),
        Text('No grades yet', style: TextStyle(color: t.ink, fontSize: 17, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          'Sync your transcript first, then your courses show up here.',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.muted, fontSize: 14, height: 1.4),
        ),
      ],
    );
  }
}

typedef ValueChanged2<T, U> = void Function(T value, U value2);

String _formatFixedDecimal(double? value, {int fractionDigits = 2}) => value == null ? '-' : value.toStringAsFixed(fractionDigits);
