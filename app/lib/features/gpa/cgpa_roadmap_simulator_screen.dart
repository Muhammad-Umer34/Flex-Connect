import 'dart:math';
import 'package:flutter/material.dart';
import '../../models/transcript_models.dart';
import '../../services/transcript_storage.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/hero_card.dart';

class CgpaRoadmapSimulatorScreen extends StatefulWidget {
  final TranscriptSnapshot? snapshot;

  const CgpaRoadmapSimulatorScreen({super.key, this.snapshot});

  @override
  State<CgpaRoadmapSimulatorScreen> createState() => _CgpaRoadmapSimulatorScreenState();
}

class _CgpaRoadmapSimulatorScreenState extends State<CgpaRoadmapSimulatorScreen> {
  static Color get _accent => AppPalette.accentNow; // Royal Blue

  // Configuration
  int _totalDegreeSemesters = 8;
  double _totalDegreeCredits = 133.0;
  double _targetCgpa = 3.50;

  // Derived state from transcript
  double _completedCredits = 0.0;
  double _completedQualityPoints = 0.0;
  int _completedSemestersCount = 0;
  bool _isLoading = true;

  // Dynamic future semester SGPA values (key: semester number e.g. 5 -> sgpa)
  final Map<int, double> _futureSemesterSgpas = {};

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    TranscriptSnapshot? snapshot = widget.snapshot;
    snapshot ??= await TranscriptStorage.load();

    double compCredits = 0.0;
    double compQp = 0.0;
    int completedSems = 0;

    if (snapshot != null && snapshot.semesters.isNotEmpty) {
      int finishedSemsCount = 0;
      for (final sem in snapshot.semesters) {
        bool hasGradedCourse = false;
        for (final course in sem.courses) {
          final ch = double.tryParse(course.creditHours.trim()) ?? 0.0;
          final cleanGrade = course.grade.replaceAll(' ', '').replaceAll('.', '').toUpperCase();
          final gp = _gradePointFor(course.grade);

          if (ch > 0 && gp != null && cleanGrade != 'I' && cleanGrade != 'W') {
            compCredits += ch;
            compQp += (ch * gp);
            hasGradedCourse = true;
          }
        }
        if (hasGradedCourse) {
          finishedSemsCount++;
        }
      }
      completedSems = finishedSemsCount;
    }

    // Default fallback if no transcript synced yet
    if (compCredits == 0) {
      compCredits = 64.0;
      compQp = 64.0 * 3.20; // 3.20 CGPA default for demo
      completedSems = 4;
    }

    // Initial default required average for future semesters
    final remainingCredits = max(1.0, _totalDegreeCredits - compCredits);
    final reqTotalQp = _targetCgpa * _totalDegreeCredits;
    final reqRemQp = max(0.0, reqTotalQp - compQp);
    final initialAvgFutureSgpa = (reqRemQp / remainingCredits).clamp(0.0, 4.0);

    final futureSgpas = <int, double>{};
    for (int i = completedSems + 1; i <= _totalDegreeSemesters; i++) {
      futureSgpas[i] = double.parse(initialAvgFutureSgpa.toStringAsFixed(2));
    }

