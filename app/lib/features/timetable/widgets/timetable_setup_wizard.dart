import 'package:flutter/material.dart';
import '../utils/section_input_formatter.dart';
import 'package:app/theme/app_palette.dart';

class TimetableSetupWizard extends StatelessWidget {
  const TimetableSetupWizard({
    super.key,
    required this.sectionInputController,
    required this.onPickFile,
    required this.selectedBytes,
    required this.selectedFileName,
    required this.errorMessage,
    required this.onGenerateTimetable,
    this.isLahoreCampus = false,
    this.isAutoFetching = false,
    this.isAutoDownloaded = false,
    this.autoDownloadTitle,
    this.onRetryAutoDownload,
  });

  final TextEditingController sectionInputController;
  final VoidCallback onPickFile;
  final dynamic selectedBytes;
  final String? selectedFileName;
  final String? errorMessage;
  final VoidCallback? onGenerateTimetable;

  final bool isLahoreCampus;
  final bool isAutoFetching;
  final bool isAutoDownloaded;
  final String? autoDownloadTitle;
  final VoidCallback? onRetryAutoDownload;

  static Color get _accent => AppPalette.accentNow;
  static Color get _ink => AppPalette.isDarkNow ? AppPalette.dText : AppPalette.ink;
  static Color get _muted => AppPalette.isDarkNow ? AppPalette.dMuted : AppPalette.muted;
  static Color get _emerald => AppPalette.isDarkNow ? AppPalette.dSuccess : AppPalette.success;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final cardBg = isDark ? AppPalette.dSurface : AppPalette.surface;
    final fieldFill = isDark ? AppPalette.dBg : AppPalette.fill;
    final textInk = isDark ? AppPalette.dText : _ink;
    final textMuted = isDark ? AppPalette.dMuted : _muted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Input Card
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(22),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark ? AppPalette.dSurface : AppPalette.accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.group_outlined, color: _accent, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Your class section',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textInk),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Enter your section (e.g. bcs-6b)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: textMuted,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: sectionInputController,
                style: TextStyle(color: textInk, fontWeight: FontWeight.w500),
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  const SectionInputFormatter(),
                ],
                decoration: InputDecoration(
                  hintText: 'e.g. BCS-6B',
                  hintStyle: TextStyle(
                    color: isDark ? AppPalette.dFaint : _muted,
                    fontWeight: FontWeight.normal,
                  ),
                  prefixIcon: Icon(Icons.class_outlined, color: isDark ? AppPalette.dFaint : _muted),
                  fillColor: fieldFill,
                  filled: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: _accent),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Timetable Source Card Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isLahoreCampus ? 'Campus timetable' : 'Upload the Excel sheet',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textMuted,
                letterSpacing: 0,
              ),
            ),
            if (isLahoreCampus && isAutoDownloaded && !isAutoFetching)
              InkWell(
                onTap: onRetryAutoDownload,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded, size: 13, color: _accent),
                      const SizedBox(width: 4),
                      Text(
                        'Re-fetch from Portal',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),

        // If Lahore Campus: Show Auto-Downloaded state or Auto-fetching state
        if (isLahoreCampus) ...[
          if (isAutoFetching)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? AppPalette.dSurface : AppPalette.accentSoft,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: _accent,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Downloading Lahore Timetable...',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: textInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Fetching latest schedule directly from FSC portal\n(lhr.nu.edu.pk/fsc/studentForms/)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: textMuted,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            )
          else if (isAutoDownloaded && selectedBytes != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? AppPalette.dSuccessSoft.withValues(alpha: 0.25)
                    : AppPalette.successSoft,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppPalette.dSuccessSoft
                              : AppPalette.successSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.verified_rounded,
                          color: _emerald,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'FAST Lahore Portal',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                    color: isDark ? AppPalette.dText : AppPalette.successDeep,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AppPalette.dSuccessSoft
                                        : AppPalette.success.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Auto-Fetched',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppPalette.dSuccess : _emerald,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              autoDownloadTitle ?? selectedFileName ?? 'Official timetable',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isDark ? AppPalette.dMuted : AppPalette.success,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Divider(
                    height: 1,
                    color: isDark
                        ? AppPalette.dSuccessSoft.withValues(alpha: 0.5)
                        : AppPalette.successLine,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'No manual upload required!',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AppPalette.dSuccess : AppPalette.success,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      InkWell(
                        onTap: onPickFile,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text(
                            'Upload custom file',
                            style: TextStyle(
                              fontSize: 11,
                              color: textMuted,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else ...[
            // Lahore campus but download failed or not yet run
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? AppPalette.dDangerSoft.withValues(alpha: 0.2) : AppPalette.warningSoft,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: AppPalette.warning, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Could not auto-download Lahore timetable.',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: isDark ? AppPalette.dText : AppPalette.warningDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'You can retry auto-downloading from FSC portal or choose an Excel file manually.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppPalette.dText2 : AppPalette.warningDeep,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (onRetryAutoDownload != null)
                        ElevatedButton.icon(
                          onPressed: onRetryAutoDownload,
                          icon: const Icon(Icons.refresh_rounded, size: 14),
                          label: const Text('Retry download'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppPalette.accentNow,
                            foregroundColor: AppPalette.onAccentNow,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 12, fontWeight: FontWeight.w600),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: onPickFile,
                        icon: const Icon(Icons.upload_file_rounded, size: 14),
                        label: const Text('Pick Excel file'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 12, fontWeight: FontWeight.w600),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ] else ...[
          // Non-Lahore campuses (Manual upload box)
          InkWell(
            onTap: onPickFile,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              width: double.infinity,
              height: 180,
              decoration: BoxDecoration(
                color: selectedBytes != null
                    ? (isDark ? AppPalette.dAccentSoft.withValues(alpha: 0.25) : AppPalette.accentSoft)
                    : cardBg,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: selectedBytes != null
                          ? (isDark ? AppPalette.dAccentSoft.withValues(alpha: 0.4) : AppPalette.accentSoft)
                          : (isDark ? AppPalette.dBg : AppPalette.fill),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      selectedBytes != null
                          ? Icons.check_circle_rounded
                          : Icons.cloud_upload_outlined,
                      size: 32,
                      color: selectedBytes != null ? _accent : textMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    selectedBytes != null ? 'Excel selected' : 'Choose spreadsheet file',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: textInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    selectedFileName ?? 'Supported formats: .xlsx, .xls',
                    style: TextStyle(color: textMuted, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],

        if (errorMessage != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.dDangerSoft.withValues(alpha: 0.3) : AppPalette.dangerSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: AppPalette.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    errorMessage!,
                    style: TextStyle(
                      color: isDark ? AppPalette.dDanger : AppPalette.danger,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              backgroundColor: AppPalette.accentNow,
              foregroundColor: AppPalette.onAccentNow,
              elevation: 0,
              disabledBackgroundColor: isDark ? AppPalette.dSurface : AppPalette.border,
              disabledForegroundColor: isDark ? AppPalette.dFaint : AppPalette.faint,
            ),
            onPressed: (selectedBytes != null && !isAutoFetching) ? onGenerateTimetable : null,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  isAutoFetching ? 'Downloading timetable...' : 'Generate timetable',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
