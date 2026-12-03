import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/semester_info.dart';
import '../models/transcript_models.dart';
import '../models/attendance_models.dart';
import '../services/transcript_storage.dart';
import '../services/attendance_storage.dart';
import '../services/semester_selection.dart';
import 'package:app/theme/app_palette.dart';

class SemesterSelectionSheet extends StatelessWidget {
  const SemesterSelectionSheet({
    super.key,
    required this.currentSelectedCode,
    required this.semesters,
    required this.onSemesterSelected,
  });

  final String? currentSelectedCode;
  final List<SemesterInfo> semesters;
  final ValueChanged<String> onSemesterSelected;

  static Color get _accent => AppPalette.accentNow; // Royal Blue

  static Future<void> show(
    BuildContext context, {
    String? currentSelectedCode,
    TranscriptSnapshot? transcriptSnapshot,
    AttendanceSnapshot? attendanceSnapshot,
    required ValueChanged<String> onSemesterSelected,
  }) async {
    List<SemesterInfo> semesters;
    if (transcriptSnapshot != null || attendanceSnapshot != null) {
      semesters = SemesterInfo.fromSnapshots(
        transcript: transcriptSnapshot,
        attendance: attendanceSnapshot,
      );
    } else {
      final transcript = await TranscriptStorage.load();
      final attendance = await AttendanceStorage.load();
      semesters = SemesterInfo.fromSnapshots(
        transcript: transcript,
        attendance: attendance,
      );
    }

    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SemesterSelectionSheet(
        currentSelectedCode: currentSelectedCode ?? SemesterSelection.code.value,
        semesters: semesters,
        onSemesterSelected: onSemesterSelected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppPalette.dText : AppPalette.ink;
    final muted = isDark ? AppPalette.dMuted : AppPalette.muted;
    final sheetBg = isDark ? AppPalette.dSurface : Colors.white;
    final cardBorder = isDark ? AppPalette.dBorder : AppPalette.border;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            // Drag Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppPalette.dBorderStrong : AppPalette.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? _accent.withValues(alpha: 0.15)
                          : AppPalette.accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      color: _accent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Switch semester',
                          style: TextStyle(
                            color: ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'View attendance, marks & records for another term',
                          style: TextStyle(
                            color: muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: muted, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Info note
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? AppPalette.dBg.withValues(alpha: 0.6)
                    : AppPalette.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: muted, size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Semesters only conclude when the next semester is recorded on your transcript.',
                      style: TextStyle(
                        fontSize: 11,
                        color: muted,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Divider(color: cardBorder, height: 1),
            // List of Semesters
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                itemCount: semesters.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final sem = semesters[index];
                  final isSelected = sem.code == currentSelectedCode;

                  return InkWell(
                    onTap: () async {
                      try {
                        HapticFeedback.selectionClick();
                      } catch (_) {}
                      await SemesterSelection.select(sem.code);
                      onSemesterSelected(sem.code);
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isDark
                                ? _accent.withValues(alpha: 0.12)
                                : AppPalette.accentSoft)
                            : (isDark ? AppPalette.dBg : AppPalette.fill),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: isSelected
                              ? _accent
                              : Colors.transparent,
                          width: 1.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: isSelected ? _accent : muted,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      sem.name,
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 15,
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildStatusBadge(sem, isDark),
                                  ],
                                ),
                                if (sem.sgpa != null ||
                                    sem.cgpa != null ||
                                    sem.courseCount > 0) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    [
                                      if (sem.courseCount > 0)
                                        '${sem.courseCount} ${sem.courseCount == 1 ? "Course" : "Courses"}',
                                      if (sem.sgpa != null && sem.sgpa!.isNotEmpty)
                                        'SGPA: ${sem.sgpa}',
                                      if (sem.cgpa != null && sem.cgpa!.isNotEmpty)
                                        'CGPA: ${sem.cgpa}',
                                    ].join(' • '),
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(SemesterInfo sem, bool isDark) {
    if (sem.isCurrent) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppPalette.success.withValues(alpha: isDark ? 0.2 : 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'Current',
          style: TextStyle(
            color: AppPalette.success,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isDark
            ? AppPalette.dBorder.withValues(alpha: 0.5)
            : AppPalette.fill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Ended',
        style: TextStyle(
          color: isDark ? AppPalette.dMuted : AppPalette.muted,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
    );
  }
}