    if (mounted) {
      setState(() {
        _completedCredits = compCredits;
        _completedQualityPoints = compQp;
        _completedSemestersCount = completedSems;
        _futureSemesterSgpas.clear();
        _futureSemesterSgpas.addAll(futureSgpas);
        _isLoading = false;
      });
    }
  }

  double? _gradePointFor(String grade) {
    final clean = grade.replaceAll(' ', '').replaceAll('.', '').toUpperCase();
    switch (clean) {
      case 'A+':
      case 'A':
        return 4.0;
      case 'A-':
        return 3.67;
      case 'B+':
        return 3.33;
      case 'B':
        return 3.0;
      case 'B-':
        return 2.67;
      case 'C+':
        return 2.33;
      case 'C':
        return 2.0;
      case 'C-':
        return 1.67;
      case 'D+':
        return 1.33;
      case 'D':
        return 1.0;
      case 'F':
        return 0.0;
      default:
        return null;
    }
  }

  double get _currentCgpa => _completedCredits > 0 ? _completedQualityPoints / _completedCredits : 0.0;

  double get _remainingCredits => max(0.0, _totalDegreeCredits - _completedCredits);

  int get _remainingSemestersCount => max(0, _totalDegreeSemesters - _completedSemestersCount);

  double get _avgCreditsPerFutureSemester =>
      _remainingSemestersCount > 0 ? _remainingCredits / _remainingSemestersCount : 0.0;

  // Calculates required average future SGPA to hit target CGPA
  double get _requiredAvgFutureSgpa {
    if (_remainingCredits <= 0) return 0.0;
    final reqTotalQp = _targetCgpa * _totalDegreeCredits;
    final reqRemQp = reqTotalQp - _completedQualityPoints;
    return reqRemQp / _remainingCredits;
  }

  // Max achievable CGPA assuming 4.00 in all remaining credits
  double get _maxAchievableCgpa {
    if (_totalDegreeCredits <= 0) return 0.0;
    final maxTotalQp = _completedQualityPoints + (_remainingCredits * 4.0);
    return min(4.0, maxTotalQp / _totalDegreeCredits);
  }

  // Simulated projected final CGPA based on current custom sliders
  double get _projectedFinalCgpa {
    if (_totalDegreeCredits <= 0) return 0.0;
    double futureQp = 0.0;
    final chPerSem = _avgCreditsPerFutureSemester;
    _futureSemesterSgpas.forEach((semNum, sgpa) {
      futureQp += (chPerSem * sgpa);
    });
    final totalQp = _completedQualityPoints + futureQp;
    return min(4.0, totalQp / _totalDegreeCredits);
  }

  void _showConfigDialog() {
    int tempSemesters = _totalDegreeSemesters;
    double tempCredits = _totalDegreeCredits;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            backgroundColor: isDark ? AppPalette.dSurface : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Text(
              'Degree settings',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 18,
                color: isDark ? AppPalette.dText : AppPalette.ink,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total credit hours in degree',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppPalette.dText2 : AppPalette.text2,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: tempCredits,
                        min: 120.0,
                        max: 150.0,
                        divisions: 30,
                        activeColor: _accent,
                        label: '${tempCredits.round()} credits',
                        onChanged: (val) {
                          setModalState(() {
                            tempCredits = val;
                          });
                        },
                      ),
                    ),
                    Text(
                      '${tempCredits.round()} credits',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: isDark ? AppPalette.dText : AppPalette.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Total semesters in degree',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppPalette.dText2 : AppPalette.text2,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: tempSemesters.toDouble(),
                        min: 6.0,
                        max: 10.0,
                        divisions: 4,
                        activeColor: _accent,
                        label: '$tempSemesters Semesters',
                        onChanged: (val) {
                          setModalState(() {
                            tempSemesters = val.round();
                          });
                        },
                      ),
                    ),
                    Text(
                      '$tempSemesters semesters',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: isDark ? AppPalette.dText : AppPalette.ink,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: isDark ? AppPalette.dMuted : AppPalette.muted),
                ),
              ),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _totalDegreeCredits = tempCredits;
                    _totalDegreeSemesters = tempSemesters;
                  });
                  Navigator.pop(context);
                  _initData();
                },
                style: FilledButton.styleFrom(backgroundColor: _accent),
                child: const Text('Apply changes'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? AppPalette.dBg : AppPalette.bg;
    final cardBg = isDark ? AppPalette.dSurface : Colors.white;
    final inkColor = isDark ? AppPalette.dText : AppPalette.ink;
    final mutedColor = isDark ? AppPalette.dMuted : AppPalette.muted;

    final reqFutureSgpa = _requiredAvgFutureSgpa;
    final isPossible = reqFutureSgpa <= 4.0;
    final isChallenging = isPossible && reqFutureSgpa > 3.75;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        titleSpacing: 4,
        title: const Text('Graduation CGPA planner'),
        actions: [
          IconButton(
            tooltip: 'Degree settings',
            icon: Icon(Icons.settings_outlined, color: inkColor),
            onPressed: _showConfigDialog,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Current Transcript Snapshot Tile
                  HeroCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Current transcript',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: HeroCard.sub,
                                  letterSpacing: 0,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    _currentCgpa.toStringAsFixed(2),
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w600,
                                      color: HeroCard.fg,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'CGPA',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: HeroCard.sub,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Container(
                          height: 40,
                          width: 1,
                          color: HeroCard.track,
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Completed',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: HeroCard.sub,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_completedSemestersCount} of $_totalDegreeSemesters semesters',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: HeroCard.fg,
                              ),
                            ),
                            Text(
                              '${_completedCredits.round()} of ${_totalDegreeCredits.round()} credits',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: HeroCard.sub,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Target CGPA Selector Slider Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Target graduation CGPA',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: inkColor,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: _accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: Text(
                                _targetCgpa.toStringAsFixed(2),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: _accent,
                            inactiveTrackColor: isDark ? AppPalette.dBorder : AppPalette.border,
                            thumbColor: _accent,
                            overlayColor: _accent.withValues(alpha: 0.2),
                          ),
                          child: Slider(
                            value: _targetCgpa,
                            min: 2.0,
                            max: 4.0,
                            divisions: 40,
                            onChanged: (val) {
                              setState(() {
                                _targetCgpa = val;
                              });
                            },
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('2.00', style: TextStyle(fontSize: 11, color: mutedColor)),
                            Text('3.00', style: TextStyle(fontSize: 11, color: mutedColor)),
                            Text('4.00', style: TextStyle(fontSize: 11, color: mutedColor)),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Feasibility Analysis Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: !isPossible
                          ? (isDark ? AppPalette.dDangerSoft.withValues(alpha: 0.3) : AppPalette.dangerSoft)
                          : (isChallenging
                              ? (isDark ? AppPalette.dWarningSoft.withValues(alpha: 0.3) : AppPalette.warningSoft)
                              : (isDark ? AppPalette.dSuccessSoft.withValues(alpha: 0.3) : AppPalette.successSoft)),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          !isPossible
                              ? Icons.cancel_outlined
                              : (isChallenging ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded),
                          color: !isPossible
                              ? AppPalette.danger
                              : (isChallenging ? AppPalette.warning : AppPalette.success),
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                !isPossible
                                    ? 'Mathematically unattainable'
                                    : (isChallenging ? 'High effort required' : 'On track to target'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0,
                                  color: !isPossible
                                      ? (isDark ? AppPalette.dDanger : AppPalette.dangerDeep)
                                      : (isChallenging
                                          ? (isDark ? AppPalette.dWarning : AppPalette.warningDeep)
                                          : (isDark ? AppPalette.dSuccess : AppPalette.successDeep)),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                !isPossible
                                    ? 'Even with 4.00 SGPA in all remaining semesters, your maximum achievable CGPA is ${_maxAchievableCgpa.toStringAsFixed(2)}.'
                                    : 'You need an average SGPA of ${reqFutureSgpa.toStringAsFixed(2)} across the remaining $_remainingSemestersCount semester${_remainingSemestersCount == 1 ? "" : "s"}.',
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? AppPalette.dText : AppPalette.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Interactive Per-Semester Roadmap Sliders Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Remaining semesters',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: inkColor,
                            ),
                          ),
                          Text(
                            'Drag to set the SGPA you expect each semester',
                            style: TextStyle(fontSize: 12, color: mutedColor),
                          ),
                        ],
                      )),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Final CGPA ${_projectedFinalCgpa.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _accent,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // List of sliders for future semesters
                  if (_futureSemesterSgpas.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        'You have completed every semester of your degree.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: mutedColor, fontSize: 13),
                      ),
                    )
                  else
                    Column(
                      children: _futureSemesterSgpas.entries.map((entry) {
                        final semNum = entry.key;
                        final sgpa = entry.value;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Semester $semNum',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: inkColor,
                                    ),
                                  ),
                                  Text(
                                    sgpa.toStringAsFixed(2),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _accent,
                                    ),
                                  ),
                                ],
                              ),
                              SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: _accent,
                                  inactiveTrackColor: isDark ? AppPalette.dBorder : AppPalette.border,
                                  thumbColor: _accent,
                                  trackHeight: 3,
                                ),
                                child: Slider(
                                  value: sgpa,
                                  min: 0.0,
                                  max: 4.0,
                                  divisions: 40,
                                  onChanged: (val) {
                                    setState(() {
                                      _futureSemesterSgpas[semNum] = double.parse(val.toStringAsFixed(2));
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
    );
  }
}
