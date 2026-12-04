import 'package:flutter/material.dart';

import '../../models/transcript_models.dart';
import '../../services/transcript_storage.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/hero_card.dart';

class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({super.key});

  @override
  State<TranscriptScreen> createState() => TranscriptScreenState();
}

class TranscriptScreenState extends State<TranscriptScreen> {
  TranscriptSnapshot? _snapshot;
  bool _isLoading = true;
  final Set<int> _expandedIndices = {};


  @override
  void initState() {
    super.initState();
    _loadTranscript();
  }

  Future<void> reload() => _loadTranscript();

  Future<void> _loadTranscript() async {
    final snapshot = await TranscriptStorage.load();
    if (!mounted) {
      return;
    }

    setState(() {
      _snapshot = snapshot;
      _isLoading = false;
      _expandedIndices.clear();
      if (snapshot != null && snapshot.semesters.isNotEmpty) {
        _expandedIndices.add(snapshot.semesters.length - 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final hasData = _snapshot != null && _snapshot!.semesters.isNotEmpty;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadTranscript,
                color: t.accent,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    if (!hasData) ...[
                      const SizedBox(height: 96),
                      const _EmptyTranscriptState(),
                    ] else ...[
                      const SizedBox(height: 8),
                      _Overview(semesters: _snapshot!.semesters),
                      const SizedBox(height: 24),
                      Text('Semesters', style: TextStyle(color: t.ink, fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4)),
                      const SizedBox(height: 2),
                      Text('Newest first. Tap one to see its courses.', style: TextStyle(color: t.muted, fontSize: 13)),
                      const SizedBox(height: 14),
                      for (var index = 0; index < _snapshot!.semesters.length; index++) ...[
                        if (index > 0) const SizedBox(height: 10),
                        _buildSemesterCardItem(index),
                      ],
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSemesterCardItem(int index) {
    final reversedIndex = _snapshot!.semesters.length - 1 - index;
    return _SemesterTranscriptCard(
      semester: _snapshot!.semesters[reversedIndex],
      isExpanded: _expandedIndices.contains(reversedIndex),
      onTap: () {
        setState(() {
          if (!_expandedIndices.remove(reversedIndex)) {
            _expandedIndices.add(reversedIndex);
          }
        });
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
        border = d ? AppPalette.dBorder : AppPalette.border,
        accent = AppPalette.accent(d),
        accentSoft = d ? AppPalette.dAccentSoft : AppPalette.accentSoft;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, surface, border, accent, accentSoft;
}

/// "Fall 2023" -> "F23"; anything else falls back to its position.
String _shortSemester(String name, int index) {
  final m = RegExp(r'^\s*([A-Za-z])[A-Za-z]*\s+\d{2}(\d{2})\s*$').firstMatch(name);
  return m != null ? '${m.group(1)!.toUpperCase()}${m.group(2)}' : '${index + 1}';
}

class _Overview extends StatelessWidget {
  const _Overview({required this.semesters});

  final List<TranscriptSemester> semesters;

  @override
  Widget build(BuildContext context) {
    final latest = semesters.last;
    final totalCourses = semesters.fold<int>(0, (sum, sem) => sum + sem.courses.length);
    final earned = semesters.fold<double>(0, (sum, sem) => sum + (double.tryParse(sem.creditsEarned ?? '') ?? 0));
    final sgpas = [for (final s in semesters) double.tryParse(s.sgpa ?? '')];
    final hasTrend = sgpas.whereType<double>().length >= 2;
    final earnedText = earned > 0 ? ', ${earned.toStringAsFixed(earned % 1 == 0 ? 0 : 1)} credits earned' : '';

    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cumulative GPA', style: TextStyle(color: HeroCard.sub, fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            latest.cgpa ?? '—',
            style: TextStyle(color: HeroCard.fg, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1.4, height: 1.1),
          ),
          const SizedBox(height: 4),
          Text(
            '${semesters.length} ${semesters.length == 1 ? 'semester' : 'semesters'}, $totalCourses ${totalCourses == 1 ? 'course' : 'courses'}$earnedText',
            style: TextStyle(color: HeroCard.sub, fontSize: 13),
          ),
          if (hasTrend) ...[
            const SizedBox(height: 20),
            Semantics(
              label: 'SGPA by semester',
              child: SizedBox(
                height: 96,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < semesters.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                sgpas[i]?.toStringAsFixed(2) ?? '',
                                style: TextStyle(
                                  color: i == semesters.length - 1 ? HeroCard.fg : HeroCard.sub,
                                  fontSize: 11,
                                  fontWeight: i == semesters.length - 1 ? FontWeight.w600 : FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                height: 52 * ((sgpas[i] ?? 0) / 4).clamp(0.04, 1.0),
                                decoration: BoxDecoration(
                                  color: i == semesters.length - 1 ? HeroCard.fg : HeroCard.track,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(_shortSemester(semesters[i].name, i), style: TextStyle(color: HeroCard.sub, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SemesterTranscriptCard extends StatelessWidget {
  const _SemesterTranscriptCard({
    required this.semester,
    required this.isExpanded,
    required this.onTap,
  });

  final TranscriptSemester semester;
  final bool isExpanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final stats = [
      if (semester.sgpa != null) ('SGPA', semester.sgpa!),
      if (semester.cgpa != null) ('CGPA', semester.cgpa!),
      if (semester.creditsEarned != null) ('Credits', semester.creditsEarned!),
    ];

    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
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
                          semester.name.isNotEmpty ? semester.name : 'Semester',
                          style: TextStyle(fontFamily: 'Manrope', color: t.ink, fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        if (stats.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 16,
                            children: [
                              for (final (label, value) in stats)
                                Text.rich(
                                  TextSpan(children: [
                                    TextSpan(text: '$label ', style: TextStyle(color: t.muted)),
                                    TextSpan(
                                      text: value.isNotEmpty ? value : '—',
                                      style: TextStyle(fontFamily: 'Manrope', color: t.ink, fontWeight: FontWeight.w500),
                                    ),
                                  ]),
                                  style: const TextStyle(fontSize: 13),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: t.muted),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !isExpanded
                ? const SizedBox(width: double.infinity)
                : Container(
                    width: double.infinity,
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: semester.courses.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Text('No courses recorded for this semester.', style: TextStyle(color: t.muted, fontSize: 12)),
                          )
                        : Column(
                            children: [
                              for (var i = 0; i < semester.courses.length; i++) ...[
                                if (i > 0) Divider(height: 1, color: t.border),
                                _TranscriptCourseRow(course: semester.courses[i]),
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

class _TranscriptCourseRow extends StatelessWidget {
  const _TranscriptCourseRow({required this.course});

  final TranscriptCourse course;

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final details = [
      if (course.code.isNotEmpty) course.code,
      if (course.creditHours.isNotEmpty) '${course.creditHours} credits',
      if (course.section.isNotEmpty) 'Section ${course.section}',
      if (course.type.isNotEmpty) course.type,
      if (course.remarks.isNotEmpty) course.remarks,
    ].join('   ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.courseName.isNotEmpty ? course.courseName : '—',
                  style: TextStyle(color: t.ink, fontSize: 14, fontWeight: FontWeight.w500, height: 1.25),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(details, style: TextStyle(color: t.muted, fontSize: 12)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                course.grade.isNotEmpty ? course.grade : '—',
                style: TextStyle(color: t.ink, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              if (course.points.isNotEmpty) Text('${course.points} pts', style: TextStyle(color: t.muted, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyTranscriptState extends StatelessWidget {
  const _EmptyTranscriptState();

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Column(
      children: [
        Icon(Icons.receipt_long_outlined, size: 40, color: t.muted),
        const SizedBox(height: 16),
        Text(
          'Your transcript shows up here',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.ink, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          'Sync with the portal from Home to load your semesters.',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.muted, fontSize: 13, height: 1.5),
        ),
      ],
    );
  }
}
