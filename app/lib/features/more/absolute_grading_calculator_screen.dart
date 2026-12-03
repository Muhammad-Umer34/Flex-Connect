import 'package:flutter/material.dart';
import 'package:app/theme/tones.dart';
import 'package:app/widgets/hero_card.dart';

class AbsoluteGradingCalculatorScreen extends StatefulWidget {
  const AbsoluteGradingCalculatorScreen({super.key});

  @override
  State<AbsoluteGradingCalculatorScreen> createState() => _AbsoluteGradingCalculatorScreenState();
}

class _AbsoluteGradingCalculatorScreenState extends State<AbsoluteGradingCalculatorScreen> {
  final TextEditingController _scoreController = TextEditingController();
  double? _score;
  int? _roundedScore;
  String? _grade;

  // NUCES absolute policy (Spring 2020): lowest rounded % for each grade.
  static const _scale = [
    (90, 'A+', '90% and above'), (86, 'A', '86% to 89%'), (82, 'A-', '82% to 85%'),
    (78, 'B+', '78% to 81%'), (74, 'B', '74% to 77%'), (70, 'B-', '70% to 73%'),
    (66, 'C+', '66% to 69%'), (62, 'C', '62% to 65%'), (58, 'C-', '58% to 61%'),
    (54, 'D+', '54% to 57%'), (50, 'D', '50% to 53%'), (0, 'F', '49% and below'),
  ];

  @override
  void initState() {
    super.initState();
    _scoreController.addListener(_calculateGrade);
  }

  @override
  void dispose() {
    _scoreController.dispose();
    super.dispose();
  }

  void _calculateGrade() {
    final text = _scoreController.text.trim();
    final score = double.tryParse(text);
    setState(() {
      if (text.isEmpty) {
        _score = _roundedScore = _grade = null;
      } else if (score == null || score < 0 || score > 100) {
        _score = _roundedScore = null;
        _grade = 'Invalid';
      } else {
        _score = score;
        _roundedScore = score.round();
        _grade = _scale.firstWhere((s) => _roundedScore! >= s.$1).$2;
      }
    });
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    final valid = _grade != null && _grade != 'Invalid';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Absolute grade', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text('Turn your course percentage into a grade, using the NUCES absolute policy (Spring 2020).',
              style: TextStyle(fontSize: 14, color: t.muted, height: 1.5)),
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
                Text(valid ? '${_fmt(_score!)}% rounds to $_roundedScore%' : 'Type your total percentage below', style: TextStyle(fontSize: 13, height: 1.45, color: HeroCard.sub)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _scoreController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 18, color: t.ink),
            decoration: InputDecoration(
              labelText: 'Your total percentage',
              hintText: '73.6',
              suffixText: '%',
              suffixIcon: _scoreController.text.isEmpty
                  ? null
                  : IconButton(tooltip: 'Clear', icon: Icon(Icons.close_rounded, size: 18, color: t.muted), onPressed: _scoreController.clear),
            ),
          ),
          const SizedBox(height: 16),
          if (_grade == 'Invalid')
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: t.dangerSoft, borderRadius: BorderRadius.circular(14)),
              child: Text('Please enter a valid percentage between 0 and 100.', style: TextStyle(fontSize: 13, color: t.danger)),
            ),
          const SizedBox(height: 28),
          Text('Grading scale', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink)),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
            child: Column(
              children: [
                for (var i = 0; i < _scale.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: t.border),
                  Container(
                    color: _grade == _scale[i].$2 ? t.accentSoft : null,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    child: Row(
                      children: [
                        Expanded(child: Text(_scale[i].$3, style: TextStyle(fontSize: 14, color: t.ink))),
                        Text(_scale[i].$2,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _grade == _scale[i].$2 ? t.accent : t.ink)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
