import 'package:flutter/material.dart';
import '../../../models/timetable_models.dart';
import '../utils/timetable_utils.dart';
import 'package:app/theme/app_palette.dart';

class TimetableGridView extends StatelessWidget {
  const TimetableGridView({
    super.key,
    required this.customEvents,
    required this.gridBoundaryKey,
    required this.selectedSection,
    required this.snapshot,
    required this.onExportGridToGallery,
    required this.onEventPressed,
  });

  final List<TimetableDayEvent> customEvents;
  final GlobalKey gridBoundaryKey;
  final String? selectedSection;
  final TimetableSnapshot? snapshot;
  final VoidCallback onExportGridToGallery;
  final ValueChanged<TimetableDayEvent> onEventPressed;

  static Color get _ink => AppPalette.isDarkNow ? AppPalette.dText : AppPalette.ink;
  static Color get _muted => AppPalette.isDarkNow ? AppPalette.dMuted : AppPalette.muted;
  static Color get _accent => AppPalette.accentNow;

  List<int> _getEventBlockIndices(TimetableDayEvent event) {
    final blockTimes = ["08:30-10:00", "10:00-11:30", "11:30-13:00", "13:00-14:30", "14:30-16:00", "16:00-17:30", "17:30-19:00", "19:00-20:30"];

    try {
      final parts = event.time.split('-');
      if (parts.length != 2) return [0];
      final start = parts[0].trim();
      final end = parts[1].trim();

      int startIndex = -1;
      int endIndex = -1;

      for (int i = 0; i < blockTimes.length; i++) {
        final bParts = blockTimes[i].split('-');
        if (bParts[0].trim() == start) {
          startIndex = i;
        }
        if (bParts[1].trim() == end) {
          endIndex = i;
        }
      }

      if (startIndex == -1) {
        startIndex = 0;
        int minDiff = 9999;
        for (int i = 0; i < blockTimes.length; i++) {
          final bStart = blockTimes[i].split('-')[0].trim();
          final diff = _diffInMinutes(start, bStart);
          if (diff < minDiff) {
            minDiff = diff;
            startIndex = i;
          }
        }
      }

      if (endIndex == -1) {
        endIndex = startIndex;
        int minDiff = 9999;
        for (int i = 0; i < blockTimes.length; i++) {
          final bEnd = blockTimes[i].split('-')[1].trim();
          final diff = _diffInMinutes(end, bEnd);
          if (diff < minDiff) {
            minDiff = diff;
            endIndex = i;
          }
        }
      }

      final List<int> indices = [];
      for (int i = startIndex; i <= endIndex; i++) {
        indices.add(i);
      }
      return indices;
    } catch (_) {
      return [0];
    }
  }

  int _diffInMinutes(String t1, String t2) {
    try {
      final p1 = t1.split(':');
      final p2 = t2.split(':');
      int h1 = int.parse(p1[0]);
      int m1 = int.parse(p1[1].replaceAll(RegExp(r'[^0-9]'), ''));
      int h2 = int.parse(p2[0]);
      int m2 = int.parse(p2[1].replaceAll(RegExp(r'[^0-9]'), ''));
      if (h1 < 8) h1 += 12;
      if (h2 < 8) h2 += 12;
      return ((h1 * 60 + m1) - (h2 * 60 + m2)).abs();
    } catch (_) {
      return 9999;
    }
  }

