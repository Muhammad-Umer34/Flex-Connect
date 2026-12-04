import 'package:flutter/material.dart';
import 'package:app/widgets/hero_card.dart';

import '../../../models/attendance_models.dart';
import '../../../models/course_bunk_status.dart';
import '../../../models/marks_models.dart';
import 'package:app/theme/app_palette.dart';

/// "EE3009-Computer Architecture (BCS-6B)" -> "Computer Architecture".
String cleanCourseName(AttendanceCourse c) {
  var t = (c.heading.isNotEmpty ? c.heading : c.courseTitle).trim();
  if (t.isEmpty) return c.displayTitle;
  t = t.replaceFirst(RegExp(r'^[A-Z]{2,4}\s?\d{3,4}\s*[-:]\s*'), '');
  t = t.replaceFirst(RegExp(r'\s*\([^)]*\)\s*$'), '');
  return t.isEmpty ? c.displayTitle : t;
}

/// Courses as a stack of cards, like a wallet. The most at-risk course sits in
/// front, open; tapping a card behind brings it forward.
class CourseWallet extends StatefulWidget {
  const CourseWallet({
    super.key,
    required this.statuses,
    required this.marksFor,
    required this.onOpen,
  });

  /// Sorted most at risk first.
  final List<CourseBunkStatus> statuses;
  final MarksCourse? Function(AttendanceCourse) marksFor;
  final ValueChanged<AttendanceCourse> onOpen;

  @override
  State<CourseWallet> createState() => _CourseWalletState();
}

class _CourseWalletState extends State<CourseWallet> {
  static const _peek = 54.0;
  static const _frontHeight = 256.0;
  int _selected = 0;

  @override
  void didUpdateWidget(covariant CourseWallet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selected >= widget.statuses.length) _selected = 0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final n = widget.statuses.length;
    // Back of the stack = least at risk; the selected course is always in front.
    final order = [
      for (var i = n - 1; i >= 0; i--)
        if (i != _selected) i,
      _selected,
    ];
    final back = isDark ? const Color(0xFF16213A) : const Color(0xFFD3DCF2);
    final front = HeroCard.fill(isDark);
    final instant = MediaQuery.of(context).disableAnimations;

