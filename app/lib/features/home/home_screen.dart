import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/attendance_models.dart';
import '../../models/marks_models.dart';
import '../../models/transcript_models.dart';
import '../../models/marks_changelog.dart';
import '../../models/course_bunk_status.dart';
import '../../models/semester_info.dart';
import '../../services/attendance_storage.dart';
import '../../services/marks_storage.dart';
import '../../services/marks_changelog_storage.dart';
import '../../services/transcript_storage.dart';
import '../../widgets/semester_selection_sheet.dart';
import '../auth/university_login_webview.dart';
import 'widgets/marks_changelog_sheet.dart';
import 'widgets/course_wallet.dart';
import '../attendance/attendance_screen.dart';
import 'package:app/theme/app_palette.dart';
import '../../services/semester_selection.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _credentialsKey = 'uni_credentials';
  static const String _dashboardDataKey = 'flex_dashboard_data';

  static Color get _accent => AppPalette.accentNow; // Royal Blue
  Color get _ink => Theme.of(context).brightness == Brightness.dark ? AppPalette.dText : AppPalette.ink;
  Color get _muted => Theme.of(context).brightness == Brightness.dark ? AppPalette.dMuted : AppPalette.muted;
  Color get _containerBg => Theme.of(context).brightness == Brightness.dark ? AppPalette.dSurface : Colors.white;

  String? _studentName;
  String? _profilePhotoUrl;
  String? _profilePhotoBase64;
  bool _isLoading = true;
  bool _hideGpa = false;
  String? _selectedSemesterCode;

  // Background Sync state
  bool _isSyncing = false;
  bool _showCaptchaWebView = false;
  String _syncStatusMessage = 'Connecting to university portal...';
  Map<String, String>? _syncCredentials;

  // Cached computed values — refreshed only when data changes
  List<CourseBunkStatus> _cachedBunkStatuses = const [];
  List<SemesterInfo> _cachedSemesters = const [];

  AttendanceSnapshot? _attendanceSnapshot;
  MarksSnapshot? _marksSnapshot;
  TranscriptSnapshot? _transcriptSnapshot;
  List<MarksChangelogEntry> _recentMarksChanges = [];

  List<AttendanceCourse> get _attendanceCourses =>
      _attendanceSnapshot?.courses ?? const [];

  SemesterInfo get _activeSemesterInfo {
    if (_cachedSemesters.isEmpty) {
      return const SemesterInfo(
        code: '',
        name: 'Current Semester',
        isEnded: false,
        isCurrent: true,
      );
    }
    return _cachedSemesters.firstWhere(
      (s) => s.code == _selectedSemesterCode,
      orElse: () => _cachedSemesters.first,
    );
  }

  // Safe helper: reading latest transcript CGPA/SGPA
  String? get _latestTranscriptCgpa {
    if (_transcriptSnapshot == null || _transcriptSnapshot!.semesters.isEmpty) {
      return null;
    }
    return _transcriptSnapshot!.semesters.last.cgpa;
  }

  /// SGPA of the semester picked on Home (falls back to the latest one).
  String? get _latestTranscriptSgpa {
    if (_transcriptSnapshot == null || _transcriptSnapshot!.semesters.isEmpty) {
      return null;
    }
    final sems = _transcriptSnapshot!.semesters;
    return sems
        .firstWhere((s) => SemesterInfo.codeFromName(s.name) == _selectedSemesterCode, orElse: () => sems.last)
        .sgpa;
  }

  // Safe helper: detecting whether marks/transcript/attendance data exists
  bool get _hasAttendanceData =>
      _attendanceSnapshot != null && _attendanceSnapshot!.courses.isNotEmpty;

  bool get _hasMarksData =>
      _marksSnapshot != null && _marksSnapshot!.courses.isNotEmpty;

  bool get _hasTranscriptData =>
      _transcriptSnapshot != null && _transcriptSnapshot!.semesters.isNotEmpty;

  bool get _hasAnyData =>
      _hasAttendanceData || _hasMarksData || _hasTranscriptData;

  DateTime? get _latestSyncTime {
    DateTime? latest;
    if (_attendanceSnapshot?.capturedAt != null) {
      latest = _attendanceSnapshot!.capturedAt;
    }
    if (_marksSnapshot?.capturedAt != null) {
      final t = _marksSnapshot!.capturedAt!;
      if (latest == null || t.isAfter(latest)) {
        latest = t;
      }
    }
    if (_transcriptSnapshot?.capturedAt != null) {
      final t = _transcriptSnapshot!.capturedAt!;
      if (latest == null || t.isAfter(latest)) {
        latest = t;
      }
    }
    return latest;
  }

  void _recomputeCachedValues() {
    // Bunk statuses
    final statuses =
        _attendanceCourses.map((c) => CourseBunkStatus.calculate(c)).toList();
    statuses.sort((a, b) {
      if (a.isBelow80 && !b.isBelow80) return -1;
      if (!a.isBelow80 && b.isBelow80) return 1;
      final aCanMiss0 = a.maxMissable == 0;
      final bCanMiss0 = b.maxMissable == 0;
      if (aCanMiss0 && !bCanMiss0) return -1;
      if (!aCanMiss0 && bCanMiss0) return 1;
      return a.maxMissable.compareTo(b.maxMissable);
    });
    _cachedBunkStatuses = statuses;

    final sems = SemesterInfo.fromSnapshots(
      transcript: _transcriptSnapshot,
      attendance: _attendanceSnapshot,
    );
    _cachedSemesters = sems;

    // Ensure selected semester code is valid and present in options
    if (sems.isNotEmpty) {
      final hasSelected = sems.any((opt) => opt.code == _selectedSemesterCode);
      if (!hasSelected) {
        _selectedSemesterCode = sems.first.code;
      }
    }
  }

  // Safe helper: parsing stored dashboard/profile data
  Map<String, String?> _parseDashboardData(String? storedDashboard) {
    String? studentName;
    String? profilePhotoUrl;
    String? profilePhotoBase64;
    String? attendanceLink;
    String? marksLink;
    String? transcriptLink;
    String? rollNumber;
    String? degree;
    String? campus;
    String? batch;
    String? status;

    if (storedDashboard != null && storedDashboard.isNotEmpty) {
      try {
        final decoded = jsonDecode(storedDashboard);
        if (decoded is Map<String, dynamic>) {
          final name = decoded['name'];
          final image = decoded['profileImageUrl'];
          final imageBase64 = decoded['profileImageBase64'];
          final links = decoded['links'];

          rollNumber = decoded['rollNumber'];
          degree = decoded['degree'];
          campus = decoded['campus'];
          batch = decoded['batch'];
          status = decoded['status'];

          if (name is String && name.isNotEmpty) {
            studentName = name;
          }
          if (image is String && image.isNotEmpty) {
            profilePhotoUrl = image;
          }
          if (imageBase64 is String && imageBase64.isNotEmpty) {
            profilePhotoBase64 = imageBase64;
          }

          if (links is Map<String, dynamic>) {
            final attendance = links['attendance'];
            final marks = links['marks'];
            final transcript = links['transcript'];

            if (attendance is String && attendance.isNotEmpty) {
              attendanceLink = attendance;
            }
            if (marks is String && marks.isNotEmpty) {
              marksLink = marks;
            }
            if (transcript is String && transcript.isNotEmpty) {
              transcriptLink = transcript;
            }
          }
        }
      } catch (_) {}
    }

    return {
      'studentName': studentName,
      'profilePhotoUrl': profilePhotoUrl,
      'profilePhotoBase64': profilePhotoBase64,
      'attendanceLink': attendanceLink,
      'marksLink': marksLink,
      'transcriptLink': transcriptLink,
      'rollNumber': rollNumber,
      'degree': degree,
      'campus': campus,
      'batch': batch,
      'status': status,
    };
  }



  String? _getDefaultSemesterCode(String? rollNumber) {
    if (_transcriptSnapshot != null && _transcriptSnapshot!.semesters.isNotEmpty) {
      return SemesterInfo.codeFromName(_transcriptSnapshot!.semesters.last.name);
    }
    return null;
  }

  void _openSemesterSelectionSheet() {
    SemesterSelectionSheet.show(
      context,
      currentSelectedCode: _selectedSemesterCode,
      transcriptSnapshot: _transcriptSnapshot,
      attendanceSnapshot: _attendanceSnapshot,
      onSemesterSelected: _updateSelectedSemester,
    );
  }

  Future<void> _toggleHideGpa() async {
    setState(() => _hideGpa = !_hideGpa);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('home_hide_gpa', _hideGpa);
  }

  Future<void> _updateSelectedSemester(String val) async {
    await SemesterSelection.select(val);
    final attendanceSnapshot = await AttendanceStorage.load(val);
    final marksSnapshot = await MarksStorage.load(val);
    if (!mounted) return;
    setState(() {
      _selectedSemesterCode = val;
      _attendanceSnapshot = attendanceSnapshot;
      _marksSnapshot = marksSnapshot;
      _recomputeCachedValues();
    });
  }

  @override
  void initState() {
    super.initState();
    _loadHomeData();
    SemesterSelection.code.addListener(_onSemesterChanged);
  }

  @override
  void dispose() {
    SemesterSelection.code.removeListener(_onSemesterChanged);
    super.dispose();
  }

  // Keeps Home in step if the semester changes anywhere else (for example after a sync).
  void _onSemesterChanged() {
    final code = SemesterSelection.code.value;
    if (code != null && code != _selectedSemesterCode) _updateSelectedSemester(code);
  }

  Future<void> _loadHomeData() async {
    final preferences = await SharedPreferences.getInstance();
    final storedCredentials = preferences.getString(_credentialsKey);
    final storedDashboard = preferences.getString(_dashboardDataKey);
    String? rollNumber;

    if (storedCredentials != null && storedCredentials.isNotEmpty) {
      try {
        final decoded = jsonDecode(storedCredentials);
        if (decoded is Map<String, dynamic>) {
          final value = decoded['roll_number'];
          if (value is String && value.isNotEmpty) {
            rollNumber = value;
          }
        }
      } catch (_) {
        rollNumber = null;
      }
    }

    final parsedDashboard = _parseDashboardData(storedDashboard);

    String? profilePhotoBase64 = parsedDashboard['profilePhotoBase64'];
    final storedProfileBase64 = preferences.getString(
      'student_profile_photo_base64',
    );
    if (storedProfileBase64 != null && storedProfileBase64.isNotEmpty) {
      profilePhotoBase64 = storedProfileBase64;
    }

    final savedRollNumber = preferences.getString('student_roll_number') ?? rollNumber ?? parsedDashboard['rollNumber'];

    final transcriptSnapshot = await TranscriptStorage.load();
    var savedSemCode = preferences.getString('flex_selected_sync_semester');
    if (savedSemCode == null && transcriptSnapshot != null && transcriptSnapshot.semesters.isNotEmpty) {
      savedSemCode = _getDefaultSemesterCode(savedRollNumber);
      if (savedSemCode != null) {
        await preferences.setString('flex_selected_sync_semester', savedSemCode);
      }
    }
    SemesterSelection.code.value = savedSemCode;

    final attendanceSnapshot = await AttendanceStorage.load(savedSemCode);
    final marksSnapshot = await MarksStorage.load(savedSemCode);
    final changelog = await MarksChangelogStorage.load();

    if (!mounted) {
      return;
    }

    setState(() {
      _studentName = parsedDashboard['studentName'];
      _profilePhotoUrl = parsedDashboard['profilePhotoUrl'];
      _profilePhotoBase64 = profilePhotoBase64;
      _attendanceSnapshot = attendanceSnapshot;
      _marksSnapshot = marksSnapshot;
      _transcriptSnapshot = transcriptSnapshot;
      _recentMarksChanges = changelog;
      _hideGpa = preferences.getBool('home_hide_gpa') ?? false;
      _selectedSemesterCode = savedSemCode;
      _isLoading = false;
      _recomputeCachedValues();
    });

    // Check if user has zero cached data (First-time user after entering credentials)
    final hasZeroData = !_hasAnyData;
    final isAutoSyncEnabled = preferences.getBool('auto_sync_on_launch') ?? false;

    if ((hasZeroData || isAutoSyncEnabled) && !_isSyncing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openUniversityLogin();
        }
      });
    }
  }

  Future<Map<String, String>?> _readStoredCredentials() async {
    final preferences = await SharedPreferences.getInstance();
    final storedCredentials = preferences.getString(_credentialsKey);

    if (storedCredentials == null || storedCredentials.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(storedCredentials);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      final rollNumber = decoded['roll_number'];
      final password = decoded['password'];

      if (rollNumber is! String || password is! String) {
        return null;
      }

      return {'rollNumber': rollNumber, 'password': password};
    } catch (_) {
      return null;
    }
  }

  Future<void> _openUniversityLogin() async {
    if (_isSyncing) return;

    final credentials = await _readStoredCredentials();

    if (!mounted) {
      return;
    }

    if (credentials == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No saved university credentials found.')),
      );
      return;
    }

    setState(() {
      _isSyncing = true;
      _showCaptchaWebView = false;
      _syncStatusMessage = 'Initializing sync...';
      _syncCredentials = credentials;
    });
  }

  void _onSyncComplete() {
    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _showCaptchaWebView = false;
      _syncCredentials = null;
    });
    _loadHomeData();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: AppPalette.onAccentNow, size: 20),
            SizedBox(width: 8),
            Text('Synced successfully!'),
          ],
        ),
        backgroundColor: AppPalette.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _onSyncProgress(String message) {
    if (!mounted) return;
    setState(() {
      _syncStatusMessage = message;
    });
  }

  void _onSyncError(String error) {
    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _showCaptchaWebView = false;
      _syncCredentials = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: AppPalette.onAccentNow, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text('Sync failed: $error')),
          ],
        ),
        backgroundColor: AppPalette.danger,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _onCancelSync() {
    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _showCaptchaWebView = false;
      _syncCredentials = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sync cancelled.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildCaptchaOverlay() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final credentials = _syncCredentials;
    if (credentials == null) return const SizedBox.shrink();

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: _onCancelSync,
            child: Container(
              color: Colors.black.withValues(alpha: 0.4),
            ),
          ),
        ),
        Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 460),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.dSurface : Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                    color: isDark ? AppPalette.dBg : AppPalette.bg,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.shield_outlined, color: _accent, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Verification required',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: _muted),
                          onPressed: _onCancelSync,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? AppPalette.dBorder : AppPalette.border,
                  ),
                  SizedBox(
                    height: 520,
                    child: UniversityLoginWebViewScreen(
                      rollNumber: credentials['rollNumber']!,
                      password: credentials['password']!,
                      onCaptchaRequired: () {
                        if (mounted && !_showCaptchaWebView) {
                          setState(() {
                            _showCaptchaWebView = true;
                          });
                        }
                      },
                      onCaptchaSolved: () {
                        if (mounted && _showCaptchaWebView) {
                          setState(() {
                            _showCaptchaWebView = false;
                            _syncStatusMessage = 'Captcha solved. Submitting...';
                          });
                        }
                      },
                      onSyncComplete: _onSyncComplete,
                      onSyncProgress: _onSyncProgress,
                      onSyncError: _onSyncError,
                      onCancel: _onCancelSync,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    color: isDark ? AppPalette.dBg : AppPalette.bg,
                    width: double.infinity,
                    child: Text(
                      'Complete the verification challenge above to proceed with data synchronization.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: _muted,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBackgroundSyncingProgressHUD() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Positioned(
      bottom: 24,
      left: 20,
      right: 20,
      child: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? AppPalette.dSurface : Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(_accent),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Syncing portal in background',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _accent,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _syncStatusMessage,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(Icons.cancel_outlined, color: AppPalette.danger, size: 20),
                onPressed: _onCancelSync,
                tooltip: 'Cancel sync',
              ),
            ],
          ),
        ),
      ),
    );
  }




  ImageProvider<Object>? _profileImageProvider() {
    final base64Value = _profilePhotoBase64;
    if (base64Value != null && base64Value.startsWith('data:image')) {
      try {
        final encoded = base64Value.split(',').last;
        final bytes = base64Decode(encoded);
        if (bytes.isNotEmpty) {
          return MemoryImage(bytes);
        }
      } catch (_) {
        return null;
      }
    }

    final url = _profilePhotoUrl;
    if (url != null && url.isNotEmpty) {
      return NetworkImage(url);
    }

    return null;
  }

  Widget _buildHeader(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final imageProvider = _profileImageProvider();
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');

    return Row(
      children: [
        CircleAvatar(
          radius: 21,
          backgroundColor: isDark ? AppPalette.dAccentSoft : AppPalette.lAccentSoft,
          backgroundImage: imageProvider,
          onBackgroundImageError: imageProvider == null ? null : (_, _) {},
          child: imageProvider == null
              ? Icon(Icons.person_outline_rounded, size: 22, color: isDark ? AppPalette.dAccent : AppPalette.lAccent)
              : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: TextStyle(color: _muted, fontSize: 13)),
              Text(
                _studentName?.trim() ?? 'Student',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: isDark ? AppPalette.dRaised : AppPalette.lSurface,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: _openSemesterSelectionSheet,
            customBorder: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_activeSemesterInfo.name, style: TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 2),
                  Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: _muted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMarksAlertBanner() {
    final count = _recentMarksChanges.length;

    return Material(
      color: _containerBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          MarksChangelogSheet.show(
            context,
            entries: _recentMarksChanges,
            onDismissed: () async {
              await MarksChangelogStorage.clear();
              MarksStorage.highlightedCoursesNotifier.value = [];
              if (mounted) {
                setState(() {
                  _recentMarksChanges = [];
                });
              }
            },
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: _accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 1 ? '1 new mark' : '$count new marks',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Updated on your portal since you last checked',
                      style: TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
              Text('View', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _accent)),
              Icon(Icons.chevron_right_rounded, size: 18, color: _accent),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final cgpa = _hideGpa ? '••••' : (_latestTranscriptCgpa ?? '—');
    final sgpa = _hideGpa ? '••••' : (_latestTranscriptSgpa ?? '—');
    final attended = _attendanceCourses.fold<int>(0, (s, c) => s + c.attendedCount);
    final total = _attendanceCourses.fold<int>(0, (s, c) => s + c.totalLectures);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    cgpa,
                    style: TextStyle(color: _ink, fontSize: 52, fontWeight: FontWeight.w700, letterSpacing: -2.2, height: 1.1),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: _hideGpa ? 'Show GPA' : 'Hide GPA',
                    onPressed: _toggleHideGpa,
                    icon: Icon(_hideGpa ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: _muted),
                  ),
                ],
              ),
              Text('CGPA, SGPA $sgpa', style: TextStyle(color: _muted, fontSize: 13)),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              total > 0 ? '${(attended / total * 100).round()}%' : '—',
              style: TextStyle(color: _ink, fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -1),
            ),
            Text('Attendance', style: TextStyle(color: _muted, fontSize: 13)),
          ],
        ),
      ],
    );
  }

  MarksCourse? _marksFor(AttendanceCourse course) {
    if (_marksSnapshot == null) return null;
    final code = course.courseCode.trim().replaceAll(' ', '').toUpperCase();
    final paneId = course.paneId.trim().toUpperCase();
    for (final c in _marksSnapshot!.courses) {
      final cCode = c.courseCode.trim().replaceAll(' ', '').toUpperCase();
      if ((code.isNotEmpty && cCode == code) || c.paneId.trim().toUpperCase() == paneId) return c;
    }
    return null;
  }

  Widget _buildWallet() {
    if (_cachedBunkStatuses.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: _containerBg, borderRadius: BorderRadius.circular(26)),
        child: Column(
          children: [
            Icon(Icons.style_outlined, size: 32, color: _muted),
            const SizedBox(height: 10),
            Text('Your courses show up here', style: TextStyle(color: _ink, fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              'Sync with Flex to load attendance and marks for this semester.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 13, height: 1.45),
            ),
          ],
        ),
      );
    }
    return CourseWallet(
      statuses: _cachedBunkStatuses,
      marksFor: _marksFor,
      onOpen: (course) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CourseAttendanceScreen(course: course)),
      ),
    );
  }

  Widget _buildSyncLine() {
    final t = _latestSyncTime?.toLocal();
    String label = 'Not synced yet';
    if (t != null) {
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final now = DateTime.now();
      final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
      final time = '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
      final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
      label = sameDay ? 'Synced today at $time' : 'Synced ${t.day} ${months[t.month - 1]} at $time';
    }
    return Row(
      children: [
        Expanded(child: Text(label, style: TextStyle(color: _muted, fontSize: 13))),
        TextButton.icon(
          onPressed: _isLoading || _isSyncing ? null : _openUniversityLogin,
          icon: const Icon(Icons.sync_rounded, size: 18),
          label: const Text('Sync now'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadHomeData,
                    color: _accent,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeader(context),
                          const SizedBox(height: 24),
                          _buildSummary(context),
                          if (_recentMarksChanges.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildMarksAlertBanner(),
                          ],
                          const SizedBox(height: 22),
                          _buildWallet(),
                          const SizedBox(height: 14),
                          _buildSyncLine(),
                        ],
                      ),
                    ),
                  ),
          ),
          if (_isSyncing) ...[
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_showCaptchaWebView,
                child: AnimatedOpacity(
                  opacity: _showCaptchaWebView ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 250),
                  child: _buildCaptchaOverlay(),
                ),
              ),
            ),
            if (!_showCaptchaWebView)
              _buildBackgroundSyncingProgressHUD(),
          ],
        ],
      ),
    );
  }
}