  Widget _buildGridCell(List<TimetableDayEvent> cellEvents, bool isDark) {
    if (cellEvents.isEmpty) {
      return const SizedBox(height: 110);
    }

    final hasClash = cellEvents.length > 1;

    return Container(
      height: 110,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: hasClash ? AppPalette.danger.withValues(alpha: 0.08) : Colors.transparent),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (hasClash) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: AppPalette.danger, borderRadius: BorderRadius.circular(4)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 10, color: AppPalette.onAccentNow),
                  SizedBox(width: 3),
                  Text(
                    'Clash',
                    style: TextStyle(color: AppPalette.onAccentNow, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
          ],
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: cellEvents.length,
              itemBuilder: (context, index) {
                final event = cellEvents[index];
                final deptColor = getDeptColor(event.section.split('-')[0]);

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: GestureDetector(
                    onTap: () => onEventPressed(event),
                    child: Container(
                      width: 178,
                      padding: const EdgeInsets.fromLTRB(6, 7, 9, 7),
                      decoration: BoxDecoration(
                        color: isDark ? deptColor.withValues(alpha: 0.22) : deptColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        // Uniform border: Flutter can't paint rounded corners with mixed side colours.
                        border: Border.all(color: hasClash ? AppPalette.danger.withValues(alpha: 0.6) : deptColor.withValues(alpha: 0.3), width: 0.8),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            decoration: BoxDecoration(color: hasClash ? AppPalette.danger : deptColor, borderRadius: BorderRadius.circular(2)),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  event.course,
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: isDark ? AppPalette.dText : AppPalette.ink, height: 1.18),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(Icons.location_on_outlined, size: 12, color: deptColor),
                                    const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        event.room,
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? AppPalette.dText2 : AppPalette.ink2),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Icon(Icons.group_outlined, size: 11, color: isDark ? AppPalette.dMuted : AppPalette.muted),
                                    const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        event.section,
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? AppPalette.dMuted : AppPalette.muted),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                if (event.teacher.trim().isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Icon(Icons.person_outline_rounded, size: 11, color: isDark ? AppPalette.dMuted : AppPalette.muted),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: Text(
                                          event.teacher.trim(),
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: isDark ? AppPalette.dMuted : AppPalette.muted),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final textInk = isDark ? AppPalette.dText : _ink;
    final textMuted = isDark ? AppPalette.dMuted : _muted;
    final cardBorder = isDark ? AppPalette.dBorder : AppPalette.border;
    final headerBg = isDark ? AppPalette.dBg : AppPalette.bg;

    final blockTimes = ["08:30 - 10:00", "10:00 - 11:30", "11:30 - 13:00", "13:00 - 14:30", "14:30 - 16:00", "16:00 - 17:30", "17:30 - 19:00", "19:00 - 20:30"];

    // Determine what columns to show dynamically based on selections
    int maxActiveBlock = 4; // default to show up to 16:00
    for (final event in customEvents) {
      final blocks = _getEventBlockIndices(event);
      for (final b in blocks) {
        if (b > maxActiveBlock && b < blockTimes.length) {
          maxActiveBlock = b;
        }
      }
    }

    final columnsToShow = List.generate(maxActiveBlock + 1, (i) => i);
    final daysToShow = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    final hasSunday = customEvents.any((e) => e.day.toLowerCase() == 'sunday');
    if (hasSunday) {
      daysToShow.add('Sunday');
    }

    if (customEvents.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 60),
          child: Column(
            children: [
              Icon(Icons.event_busy, size: 48, color: textMuted.withValues(alpha: 0.5)),
              const SizedBox(height: 12),
              Text(
                'No classes in your week yet',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: textMuted),
              ),
              const SizedBox(height: 4),
              Text('Add classes from the Customise courses tab.', style: TextStyle(color: textMuted, fontSize: 13)),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Weekly schedule grid',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textInk),
                  ),
                  Text('Scroll horizontally to browse periods. Tap any class to view details.', style: TextStyle(fontSize: 11, color: textMuted)),
                ],
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? AppPalette.dSurface : AppPalette.accentSoft,
                foregroundColor: _accent,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onPressed: onExportGridToGallery,
              icon: const Icon(Icons.download_rounded, size: 16),
              label: const Text('Save to Gallery', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: RepaintBoundary(
              key: gridBoundaryKey,
              child: Container(
                color: isDark ? AppPalette.dSurface : Colors.white,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'FLEX CONNECT',
                              style: TextStyle(color: textInk, fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: 0),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Weekly timetable',
                              style: TextStyle(color: _accent, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0),
                            ),
                          ],
                        ),
                        const SizedBox(width: 48),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'SECTION: ${selectedSection ?? "CUSTOM"}',
                              style: TextStyle(color: textInk, fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Campus: ${snapshot?.campus ?? "N/A"}',
                              style: TextStyle(color: textMuted, fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: cardBorder, width: 1.2),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Table(
                          columnWidths: const {0: FixedColumnWidth(95)},
                          defaultColumnWidth: const FixedColumnWidth(190),
                          border: TableBorder.all(color: cardBorder, width: 1.0),
                          children: [
                            // Header Row
                            TableRow(
                              decoration: BoxDecoration(color: headerBg),
                              children: [
                                TableCell(
                                  verticalAlignment: TableCellVerticalAlignment.middle,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                                    child: Center(
                                      child: Text(
                                        'Day',
                                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: textInk),
                                      ),
                                    ),
                                  ),
                                ),
                                ...columnsToShow.map((idx) {
                                  return TableCell(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                                      child: Center(
                                        child: Column(
                                          children: [
                                            Text(
                                              'Period ${idx + 1}',
                                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: textInk),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              blockTimes[idx],
                                              style: TextStyle(fontSize: 11, color: textMuted, fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                            // Day Rows
                            ...daysToShow.map((day) {
                              return TableRow(
                                children: [
                                  TableCell(
                                    verticalAlignment: TableCellVerticalAlignment.middle,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
                                      color: headerBg,
                                      child: Center(
                                        child: Text(
                                          day.substring(0, 3),
                                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: textInk),
                                        ),
                                      ),
                                    ),
                                  ),
                                  ...columnsToShow.map((blockIdx) {
                                    final cellEvents = customEvents.where((e) {
                                      final isMatchingDay = e.day.toLowerCase() == day.toLowerCase();
                                      if (!isMatchingDay) return false;
                                      final blocks = _getEventBlockIndices(e);
                                      return blocks.contains(blockIdx);
                                    }).toList();

                                    return TableCell(verticalAlignment: TableCellVerticalAlignment.middle, child: _buildGridCell(cellEvents, isDark));
                                  }),
                                ],
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
