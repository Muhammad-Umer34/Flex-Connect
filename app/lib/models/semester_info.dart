import 'transcript_models.dart';
import 'attendance_models.dart';

class SemesterInfo {
  final String code;
  final String name;
  final bool isEnded;
  final bool isCurrent;
  final String? sgpa;
  final String? cgpa;
  final int courseCount;

  const SemesterInfo({
    required this.code,
    required this.name,
    required this.isEnded,
    required this.isCurrent,
    this.sgpa,
    this.cgpa,
    this.courseCount = 0,
  });

  static String codeFromName(String semName) {
    final parts = semName.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      final term = parts[0].toLowerCase();
      final yr = int.tryParse(parts[1]);
      if (yr != null) {
        int tCode = 3; // Fall
        if (term.contains('spring')) {
          tCode = 1;
        } else if (term.contains('summer')) {
          tCode = 2;
        }
        return '$yr$tCode';
      }
    }
    return semName.replaceAll(RegExp(r'\D'), '');
  }

  static List<SemesterInfo> fromSnapshots({
    TranscriptSnapshot? transcript,
    AttendanceSnapshot? attendance,
  }) {
    final list = <SemesterInfo>[];

    if (transcript != null && transcript.semesters.isNotEmpty) {
      final sems = transcript.semesters;
      final total = sems.length;

      for (int i = 0; i < total; i++) {
        final sem = sems[i];
        final name = sem.name.trim();
        final code = codeFromName(name);
        // Only consider that a semester has ended when a next semester is added to the transcript
        final isEnded = i < total - 1;
        final isCurrent = i == total - 1;

        list.add(SemesterInfo(
          code: code.isNotEmpty ? code : 'sem_$i',
          name: name.isNotEmpty ? name : 'Semester ${i + 1}',
          isEnded: isEnded,
          isCurrent: isCurrent,
          sgpa: sem.sgpa,
          cgpa: sem.cgpa,
          courseCount: sem.courses.length,
        ));
      }

      // Sort descending (latest/current semester first)
      list.sort((a, b) => (int.tryParse(b.code) ?? 0).compareTo(int.tryParse(a.code) ?? 0));
      return list;
    }

    if (attendance != null && attendance.semesters.isNotEmpty) {
      final sems = attendance.semesters;
      final total = sems.length;

      for (int i = 0; i < total; i++) {
        final sem = sems[i];
        final isEnded = i < total - 1;
        final isCurrent = i == total - 1;

        list.add(SemesterInfo(
          code: sem.id.trim(),
          name: sem.name.trim().isNotEmpty ? sem.name.trim() : 'Semester ${sem.id}',
          isEnded: isEnded,
          isCurrent: isCurrent,
          courseCount: attendance.courses.length,
        ));
      }

      list.sort((a, b) => (int.tryParse(b.code) ?? 0).compareTo(int.tryParse(a.code) ?? 0));
      return list;
    }

    return const [
      SemesterInfo(
        code: '',
        name: 'Current Semester',
        isEnded: false,
        isCurrent: true,
      ),
    ];
  }
}
