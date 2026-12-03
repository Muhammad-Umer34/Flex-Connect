import 'package:flutter/material.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/theme/tones.dart';
import 'package:app/widgets/hero_card.dart';

class RelativeGradingCalculatorScreen extends StatefulWidget {
  const RelativeGradingCalculatorScreen({super.key});

  @override
  State<RelativeGradingCalculatorScreen> createState() =>
      _RelativeGradingCalculatorScreenState();
}

class _RelativeGradingCalculatorScreenState
    extends State<RelativeGradingCalculatorScreen> {
  final TextEditingController _mcaController = TextEditingController();
  final TextEditingController _scoreController = TextEditingController();

  double? _inputMca;
  double? _inputScore;
  int? _roundedMca;
  int? _roundedScore;
  String? _grade;



  // The NUCES Official Relative Grading Scheme Table (effective Spring 2020)
  // Maps Rounded MCA (30 to 91) to thresholds for:
  // [F_max, D_min, D+_min, C-_min, C_min, C+_min, B-_min, B_min, B+_min, A-_min, A_min, A+_min]
  static const Map<int, List<int?>> _relativeGradingTable = {
    30: [29, null, null, null, null, 30, 33, 38, 43, 48, 65, 70],
    31: [29, null, null, null, null, 30, 34, 39, 44, 49, 65, 70],
    32: [29, null, null, null, null, 30, 35, 40, 45, 50, 65, 70],
    33: [29, null, null, null, 30, 31, 36, 41, 46, 51, 65, 70],
    34: [29, null, null, null, 30, 32, 37, 42, 47, 52, 65, 70],
    35: [29, null, null, null, 30, 33, 38, 43, 48, 53, 65, 70],
    36: [29, null, null, null, 30, 34, 39, 44, 49, 54, 65, 70],
    37: [29, null, null, null, 30, 35, 40, 45, 50, 55, 65, 70],
    38: [29, null, null, 30, 31, 36, 41, 46, 51, 56, 65, 70],
    39: [29, null, null, 30, 32, 37, 42, 47, 52, 57, 65, 70],
    40: [29, null, null, 30, 33, 38, 43, 48, 53, 58, 65, 70],
    41: [29, null, null, 30, 34, 39, 44, 49, 54, 59, 65, 70],
    42: [29, null, null, 30, 35, 40, 45, 50, 55, 60, 65, 70],
    43: [29, null, 30, 31, 36, 41, 46, 51, 56, 61, 66, 71],
    44: [29, null, 30, 32, 37, 42, 47, 52, 57, 62, 67, 72],
    45: [29, null, 30, 33, 38, 43, 48, 53, 58, 63, 68, 73],
    46: [29, null, 30, 34, 39, 44, 49, 54, 59, 64, 69, 74],
    47: [29, null, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75],
    48: [29, 30, 31, 36, 41, 46, 51, 56, 61, 66, 71, 76],
    49: [29, 30, 32, 37, 42, 47, 52, 57, 62, 67, 72, 77],
    50: [29, null, 30, 33, 38, 43, 48, 53, 58, 63, 68, 73],
    51: [29, null, 30, 34, 39, 44, 49, 54, 59, 64, 69, 74],
    52: [29, null, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75],
    53: [29, 30, 31, 36, 41, 46, 51, 56, 61, 66, 71, 76],
    54: [29, 30, 32, 37, 42, 47, 52, 57, 62, 67, 72, 77],
    55: [29, 30, 33, 38, 43, 48, 53, 58, 63, 68, 73, 78],
    56: [29, 30, 34, 39, 44, 49, 54, 59, 64, 69, 74, 79],
    57: [29, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80],
    58: [30, 31, 36, 41, 46, 51, 56, 61, 66, 71, 76, 81],
    59: [31, 32, 37, 42, 47, 52, 57, 62, 67, 72, 77, 82],
    60: [32, 33, 38, 43, 48, 53, 58, 63, 68, 73, 78, 83],
    61: [33, 34, 39, 44, 49, 54, 59, 64, 69, 74, 79, 84],
    62: [34, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85],
    63: [35, 36, 41, 46, 51, 56, 61, 66, 71, 76, 81, 86],
    64: [36, 37, 42, 47, 52, 57, 62, 67, 72, 77, 82, 87],
    65: [32, 33, 38, 43, 48, 53, 58, 63, 68, 73, 78, 83],
    66: [33, 34, 39, 44, 49, 54, 59, 64, 69, 74, 79, 84],
    67: [34, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85],
    68: [35, 36, 41, 46, 51, 56, 61, 66, 71, 76, 81, 86],
    69: [36, 37, 42, 47, 52, 57, 62, 67, 72, 77, 82, 87],
    70: [37, 38, 43, 48, 53, 58, 63, 68, 73, 78, 83, 88],
    71: [38, 39, 44, 49, 54, 59, 64, 69, 74, 79, 84, 89],
    72: [39, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85, 90],
    73: [40, 41, 46, 51, 56, 61, 66, 71, 76, 81, 86, 91],
    74: [41, 42, 47, 52, 57, 62, 67, 72, 77, 82, 87, 92],
    75: [42, 43, 48, 53, 58, 63, 68, 73, 78, 83, 88, 93],
    76: [43, 44, 49, 54, 59, 64, 69, 74, 79, 84, 89, 94],
    77: [44, 45, 50, 55, 60, 65, 70, 75, 80, 85, 90, 95],
    78: [45, 46, 51, 56, 61, 66, 71, 76, 81, 86, 90, 95],
    79: [46, 47, 52, 57, 62, 67, 72, 77, 82, 87, 90, 95],
    80: [47, 48, 53, 58, 63, 68, 73, 78, 83, 88, 90, 95],
    81: [48, 49, 54, 59, 64, 69, 74, 79, 84, 89, 90, 95],
    82: [49, 50, 55, 60, 65, 70, 75, 80, 85, null, 90, 95],
    83: [49, 50, 56, 61, 66, 71, 76, 81, 86, null, 90, 95],
    84: [49, 50, 57, 62, 67, 72, 77, 82, 87, null, 90, 95],
    85: [49, 50, 58, 63, 68, 73, 78, 83, 88, null, 90, 95],
    86: [49, 50, 59, 64, 69, 74, 79, 84, 89, null, 90, 95],
    87: [49, 50, 60, 65, 70, 75, 80, 85, null, null, 90, 95],
    88: [49, 50, 61, 66, 71, 76, 81, 86, null, null, 90, 95],
    89: [49, 50, 62, 67, 72, 77, 82, 87, null, null, 90, 95],
    90: [49, 50, 63, 68, 73, 78, 83, 88, null, null, 90, 95],
    91: [49, 50, 64, 69, 74, 79, 84, 89, null, null, 90, 95],
  };

  @override
  void initState() {
    super.initState();
    _mcaController.addListener(_calculateGrade);
    _scoreController.addListener(_calculateGrade);
  }

  @override
  void dispose() {
    _mcaController.dispose();
    _scoreController.dispose();
    super.dispose();
  }

  void _calculateGrade() {
    final mcaText = _mcaController.text.trim();
    final scoreText = _scoreController.text.trim();

    if (mcaText.isEmpty || scoreText.isEmpty) {
      setState(() {
        _inputMca = double.tryParse(mcaText);
        _inputScore = double.tryParse(scoreText);
        _roundedMca = null;
        _roundedScore = null;
        _grade = null;
      });
      return;
    }

    final mca = double.tryParse(mcaText);
    final score = double.tryParse(scoreText);

    if (mca == null || mca < 0 || mca > 100 || score == null || score < 0 || score > 100) {
      setState(() {
        _inputMca = mca;
        _inputScore = score;
        _roundedMca = null;
        _roundedScore = null;
        _grade = 'Invalid';
      });
      return;
    }

    final mcaRounded = mca.round();
    final scoreRounded = score.round();

    // Clamp MCA between 30 and 91
    final mcaClamped = mcaRounded.clamp(30, 91);
    final row = _relativeGradingTable[mcaClamped];

    if (row == null) {
      setState(() {
        _inputMca = mca;
        _inputScore = score;
        _roundedMca = mcaRounded;
        _roundedScore = scoreRounded;
        _grade = 'Invalid';
      });
      return;
    }

    String grade = 'F';

    // Thresholds:
    // 0: F_max, 1: D, 2: D+, 3: C-, 4: C, 5: C+, 6: B-, 7: B, 8: B+, 9: A-, 10: A, 11: A+
    final Map<int, Map<String, dynamic>> mapping = {
      11: {'grade': 'A+', 'color': AppPalette.success},
      10: {'grade': 'A', 'color': AppPalette.success},
      9: {'grade': 'A-', 'color': AppPalette.success},
      8: {'grade': 'B+', 'color': AppPalette.success}, // Teal
      7: {'grade': 'B', 'color': AppPalette.success},
      6: {'grade': 'B-', 'color': AppPalette.success},
      5: {'grade': 'C+', 'color': AppPalette.accentNow}, // Indigo
      4: {'grade': 'C', 'color': AppPalette.accentNow},
      3: {'grade': 'C-', 'color': AppPalette.accentNow},
      2: {'grade': 'D+', 'color': AppPalette.warning}, // Amber
      1: {'grade': 'D', 'color': AppPalette.warning},
    };

    // Check starting from A+ down to D
    bool matched = false;
    for (final index in [11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1]) {
      final val = row[index];
      if (val != null && scoreRounded >= val) {
        grade = mapping[index]!['grade'] as String;
        matched = true;
        break;
      }
    }

    if (!matched) {
      grade = 'F';
    }

    setState(() {
      _inputMca = mca;
      _inputScore = score;
      _roundedMca = mcaRounded;
      _roundedScore = scoreRounded;
      _grade = grade;
    });
  }

  List<Map<String, String>> _getGradeRanges(int mcaRounded) {
    final mcaClamped = mcaRounded.clamp(30, 91);
    final row = _relativeGradingTable[mcaClamped];
    if (row == null) return [];

    final gradesList = ['F', 'D', 'D+', 'C-', 'C', 'C+', 'B-', 'B', 'B+', 'A-', 'A', 'A+'];
    final List<Map<String, String>> ranges = [];

    for (int i = 0; i < gradesList.length; i++) {
      final grade = gradesList[i];
      if (grade == 'F') {
        final fMax = row[0]!;
        ranges.add({'grade': 'F', 'range': '$fMax% and below'});
        continue;
      }

      final threshold = row[i];
      if (threshold == null) {
        ranges.add({'grade': grade, 'range': '-'});
        continue;
      }

      int? nextThreshold;
      for (int j = i + 1; j < gradesList.length; j++) {
        if (row[j] != null) {
          nextThreshold = row[j];
          break;
        }
      }

      if (nextThreshold == null) {
        ranges.add({'grade': grade, 'range': '$threshold% and above'});
      } else {
        final maxVal = nextThreshold - 1;
        if (maxVal == threshold) {
          ranges.add({'grade': grade, 'range': '$threshold%'});
        } else {
          ranges.add({'grade': grade, 'range': '$threshold% to $maxVal%'});
        }
      }
    }

    return ranges.reversed.toList();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    final valid = _grade != null && _grade != 'Invalid';
    final tableMca = _roundedMca != null ? _roundedMca!.clamp(30, 91) : 50;
    final ranges = _getGradeRanges(tableMca);

    String? clampNote;
    if (valid && _roundedMca! < 30) {
      clampNote = 'Class Average rounded to $_roundedMca is below 30, so the table for 30 is used.';
    } else if (valid && _roundedMca! > 91) {
      clampNote = 'Class Average rounded to $_roundedMca is above 91, so the table for 91 is used.';
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Relative grade', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text(
            'Estimate your grade from the class average (MCA), using the NUCES relative policy (Spring 2020).',
            style: TextStyle(fontSize: 14, color: t.muted, height: 1.5),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: HeroCard.fill(t.isDark), borderRadius: BorderRadius.circular(22)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('What grade will I get?', style: TextStyle(fontSize: 13, color: HeroCard.sub)),
                const SizedBox(height: 6),
                Text(valid ? _grade! : '—', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.15, color: HeroCard.fg)),
                const SizedBox(height: 4),
                Text(valid ? 'Class average $_inputMca% rounds to $_roundedMca%. Yours $_inputScore% rounds to $_roundedScore%.' : 'Type the class average and your percentage below', style: TextStyle(fontSize: 13, height: 1.45, color: HeroCard.sub)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _mcaController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 18, color: t.ink),
            decoration: const InputDecoration(labelText: 'Class average (MCA)', hintText: '58.4', suffixText: '%'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _scoreController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 18, color: t.ink),
            decoration: const InputDecoration(labelText: 'Your total percentage', hintText: '73.6', suffixText: '%'),
          ),
          const SizedBox(height: 16),
          if (_grade == 'Invalid')
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: t.dangerSoft, borderRadius: BorderRadius.circular(14)),
              child: Text('Please enter valid percentages between 0 and 100.', style: TextStyle(fontSize: 13, color: t.danger)),
            ),
          if (clampNote != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: t.warningSoft, borderRadius: BorderRadius.circular(14)),
                child: Text(clampNote, style: TextStyle(fontSize: 13, color: t.warning, height: 1.4)),
              ),
            ],
          const SizedBox(height: 28),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text('Grading scale', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink))),
              Text('For a class average of $tableMca%', style: TextStyle(fontSize: 13, color: t.muted)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
            child: Column(
              children: [
                for (var i = 0; i < ranges.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: t.border),
                  Builder(builder: (context) {
                    final r = ranges[i];
                    final mine = valid && r['grade'] == _grade;
                    final unused = r['range'] == '-';
                    return Container(
                      color: mine ? t.accentSoft : null,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              unused ? 'Not awarded at this average' : r['range']!,
                              style: TextStyle(fontSize: 14, color: unused ? t.faint : t.ink),
                            ),
                          ),
                          Text(
                            r['grade']!,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: mine ? t.accent : (unused ? t.faint : t.ink)),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