    return SizedBox(
      height: _peek * (n - 1) + _frontHeight,
      child: Stack(
        children: [
          for (var pos = 0; pos < n; pos++)
            _positioned(
              key: ValueKey(order[pos]),
              index: order[pos],
              top: pos * _peek,
              isFront: pos == n - 1,
              color: Color.lerp(back, front, n == 1 ? 1 : pos / (n - 1))!,
              instant: instant,
            ),
        ],
      ),
    );
  }

  Widget _positioned({
    required Key key,
    required int index,
    required double top,
    required bool isFront,
    required Color color,
    required bool instant,
  }) {
    final status = widget.statuses[index];
    final onColor = color.computeLuminance() > 0.35 ? AppPalette.lInk : Colors.white;
    return AnimatedPositioned(
      key: key,
      duration: instant ? Duration.zero : const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      top: top,
      left: 0,
      right: 0,
      height: isFront ? _frontHeight : _frontHeight - 30,
      child: Semantics(
        button: true,
        label: isFront
            ? '${cleanCourseName(status.course)}, open course'
            : '${cleanCourseName(status.course)}, ${status.percentage.toStringAsFixed(1)} percent. Show this course',
        child: GestureDetector(
          onTap: () => isFront ? widget.onOpen(status.course) : setState(() => _selected = index),
          child: AnimatedContainer(
            duration: instant ? Duration.zero : const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(26)),
            padding: const EdgeInsets.fromLTRB(20, 17, 20, 20),
            child: isFront ? _FrontCard(status: status, marks: widget.marksFor(status.course)) : _CardTitle(status: status, color: onColor),
          ),
        ),
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.status, required this.color});

  final CourseBunkStatus status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final hasLectures = status.total > 0;
    return Align(
      alignment: Alignment.topLeft,
      child: Row(
        children: [
          Expanded(
            child: Text(
              cleanCourseName(status.course),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            hasLectures ? '${status.percentage.toStringAsFixed(1)}%' : '—',
            style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _FrontCard extends StatelessWidget {
  const _FrontCard({required this.status, required this.marks});

  final CourseBunkStatus status;
  final MarksCourse? marks;

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final sub = white.withValues(alpha: 0.74);
    const care = HeroCard.care;
    final c = status.course;
    final hasLectures = status.total > 0;
    final ratio = hasLectures ? status.attended / status.total : 0.0;

    final scores = marks?.weightedScore;
    final weight = scores?['totalWeight'] ?? 0.0;
    final obtained = scores?['obtained'] ?? 0.0;
    final marksText = weight > 0
        ? (obtained == obtained.roundToDouble() ? obtained.toStringAsFixed(0) : obtained.toStringAsFixed(1))
        : '—';

    final String bigValue;
    final String bigLabel;
    final String note;
    final bool needsCare;
    if (!hasLectures) {
      bigValue = '—';
      bigLabel = 'No lectures yet';
      note = 'Attendance shows up after the first lecture is marked';
      needsCare = false;
    } else if (status.isBelow80) {
      final k = status.minConsecutiveToAttend;
      bigValue = '$k';
      bigLabel = k == 1 ? 'Class to attend' : 'Classes to attend';
      note = 'Below 80%: attend the next $k in a row to recover';
      needsCare = true;
    } else {
      final k = status.maxMissable;
      bigValue = '$k';
      bigLabel = k == 1 ? 'Absence left' : 'Absences left';
      note = k == 0
          ? "At the limit: don't miss the next class"
          : k == 1
              ? 'You can miss one more class and stay above 80%'
              : 'You can miss $k more classes and stay above 80%';
      needsCare = k <= 1;
    }

    String fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    Widget stat(String value, String label, {bool warn = false, String? outOf}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(text: value, children: [
                if (outOf != null) TextSpan(text: ' / $outOf', style: TextStyle(color: sub, fontSize: 18, fontWeight: FontWeight.w500, letterSpacing: 0)),
              ]),
              style: const TextStyle(color: white, fontSize: 38, fontWeight: FontWeight.w700, letterSpacing: -1.2, height: 1.1),
            ),
            Text(label, style: TextStyle(color: warn ? care : sub, fontSize: 12)),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                cleanCourseName(c),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: white, fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              hasLectures ? '${status.percentage.toStringAsFixed(1)}%' : '—',
              style: const TextStyle(color: white, fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${c.courseCode.isNotEmpty ? c.courseCode : c.displayTitle}   ${status.attended} of ${status.total} lectures attended',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: sub, fontSize: 13),
        ),
        const Spacer(),
        Row(
          children: [
            stat(bigValue, bigLabel, warn: needsCare),
            const SizedBox(width: 28),
            stat(marksText, weight > 0 ? 'Marks so far' : 'No marks yet', outOf: weight > 0 ? fmt(weight) : null),
          ],
        ),
        const SizedBox(height: 16),
        _Bar(value: ratio),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(note, maxLines: 2, style: TextStyle(color: sub, fontSize: 12, height: 1.35)),
            ),
            const SizedBox(width: 10),
            const Text('Open', style: TextStyle(color: white, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_forward_rounded, color: white, size: 16),
          ],
        ),
      ],
    );
  }
}

/// White attendance bar on the card, with a tick at the 80% line.
class _Bar extends StatelessWidget {
  const _Bar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      return SizedBox(
        height: 14,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Container(
              height: 6,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.24), borderRadius: BorderRadius.circular(3)),
            ),
            Container(
              height: 6,
              width: w * value.clamp(0.0, 1.0),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3)),
            ),
            Positioned(
              left: w * 0.8 - 1,
              child: Container(
                width: 2,
                height: 14,
                decoration: BoxDecoration(color: HeroCard.care, borderRadius: BorderRadius.circular(1)),
              ),
            ),
          ],
        ),
      );
    });
  }
}
