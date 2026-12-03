import 'package:flutter/material.dart';
import '../../../../models/marks_changelog.dart';
import '../../../../services/marks_changelog_storage.dart';
import '../../../../services/marks_storage.dart';
import 'package:app/theme/app_palette.dart';

class MarksChangelogSheet extends StatefulWidget {
  final List<MarksChangelogEntry> entries;
  final VoidCallback onDismissed;

  const MarksChangelogSheet({
    super.key,
    required this.entries,
    required this.onDismissed,
  });

  static Future<void> show(
    BuildContext context, {
    required List<MarksChangelogEntry> entries,
    required VoidCallback onDismissed,
  }) {
    return showModalBottomSheet(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => MarksChangelogSheet(
        entries: entries,
        onDismissed: onDismissed,
      ),
    );
  }

  @override
  State<MarksChangelogSheet> createState() => _MarksChangelogSheetState();
}

class _MarksChangelogSheetState extends State<MarksChangelogSheet> {
  static Color get _accent => AppPalette.accentNow;
  static Color get _ink => AppPalette.isDarkNow ? AppPalette.dText : AppPalette.ink;
  static Color get _muted => AppPalette.isDarkNow ? AppPalette.dMuted : AppPalette.muted;

  Future<void> _clearChangelog() async {
    await MarksChangelogStorage.clear();
    MarksStorage.highlightedCoursesNotifier.value = [];
    if (mounted) {
      Navigator.pop(context);
      widget.onDismissed();
    }
  }

  String _formatTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppPalette.dSurface : Colors.white;
    final inkColor = isDark ? AppPalette.dText : _ink;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.dBg : AppPalette.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _muted.withOpacity(0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _accent.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.notifications_active_rounded, color: _accent, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recent marks updates',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: inkColor,
                          ),
                        ),
                        Text(
                          '${widget.entries.length} recent changes detected',
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                      ],
                    ),
                  ],
                ),
                TextButton(
                  onPressed: _clearChangelog,
                  child: Text(
                    'Clear all',
                    style: TextStyle(color: AppPalette.danger, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // List of changes
          Flexible(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: widget.entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final entry = widget.entries[index];
                final isUpdated = entry.changeType == 'updated';

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isUpdated
                              ? AppPalette.warning.withOpacity(0.12)
                              : AppPalette.success.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isUpdated ? Icons.edit_note_rounded : Icons.add_chart_rounded,
                          color: isUpdated ? AppPalette.warning : AppPalette.success,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.courseTitle,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                      color: inkColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  _formatTime(entry.timestamp),
                                  style: TextStyle(fontSize: 11, color: _muted),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              entry.itemNo,
                              style: TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isUpdated
                                        ? AppPalette.warning.withOpacity(0.1)
                                        : AppPalette.success.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    isUpdated
                                        ? '${entry.oldObtained ?? "?"} → ${entry.newObtained} / ${entry.total}'
                                        : '${entry.newObtained} / ${entry.total}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isUpdated ? AppPalette.warningDeep : AppPalette.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onDismissed();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: const Text('Acknowledge & Close', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
