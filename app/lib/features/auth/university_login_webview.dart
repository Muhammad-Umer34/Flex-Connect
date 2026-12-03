import 'dart:async';
import 'package:app/services/flex_watch_service.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../models/semester_info.dart';
import '../../services/attendance_storage.dart';
import '../../services/marks_storage.dart';
import '../../services/telemetry_service.dart';

class UniversityLoginWebViewScreen extends StatefulWidget {
  const UniversityLoginWebViewScreen({
    super.key,
    required this.rollNumber,
    required this.password,
    this.onCaptchaRequired,
    this.onCaptchaSolved,
    this.onSyncComplete,
    this.onSyncProgress,
    this.onSyncError,
    this.onCancel,
  });

  final String rollNumber;
  final String password;
  final VoidCallback? onCaptchaRequired;
  final VoidCallback? onCaptchaSolved;
  final VoidCallback? onSyncComplete;
  final void Function(String message)? onSyncProgress;
  final void Function(String error)? onSyncError;
  final VoidCallback? onCancel;

  @override
  State<UniversityLoginWebViewScreen> createState() =>
      _UniversityLoginWebViewScreenState();
}

class _UniversityLoginWebViewScreenState
    extends State<UniversityLoginWebViewScreen> {
  static const String _dashboardDataKey = 'flex_dashboard_data';
  static const String _attendanceDataKey = 'flex_attendance_data';
  static const String _marksDataKey = 'flex_marks_data';
  static const String _transcriptDataKey = 'flex_transcript_data';
  late final WebViewController _controller;
  bool _isCaptchaReady = false;
  bool _hasInjectedCredentials = false;
  bool _hasAttachedAutoSubmit = false;
  bool _hasCompletedLogin = false;
  bool _dashboardCaptured = false;
  bool _hasNavigatedToAttendance = false;
  bool _attendanceCaptured = false;
  bool _hasNavigatedToMarks = false;
  bool _marksCaptured = false;
  bool _hasNavigatedToTranscript = false;
  bool _transcriptCaptured = false;
  String? _marksUrl;

  final List<String> _attendanceSemestersQueue = [];
  final List<String> _marksSemestersQueue = [];
  final Map<String, String> _semesterNames = {};
  String? _currentAttendanceSemId;
  String? _currentMarksSemId;
  String? _latestSemesterId;
  bool _isSyncingAttendance = false;
  bool _isSyncingMarks = false;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (!url.contains('/Login') && !_hasCompletedLogin) {
              widget.onCaptchaSolved?.call();
            }
          },
          onPageFinished: (url) async {
            if (!mounted) {
              return;
            }

            if (_isLoginPage(url)) {
              widget.onCaptchaRequired?.call();
              if (!_hasInjectedCredentials) {
                await _injectCredentials();
                await _attachAutoSubmitWhenCaptchaSolved();
              }

              await _waitForCaptchaAndIsolate();
              return;
            }

            if (_isTranscriptPage(url)) {
              if (!_transcriptCaptured) {
                final captured = await _waitForTranscriptAndCapture();
                if (captured) {
                  _transcriptCaptured = true;
                  await _startAttendanceSyncFlow();
                }
              }
              return;
            }

            if (_isAttendancePage(url)) {
              if (!_attendanceCaptured) {
                await _handleAttendancePageFinished();
              }
              return;
            }

            if (_isMarksPage(url)) {
              if (!_marksCaptured) {
                await _handleMarksPageFinished();
              }
              return;
            }

            if (_isPortalPage(url)) {
              if (_dashboardCaptured) {
                return;
              }

              widget.onSyncProgress?.call('Capturing student profile info...');
              String? attendanceUrl;
              for (var attempt = 0; attempt < 20; attempt++) {
                if (!mounted) {
                  return;
                }

                attendanceUrl = await _captureDashboardData();
                if (attendanceUrl != null) {
                  break;
                }

                await Future<void>.delayed(const Duration(milliseconds: 300));
              }

              if (attendanceUrl == null) {
                widget.onSyncError?.call('Failed to parse dashboard data.');
                return;
              }

              _dashboardCaptured = true;

              if (!_hasNavigatedToTranscript) {
                await _navigateToTranscriptPage();
              } else {
                await _closeWebView();
              }
            }
          },
        ),
      )
      ..loadRequest(Uri.parse('https://flexstudent.nu.edu.pk/Login'));
  }

  bool _isLoginPage(String url) => url.contains('/Login');

  bool _isPortalPage(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.host.contains('flexstudent.nu.edu.pk')) {
      return false;
    }

    final path = uri.path.toLowerCase();
    return !path.contains('/login') &&
        !path.contains('/student/studentattendance') &&
        !path.contains('/student/studentmarks') &&
        !path.contains('/student/transcript');
  }

  bool _isAttendancePage(String url) =>
      url.contains('/Student/StudentAttendance');

  bool _isMarksPage(String url) => url.contains('/Student/StudentMarks');

  bool _isTranscriptPage(String url) => url.contains('/Student/Transcript');

  Future<void> _startAttendanceSyncFlow() async {
    if (_hasNavigatedToAttendance) {
      return;
    }

    _hasNavigatedToAttendance = true;
    final prefs = await SharedPreferences.getInstance();
    final attendanceUrl = prefs.getString('student_link_attendance') ??
        'https://flexstudent.nu.edu.pk/Student/StudentAttendance';

    if (_attendanceSemestersQueue.isEmpty) {
      _attendanceCaptured = true;
      await _startMarksSyncFlow();
      return;
    }

    _currentAttendanceSemId = _attendanceSemestersQueue.removeAt(0);
    final targetUrl = (_currentAttendanceSemId != null && _currentAttendanceSemId!.isNotEmpty)
        ? _modifyUrlSemester(attendanceUrl, _currentAttendanceSemId!)
        : attendanceUrl;

    final semLabel = _semesterNames[_currentAttendanceSemId] ?? _currentAttendanceSemId ?? 'Attendance';
    widget.onSyncProgress?.call('Syncing attendance ($semLabel)...');
    await _controller.loadRequest(Uri.parse(targetUrl));
  }

  Future<void> _handleAttendancePageFinished() async {
    if (_isSyncingAttendance) return;
    _isSyncingAttendance = true;
    try {
      await _waitForAttendanceAndCapture(_currentAttendanceSemId);

      // Regardless of individual semester capture outcome, ALWAYS progress to the next semester in queue
      if (_attendanceSemestersQueue.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        final attendanceUrl = prefs.getString('student_link_attendance') ??
            'https://flexstudent.nu.edu.pk/Student/StudentAttendance';
        _currentAttendanceSemId = _attendanceSemestersQueue.removeAt(0);
        final targetUrl = _modifyUrlSemester(attendanceUrl, _currentAttendanceSemId!);
        final semLabel = _semesterNames[_currentAttendanceSemId] ?? _currentAttendanceSemId!;
        widget.onSyncProgress?.call('Syncing attendance ($semLabel)...');
        _isSyncingAttendance = false;
        await _controller.loadRequest(Uri.parse(targetUrl));
        return;
      } else {
        _attendanceCaptured = true;
        _isSyncingAttendance = false;
        await _startMarksSyncFlow();
        return;
      }
    } catch (_) {
      if (_attendanceSemestersQueue.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        final attendanceUrl = prefs.getString('student_link_attendance') ??
            'https://flexstudent.nu.edu.pk/Student/StudentAttendance';
        _currentAttendanceSemId = _attendanceSemestersQueue.removeAt(0);
        final targetUrl = _modifyUrlSemester(attendanceUrl, _currentAttendanceSemId!);
        _isSyncingAttendance = false;
        await _controller.loadRequest(Uri.parse(targetUrl));
      } else {
        _attendanceCaptured = true;
        _isSyncingAttendance = false;
        await _startMarksSyncFlow();
      }
    } finally {
      _isSyncingAttendance = false;
    }
  }

  Future<void> _startMarksSyncFlow() async {
    if (_hasNavigatedToMarks) {
      return;
    }

    _hasNavigatedToMarks = true;
    final marksUrl = _marksUrl ??
        await _readStoredMarksUrl() ??
        'https://flexstudent.nu.edu.pk/Student/StudentMarks';

    if (_marksSemestersQueue.isEmpty) {
      _marksCaptured = true;
      await _finishSync();
      return;
    }

    _currentMarksSemId = _marksSemestersQueue.removeAt(0);
    final targetUrl = (_currentMarksSemId != null && _currentMarksSemId!.isNotEmpty)
        ? _modifyUrlSemester(marksUrl, _currentMarksSemId!)
        : marksUrl;

    final semLabel = _semesterNames[_currentMarksSemId] ?? _currentMarksSemId ?? 'Marks';
    widget.onSyncProgress?.call('Syncing course marks ($semLabel)...');
    await _controller.loadRequest(Uri.parse(targetUrl));
  }

  Future<void> _handleMarksPageFinished() async {
    if (_isSyncingMarks) return;
    _isSyncingMarks = true;
    try {
      await _waitForMarksAndCapture(_currentMarksSemId);

      // Regardless of individual semester capture outcome, ALWAYS progress to the next semester in queue
      if (_marksSemestersQueue.isNotEmpty) {
        final marksUrl = _marksUrl ??
            await _readStoredMarksUrl() ??
            'https://flexstudent.nu.edu.pk/Student/StudentMarks';
        _currentMarksSemId = _marksSemestersQueue.removeAt(0);
        final targetUrl = _modifyUrlSemester(marksUrl, _currentMarksSemId!);
        final semLabel = _semesterNames[_currentMarksSemId] ?? _currentMarksSemId!;
        widget.onSyncProgress?.call('Syncing course marks ($semLabel)...');
        _isSyncingMarks = false;
        await _controller.loadRequest(Uri.parse(targetUrl));
        return;
      } else {
        _marksCaptured = true;
        _isSyncingMarks = false;
        await _finishSync();
        return;
      }
    } catch (_) {
      if (_marksSemestersQueue.isNotEmpty) {
        final marksUrl = _marksUrl ??
            await _readStoredMarksUrl() ??
            'https://flexstudent.nu.edu.pk/Student/StudentMarks';
        _currentMarksSemId = _marksSemestersQueue.removeAt(0);
        final targetUrl = _modifyUrlSemester(marksUrl, _currentMarksSemId!);
        _isSyncingMarks = false;
        await _controller.loadRequest(Uri.parse(targetUrl));
      } else {
        _marksCaptured = true;
        _isSyncingMarks = false;
        await _finishSync();
      }
    } finally {
      _isSyncingMarks = false;
    }
  }

  Future<void> _finishSync() async {
    final prefs = await SharedPreferences.getInstance();
    final currentSelected = prefs.getString('flex_selected_sync_semester');
    if (currentSelected == null || currentSelected.isEmpty) {
      if (_latestSemesterId != null && _latestSemesterId!.isNotEmpty) {
        await prefs.setString('flex_selected_sync_semester', _latestSemesterId!);
      }
    }
    // Keep this sign-in's session for the scheduled background check.
    unawaited(FlexWatch.rememberSession());
    await _closeWebView();
  }

  String _modifyUrlSemester(String url, String semId) {
    try {
      final uri = Uri.parse(url);
      final queryParams = <String, String>{};
      uri.queryParameters.forEach((key, value) {
        if (key.toLowerCase() != 'semid') {
          queryParams[key] = value;
        }
      });
      queryParams['SemId'] = semId;
      return uri.replace(queryParameters: queryParams).toString();
    } catch (_) {
      return url;
    }
  }

  Future<String?> _readStoredMarksUrl() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString('student_link_marks');
  }

  Future<void> _navigateToTranscriptPage() async {
    if (_hasNavigatedToTranscript) {
      await _closeWebView();
      return;
    }

    _hasNavigatedToTranscript = true;
    final preferences = await SharedPreferences.getInstance();
    final transcriptUrl =
        preferences.getString('student_link_transcript') ??
        'https://flexstudent.nu.edu.pk/Student/Transcript';

    widget.onSyncProgress?.call('Loading transcript page...');
    await _controller.loadRequest(Uri.parse(transcriptUrl));
  }

  Future<void> _closeWebView() async {
    if (_hasCompletedLogin || !mounted) {
      return;
    }

    _hasCompletedLogin = true;
    await Future<void>.delayed(const Duration(milliseconds: 150));

    if (!mounted) {
      return;
    }

    if (widget.onSyncComplete != null) {
      widget.onSyncComplete!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<String?> _captureDashboardData() async {
    try {
      final result = await _controller.runJavaScriptReturningResult('''
        (function() {
          const toText = (value) => (value || '').replace(/\\s+/g, ' ').trim();
          const toAbsolute = (value) => {
            if (!value) {
              return null;
            }
            try {
              return new URL(value, window.location.origin).toString();
            } catch (_) {
              return value;
            }
          };

          const findSpanValue = (label) => {
            const paragraphs = Array.from(document.querySelectorAll('p'));
            for (const p of paragraphs) {
              const boldSpan = p.querySelector('span.m--font-boldest, span.m-portlet__head-text, span');
              if (boldSpan && toText(boldSpan.textContent).toLowerCase().includes(label.toLowerCase())) {
                const spans = Array.from(p.querySelectorAll('span'));
                if (spans.length >= 2) {
                  return toText(spans[1].textContent);
                }
              }
            }
            const boldSpans = Array.from(document.querySelectorAll('span'));
            for (let i = 0; i < boldSpans.length; i++) {
              if (toText(boldSpans[i].textContent).toLowerCase().includes(label.toLowerCase())) {
                if (i + 1 < boldSpans.length) {
                  return toText(boldSpans[i + 1].textContent);
                }
              }
            }
            return null;
          };

          const nameCandidates = [
            document.querySelector('#m_header_topbar .m-topbar__username .m-link'),
            document.querySelector('#m_header_topbar .m-topbar__username'),
            document.querySelector('.m-topbar__username .m-link'),
            document.querySelector('.m-topbar_username .m-link'),
            document.querySelector('.m-topbar_username'),
            document.querySelector('li.m-topbar__user-profile .m-link'),
            document.querySelector('li.m-topbar_user-profile .m-link'),
            document.querySelector('#m_header_nav .m-topbar__username'),
          ];
          const nameNode = nameCandidates.find((node) => toText(node && node.textContent));

          const imageCandidates = [
            document.querySelector('#m_header_topbar img.m-topbar__pic'),
            document.querySelector('#m_header_topbar .m-topbar__userpic img[src]'),
            document.querySelector('.m-topbar__userpic img[src]'),
            document.querySelector('li.m-topbar__user-profile img[src]'),
            document.querySelector('li.m-topbar_user-profile img[src]'),
            document.querySelector('.m-topbar_userpic img[src]'),
            document.querySelector('img[src*="GetImage"]'),
            document.querySelector('img[src*="StudentImage"]'),
            document.querySelector('img[src*="ProfileImage"]'),
          ];
          const imageNode = imageCandidates.find((node) => node && node.getAttribute('src'));

          const rollNumber = findSpanValue('Roll No');
          const degree = findSpanValue('Degree');
          const campus = findSpanValue('Campus');
          const batch = findSpanValue('Batch');
          const status = findSpanValue('Status');

          const links = {
            attendance: null,
            marks: null,
            transcript: null,
          };

          document.querySelectorAll('#m_header_menu a[href], .m-menu__link, a.m-menu__link, a[href]').forEach((anchor) => {
            const labelNode = anchor.querySelector('.m-menu__link-text, .m-menu_link-text');
            const label = toText(labelNode ? labelNode.textContent : anchor.textContent).toLowerCase();
            const href = toAbsolute(anchor.getAttribute('href'));

            if (!href) {
              return;
            }

            if (!links.attendance && (label.includes('attendance') || href.toLowerCase().includes('studentattendance'))) {
              links.attendance = href;
            }

            if (!links.marks && (label.includes('marks') || href.toLowerCase().includes('studentmarks'))) {
              links.marks = href;
            }

            if (!links.transcript && (label.includes('transcript') || href.toLowerCase().includes('transcript'))) {
              links.transcript = href;
            }
          });

          if (!links.attendance) {
            links.attendance = toAbsolute('/Student/StudentAttendance');
          }

          if (!links.marks) {
            links.marks = toAbsolute('/Student/StudentMarks');
          }

          const hasMeaningfulData = !!toText(nameNode ? nameNode.textContent : '') ||
            !!links.attendance || !!links.marks || !!links.transcript;

          return JSON.stringify({
            sourceUrl: window.location.href,
            capturedAt: new Date().toISOString(),
            name: toText(nameNode ? nameNode.textContent : ''),
            profileImageUrl: toAbsolute(imageNode ? imageNode.getAttribute('src') : null),
            rollNumber: rollNumber || null,
            degree: degree || null,
            campus: campus || null,
            batch: batch || null,
            status: status || null,
            links,
            hasMeaningfulData,
          });
        })();
      ''');

      final payload = _normalizeJavaScriptResult(result);
      if (payload.isEmpty) {
        return null;
      }

      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      final hasMeaningfulData =
          decoded['hasMeaningfulData'] == true ||
          ((decoded['name'] as String?)?.isNotEmpty ?? false) ||
          (decoded['links'] is Map<String, dynamic> &&
              ((decoded['links'] as Map<String, dynamic>)['attendance']
                          as String?)
                       ?.isNotEmpty ==
                  true);

      if (!hasMeaningfulData) {
        return null;
      }

      final image = decoded['profileImageUrl'];
      if (image is String && image.isNotEmpty) {
        final base64Image = await _fetchProfileImageBase64(image);
        if (base64Image != null && base64Image.isNotEmpty) {
          decoded['profileImageBase64'] = base64Image;
        }
      }

      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_dashboardDataKey, jsonEncode(decoded));

      final name = decoded['name'];
      final base64Image = decoded['profileImageBase64'];
      final links = decoded['links'];
      if (name is String && name.isNotEmpty) {
        await preferences.setString('student_name', name);
      }
      if (image is String && image.isNotEmpty) {
        await preferences.setString('student_profile_photo', image);
      }
      if (base64Image is String && base64Image.isNotEmpty) {
        await preferences.setString(
          'student_profile_photo_base64',
          base64Image,
        );
      }

      final extractedRoll = decoded['rollNumber'];
      final degree = decoded['degree'];
      final campus = decoded['campus'];
      final batch = decoded['batch'];
      final status = decoded['status'];

      if (extractedRoll is String && extractedRoll.isNotEmpty) {
        await preferences.setString('student_roll_number', extractedRoll);
        TelemetryService.recordLaunch();
      }
      if (degree is String && degree.isNotEmpty) {
        await preferences.setString('student_degree', degree);
      }
      if (campus is String && campus.isNotEmpty) {
        await preferences.setString('student_campus', campus);
      }
      if (batch is String && batch.isNotEmpty) {
        await preferences.setString('student_batch', batch);
      }
      if (status is String && status.isNotEmpty) {
        await preferences.setString('student_status', status);
      }

      if (links is Map<String, dynamic>) {
        final attendance = links['attendance'];
        final marks = links['marks'];
        final transcript = links['transcript'];
        if (attendance is String && attendance.isNotEmpty) {
          await preferences.setString('student_link_attendance', attendance);
        }
        if (marks is String && marks.isNotEmpty) {
          await preferences.setString('student_link_marks', marks);
        }
        if (transcript is String && transcript.isNotEmpty) {
          await preferences.setString('student_link_transcript', transcript);
        }
      }

      if (links is Map<String, dynamic>) {
        final marks = links['marks'];
        if (marks is String && marks.isNotEmpty) {
          _marksUrl = marks;
        }
      }

      if (_marksUrl == null || _marksUrl!.isEmpty) {
        _marksUrl = 'https://flexstudent.nu.edu.pk/Student/StudentMarks';
      }

      final attendanceUrl = links is Map<String, dynamic>
          ? links['attendance'] as String?
          : null;
      if (attendanceUrl != null && attendanceUrl.isNotEmpty) {
        return attendanceUrl;
      }

      return 'https://flexstudent.nu.edu.pk/Student/StudentAttendance';
    } catch (_) {
      // Intentionally ignored: parsing can fail while the page is still loading.
      return null;
    }
  }

  Future<String?> _fetchProfileImageBase64(String imageUrl) async {
    await _controller.runJavaScript('''
      window.flexProfileImageResult = null;
      (async function() {
        try {
          const response = await fetch(${_jsString(imageUrl)}, { credentials: 'include' });
          if (!response.ok) {
            window.flexProfileImageResult = '';
            return;
          }
          const blob = await response.blob();
          const reader = new FileReader();
          reader.onloadend = function() {
            window.flexProfileImageResult = reader.result || '';
          };
          reader.readAsDataURL(blob);
        } catch (_) {
          window.flexProfileImageResult = '';
        }
      })();
    ''');

    for (var attempt = 0; attempt < 20; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));

      final result = await _controller.runJavaScriptReturningResult(
        'window.flexProfileImageResult',
      );
      final normalized = _normalizeJavaScriptResult(result);
      if (normalized.isEmpty || normalized == 'null') {
        continue;
      }

      if (normalized.startsWith('data:image')) {
        return normalized;
      }
    }

    return null;
  }

  Future<void> _activateAllAttendanceTabs() async {
    final countResult = await _controller.runJavaScriptReturningResult('''
      (function() {
        return document.querySelectorAll(
          'a.m-tabs_link[href^="#"], .nav-tabs a[href^="#"], a[data-toggle="tab"][href^="#"]'
        ).length;
      })();
    ''');

    final tabCount = int.tryParse(_normalizeJavaScriptResult(countResult)) ?? 0;
    for (var index = 0; index < tabCount; index++) {
      await _controller.runJavaScript('''
        (function() {
          const tabs = document.querySelectorAll(
            'a.m-tabs_link[href^="#"], .nav-tabs a[href^="#"], a[data-toggle="tab"][href^="#"]'
          );
          if (tabs[$index]) {
            tabs[$index].click();
          }
        })();
      ''');
      await Future<void>.delayed(const Duration(milliseconds: 450));
    }
  }

  Future<bool> _attendanceHasCourseData() async {
    final result = await _controller.runJavaScriptReturningResult('''
      (function() {
        const panes = document.querySelectorAll('.tab-content .tab-pane[id], .tab-pane[role="tabpanel"]');
        if (panes.length === 0) {
          return false;
        }

        for (const pane of panes) {
          if (pane.querySelectorAll('table tbody tr').length > 0) {
            return true;
          }
        }

        return panes.length > 0;
      })();
    ''');

    return result == true;
  }

  Future<bool> _waitForAttendanceAndCapture([String? targetSemId]) async {
    final semLabel = _semesterNames[targetSemId] ?? (targetSemId != null && targetSemId.isNotEmpty ? targetSemId : 'records');
    widget.onSyncProgress?.call('Scraping attendance ($semLabel)...');
    for (var attempt = 0; attempt < 12; attempt++) {
      if (!mounted) {
        return false;
      }

      await _activateAllAttendanceTabs();
      final captured = await _captureAttendanceData(targetSemId);

      if (captured || await _attendanceHasCourseData()) {
        return true;
      }

      await Future<void>.delayed(const Duration(milliseconds: 350));
    }

    await _activateAllAttendanceTabs();
    final result = await _captureAttendanceData(targetSemId);
    if (!result && targetSemId != null && targetSemId.isNotEmpty) {
      // Mark as processed with empty snapshot so it won't repeatedly fail or block future syncs
      final preferences = await SharedPreferences.getInstance();
      final isCurrent = targetSemId == _latestSemesterId || targetSemId == preferences.getString('flex_selected_sync_semester');
      await AttendanceStorage.save({'courses': [], 'noRecordFound': true}, targetSemId, isCurrent);
    }
    return true;
  }

  Future<bool> _captureAttendanceData([String? targetSemId]) async {
    try {
      final result = await _controller.runJavaScriptReturningResult('''
        (function() {
          const toText = (value) => (value || '').replace(/\\s+/g, ' ').trim();

          const toAbsolute = (value) => {
            if (!value) {
              return null;
            }
            try {
              return new URL(value, window.location.origin).toString();
            } catch (_) {
              return value;
            }
          };

          const semesterSelect = document.querySelector('#SemId');
          const semesters = [];
          let selectedSemester = null;

          if (semesterSelect) {
            semesterSelect.querySelectorAll('option').forEach((option) => {
              const entry = {
                id: toText(option.value),
                name: toText(option.textContent),
                selected: !!option.selected,
              };
              semesters.push(entry);
              if (entry.selected) {
                selectedSemester = entry;
              }
            });
          }

          const tabsByPane = {};
          document.querySelectorAll(
            'a.m-tabs_link[href^="#"], .nav-tabs a[href^="#"], a[data-toggle="tab"][href^="#"]'
          ).forEach((tab) => {
            const href = tab.getAttribute('href') || '';
            const paneId = href.startsWith('#') ? href.substring(1) : href;
            if (!paneId) {
              return;
            }
            tabsByPane[paneId] = {
              code: toText(tab.textContent),
              title: toText(tab.getAttribute('title') || tab.getAttribute('data-original-title') || ''),
            };
          });

          const courses = [];
          document.querySelectorAll(
            '.tab-content .tab-pane[id], .tab-pane[role="tabpanel"][id]'
          ).forEach((pane) => {
            const paneId = pane.getAttribute('id') || '';
            const tabMeta = tabsByPane[paneId] || {};
            const headingNode = pane.querySelector('h5, h4, .m-portlet__head-text');
            const heading = toText(headingNode ? headingNode.textContent : '');

            const rows = [];
            pane.querySelectorAll('table tbody tr').forEach((tr) => {
              const cells = Array.from(tr.querySelectorAll('td')).map((cell) => toText(cell.textContent));
              if (cells.length < 4) {
                return;
              }
              rows.push({
                lectureNo: cells[0],
                date: cells[1],
                durationHours: cells[2],
                presence: cells[3],
              });
            });

            if (!paneId && rows.length === 0) {
              return;
            }

            courses.push({
              paneId,
              courseCode: tabMeta.code || '',
              courseTitle: tabMeta.title || '',
              heading,
              attendanceRows: rows,
            });
          });

          const alertElement = document.querySelector('.m-alert__text, .alert-danger, .alert');
          const noRecordFound = alertElement && alertElement.textContent.includes('No Record Found');

          return JSON.stringify({
            sourceUrl: window.location.href,
            capturedAt: new Date().toISOString(),
            selectedSemester,
            semesters,
            courses,
            noRecordFound: !!noRecordFound,
            dashboardLinks: {
              attendance: toAbsolute('/Student/StudentAttendance'),
              marks: toAbsolute('/Student/StudentMarks'),
              transcript: toAbsolute('/Student/Transcript'),
            }
          });
        })();
      ''');

      final payload = _normalizeJavaScriptResult(result);
      if (payload.isEmpty) {
        return false;
      }

      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }

      // Record any semester names from select options
      final selectSemesters = decoded['semesters'];
      if (selectSemesters is List) {
        for (final sem in selectSemesters) {
          if (sem is Map<String, dynamic>) {
            final id = sem['id'] as String?;
            final name = sem['name'] as String?;
            if (id != null && id.isNotEmpty && name != null && name.isNotEmpty) {
              _semesterNames[id] = name;
            }
          }
        }
      }

      final courses = decoded['courses'];
      final noRecordFound = decoded['noRecordFound'] == true;
      final hasData = (courses is List && courses.isNotEmpty) || noRecordFound;

      String? activeSemId = targetSemId;
      final selectedSem = decoded['selectedSemester'];
      if ((activeSemId == null || activeSemId.isEmpty) && selectedSem is Map<String, dynamic>) {
        final id = selectedSem['id'] as String?;
        if (id != null && id.trim().isNotEmpty) {
          activeSemId = id.trim();
        }
      }

      final preferences = await SharedPreferences.getInstance();
      final currentSelected = preferences.getString('flex_selected_sync_semester');
      final isCurrent = (activeSemId != null && activeSemId == _latestSemesterId) ||
                        (activeSemId != null && activeSemId == currentSelected) ||
                        (_latestSemesterId == null);

      await AttendanceStorage.save(decoded, activeSemId, isCurrent);

      if (activeSemId != null && activeSemId.isNotEmpty) {
        final existingSem = preferences.getString('flex_selected_sync_semester');
        if (existingSem == null || existingSem.isEmpty) {
          await preferences.setString('flex_selected_sync_semester', activeSemId);
        }
      }

      return hasData;
    } catch (_) {
      return false;
    }
  }

  Future<void> _activateAllMarksTabs() async {
    final countResult = await _controller.runJavaScriptReturningResult('''
      (function() {
        return document.querySelectorAll(
          'a.m-tabs_link[href^="#"], .nav-tabs a[href^="#"], a[data-toggle="tab"][href^="#"]'
        ).length;
      })();
    ''');

    final tabCount = int.tryParse(_normalizeJavaScriptResult(countResult)) ?? 0;
    for (var index = 0; index < tabCount; index++) {
      await _controller.runJavaScript('''
        (function() {
          const tabs = document.querySelectorAll(
            'a.m-tabs_link[href^="#"], .nav-tabs a[href^="#"], a[data-toggle="tab"][href^="#"]'
          );
          if (tabs[$index]) {
            tabs[$index].click();
          }
        })();
      ''');
      await Future<void>.delayed(const Duration(milliseconds: 450));
    }
  }

  Future<void> _expandAllMarksSections() async {
    await _controller.runJavaScript('''
      (function() {
        document.querySelectorAll(
          '.card-header button[data-toggle="collapse"], .card-header .btn-link'
        ).forEach((button) => {
          if (button.classList.contains('collapsed')) {
            button.click();
          }
        });
      })();
    ''');
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  Future<bool> _waitForTranscriptAndCapture() async {
    widget.onSyncProgress?.call('Scraping academic transcript...');
    for (var attempt = 0; attempt < 30; attempt++) {
      if (!mounted) {
        return false;
      }

      await _captureTranscriptData();

      if (await _transcriptHasCourseData()) {
        return true;
      }

      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    await _captureTranscriptData();
    return true;
  }

  Future<bool> _transcriptHasCourseData() async {
    final result = await _controller.runJavaScriptReturningResult('''
      (function() {
        const blocks = document.querySelectorAll('.col-md-6');
        for (const block of blocks) {
          if (block.querySelector('h5') && block.querySelectorAll('table tbody tr').length > 0) {
            return true;
          }
        }
        // For freshers with zero completed course rows on their transcript, check if page layout has loaded
        const isPageLoaded = document.querySelector('.m-portlet') !== null ||
                             document.querySelector('.m-content') !== null ||
                             document.querySelector('#m_header_topbar') !== null ||
                             document.querySelector('.m-page-head') !== null;
        return isPageLoaded;
      })();
    ''');

    return result == true;
  }

  Future<void> _captureTranscriptData() async {
    try {
      final result = await _controller.runJavaScriptReturningResult('''
        (function() {
          const toText = (value) => (value || '').replace(/\\s+/g, ' ').trim();

          const parseStat = (label) => {
            const node = Array.from(document.querySelectorAll('.pull-right span')).find(
              (span) => toText(span.textContent).toLowerCase().startsWith(label.toLowerCase())
            );
            if (!node) {
              return '';
            }
            const text = toText(node.textContent);
            const parts = text.split(':');
            return parts.length > 1 ? toText(parts.slice(1).join(':')) : text;
          };

          const semesters = [];
          document.querySelectorAll('.col-md-6').forEach((block) => {
            const semesterNameNode = block.querySelector('h5');
            const table = block.querySelector('table');
            if (!semesterNameNode || !table) {
              return;
            }

            const semesterName = toText(semesterNameNode.textContent);
            const statsContainer = block.querySelector('.pull-right');
            const stats = statsContainer
                ? Array.from(statsContainer.querySelectorAll('span')).map((span) => ({
                    label: toText(span.textContent).split(':')[0] || '',
                    value: toText(span.textContent).split(':').slice(1).join(':').trim(),
                  }))
                : [];

            const courses = [];
            table.querySelectorAll('tbody tr').forEach((tr) => {
              const cells = Array.from(tr.querySelectorAll('td')).map((cell) => toText(cell.textContent));
              if (cells.length < 8) {
                return;
              }

              courses.push({
                code: cells[0],
                courseName: cells[1],
                section: cells[2],
                creditHours: cells[3],
                grade: cells[4],
                points: cells[5],
                type: cells[6],
                remarks: cells[7],
              });
            });

            semesters.push({
              name: semesterName,
              stats: stats.length > 0
                  ? stats
                  : [
                      { label: 'Cr. Att', value: parseStat('Cr. Att') },
                      { label: 'Cr. Ernd', value: parseStat('Cr. Ernd') },
                      { label: 'CGPA', value: parseStat('CGPA') },
                      { label: 'SGPA', value: parseStat('SGPA') },
                    ],
              courses: courses,
            });
          });

          return JSON.stringify({
            sourceUrl: window.location.href,
            capturedAt: new Date().toISOString(),
            semesters: semesters,
          });
        })();
      ''');

      final payload = _normalizeJavaScriptResult(result);
      if (payload.isEmpty) {
        return;
      }

      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) {
        return;
      }

      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_transcriptDataKey, jsonEncode(decoded));

      final sems = decoded['semesters'];
      final allSemCodes = <String>[];
      if (sems is List && sems.isNotEmpty) {
        for (final sem in sems) {
          if (sem is Map<String, dynamic>) {
            final name = (sem['name'] as String? ?? '').trim();
            final code = SemesterInfo.codeFromName(name);
            if (code.isNotEmpty) {
              allSemCodes.add(code);
              _semesterNames[code] = name;
            }
          }
        }
        if (allSemCodes.isNotEmpty) {
          _latestSemesterId = allSemCodes.last;
        }
      }

      var activeUserSem = preferences.getString('flex_selected_sync_semester');
      if (activeUserSem == null || activeUserSem.isEmpty) {
        if (_latestSemesterId != null) {
          activeUserSem = _latestSemesterId;
          await preferences.setString('flex_selected_sync_semester', _latestSemesterId!);
        }
      }

      // Check which semesters are missing in local storage
      final missingAttendance = <String>[];
      final missingMarks = <String>[];

      for (final code in allSemCodes) {
        final hasAttendance = preferences.containsKey('${_attendanceDataKey}_$code');
        final hasMarks = preferences.containsKey('${_marksDataKey}_$code');
        if (!hasAttendance) {
          missingAttendance.add(code);
        }
        if (!hasMarks) {
          missingMarks.add(code);
        }
      }

      _attendanceSemestersQueue.clear();
      final primarySem = (activeUserSem != null && activeUserSem.isNotEmpty)
          ? activeUserSem
          : _latestSemesterId;

      if (primarySem != null && primarySem.isNotEmpty) {
        _attendanceSemestersQueue.add(primarySem);
      }

      if (missingAttendance.isNotEmpty) {
        for (final code in missingAttendance) {
          if (!_attendanceSemestersQueue.contains(code)) {
            _attendanceSemestersQueue.add(code);
          }
        }
      }

      _marksSemestersQueue.clear();
      if (primarySem != null && primarySem.isNotEmpty) {
        _marksSemestersQueue.add(primarySem);
      }

      if (missingMarks.isNotEmpty) {
        for (final code in missingMarks) {
          if (!_marksSemestersQueue.contains(code)) {
            _marksSemestersQueue.add(code);
          }
        }
      }
    } catch (_) {
      // Transcript content can render after the page finishes loading.
    }
  }

  Future<bool> _waitForMarksAndCapture([String? targetSemId]) async {
    final semLabel = _semesterNames[targetSemId] ?? (targetSemId != null && targetSemId.isNotEmpty ? targetSemId : 'evaluations');
    widget.onSyncProgress?.call('Scraping marks ($semLabel)...');
    for (var attempt = 0; attempt < 14; attempt++) {
      if (!mounted) {
        return false;
      }

      await _activateAllMarksTabs();
      await _expandAllMarksSections();
      final captured = await _captureMarksData(targetSemId);

      if (captured) {
        return true;
      }

      await Future<void>.delayed(const Duration(milliseconds: 350));
    }

    await _activateAllMarksTabs();
    await _expandAllMarksSections();
    final result = await _captureMarksData(targetSemId);
    if (!result && targetSemId != null && targetSemId.isNotEmpty) {
      // Mark as processed with empty snapshot so it won't repeatedly block future syncs
      final preferences = await SharedPreferences.getInstance();
      final isCurrent = targetSemId == _latestSemesterId || targetSemId == preferences.getString('flex_selected_sync_semester');
      await MarksStorage.save({'courses': [], 'noRecordFound': true}, targetSemId, isCurrent);
    }
    return true;
  }

  Future<bool> _captureMarksData([String? targetSemId]) async {
    try {
      final result = await _controller.runJavaScriptReturningResult('''
        (function() {
          const toText = (value) => (value || '').replace(/\\s+/g, ' ').trim();

          const cellText = (row, selector, fallbackIndex) => {
            const cell = row.querySelector(selector);
            if (cell) {
              return toText(cell.textContent);
            }
            const cells = row.querySelectorAll('td');
            if (fallbackIndex >= 0 && cells[fallbackIndex]) {
              return toText(cells[fallbackIndex].textContent);
            }
            return '';
          };

          const semesterSelect = document.querySelector('#SemId');
          let selectedSemester = null;

          if (semesterSelect) {
            semesterSelect.querySelectorAll('option').forEach((option) => {
              const entry = {
                id: toText(option.value),
                name: toText(option.textContent),
                selected: !!option.selected,
              };
              if (entry.selected) {
                selectedSemester = entry;
              }
            });
          }

          const alertElement = document.querySelector('.m-alert__text, .alert-danger, .alert');
          const noRecordFound = alertElement && alertElement.textContent.includes('No Record Found');

          const tabsByPane = {};
          document.querySelectorAll(
            'a.m-tabs_link[href^="#"], .nav-tabs a[href^="#"], a[data-toggle="tab"][href^="#"]'
          ).forEach((tab) => {
            const href = tab.getAttribute('href') || '';
            const paneId = href.startsWith('#') ? href.substring(1) : href;
            if (!paneId) {
              return;
            }
            tabsByPane[paneId] = toText(tab.textContent);
          });

          const courses = [];
          document.querySelectorAll(
            '.tab-content .tab-pane[id], .tab-pane[role="tabpanel"][id]'
          ).forEach((pane) => {
            const paneId = pane.getAttribute('id') || '';
            const headingNode = pane.querySelector('h5, h4, .m-portlet__head-text, .card-header h5, .card-header h4');
            const heading = toText(headingNode ? headingNode.textContent : '');

            let courseCode = tabsByPane[paneId] || paneId;
            let courseTitle = '';
            const headingMatch = heading.match(/^([A-Za-z]{2}\\d{4})\\s*[-–]\\s*(.+)\$/);
            if (headingMatch) {
              courseCode = headingMatch[1].toUpperCase();
              courseTitle = toText(headingMatch[2]);
            } else if (heading) {
              courseTitle = heading;
            }

            const sections = [];
            pane.querySelectorAll('.card').forEach((card) => {
              const headerNode = card.querySelector(
                '.card-header button, .card-header .btn-link, .card-header h5, .card-header h4, .card-header a, .card-header'
              );
              const table = card.querySelector('table.sum_table, table');
              if (!table) {
                return;
              }

              const sectionName = toText(headerNode ? headerNode.textContent : '') ||
                toText((table.querySelector('thead th') || {}).textContent || '') ||
                'Section';

              const itemLabel = toText(
                (table.querySelector('thead th') || {}).textContent || 'Item'
              );

              const rows = [];
              table.querySelectorAll('tbody tr.calculationrow, tbody tr, tr.GrandtotalColumn').forEach((tr) => {
                const isGrandTotal = tr.classList.contains('GrandtotalColumn') || tr.closest('tfoot') !== null;
                
                let itemNo, weightage, obtained, total, average, stdDev, minimum, maximum;
                
                if (isGrandTotal) {
                  itemNo = '';
                  weightage = '';
                  obtained = cellText(tr, 'td.GrandtotalObtMarks', 1);
                  total = cellText(tr, 'td.GrandtotalColMarks', 0);
                  average = cellText(tr, 'td.GrandtotalClassAvg', 2);
                  minimum = cellText(tr, 'td.GrandtotalClassMin', 3);
                  maximum = cellText(tr, 'td.GrandtotalClassMax', 4);
                  stdDev = cellText(tr, 'td.GrandtotalClassStdDev', 5);
                } else {
                  itemNo = cellText(tr, 'td:first-child', 0);
                  weightage = cellText(tr, 'td.weightage', 1);
                  obtained = cellText(tr, 'td.ObtMarks', 2);
                  total = cellText(tr, 'td.GrandTotal', 3);
                  average = cellText(tr, 'td.AverageMarks', 4);
                  stdDev = cellText(tr, 'td.StdDev', 5);
                  minimum = cellText(tr, 'td.MinMarks', 6);
                  maximum = cellText(tr, 'td.MaxMarks', 7);
                }

                if (!itemNo && !obtained && !total) {
                  return;
                }

                rows.push({
                  itemNo,
                  weightage,
                  obtained,
                  total,
                  average,
                  stdDev,
                  minimum,
                  maximum,
                });
              });

              sections.push({
                sectionName,
                itemLabel,
                rows,
              });
            });

            if (!paneId && !heading && sections.length === 0) {
              return;
            }

            courses.push({
              paneId,
              courseCode,
              courseTitle,
              heading,
              sections,
            });
          });

          return JSON.stringify({
            sourceUrl: window.location.href,
            capturedAt: new Date().toISOString(),
            selectedSemester,
            courses,
            noRecordFound: !!noRecordFound,
          });
        })();
      ''');

      final payload = _normalizeJavaScriptResult(result);
      if (payload.isEmpty) {
        return false;
      }

      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }

      final courses = decoded['courses'];
      final noRecordFound = decoded['noRecordFound'] == true;
      final hasCapturedMarks = (courses is List &&
          courses.any((course) {
            if (course is! Map) {
              return false;
            }

            final sections = course['sections'];
            if (sections is! List) {
              return false;
            }

            return sections.any((section) {
              if (section is! Map) {
                return false;
              }

              final rows = section['rows'];
              return rows is List && rows.isNotEmpty;
            });
          })) || noRecordFound;

      if (!hasCapturedMarks) {
        return false;
      }

      final preferences = await SharedPreferences.getInstance();
      String? activeSemId = targetSemId;
      final selectedSem = decoded['selectedSemester'];
      if ((activeSemId == null || activeSemId.isEmpty) && selectedSem is Map<String, dynamic>) {
        final id = selectedSem['id'] as String?;
        if (id != null && id.trim().isNotEmpty) {
          activeSemId = id.trim();
        }
      }

      final currentSelected = preferences.getString('flex_selected_sync_semester');
      final isCurrent = (activeSemId != null && activeSemId == _latestSemesterId) ||
                        (activeSemId != null && activeSemId == currentSelected) ||
                        (_latestSemesterId == null);

      final oldJsonString = activeSemId != null && activeSemId.isNotEmpty
          ? (preferences.getString('${_marksDataKey}_$activeSemId') ?? preferences.getString(_marksDataKey))
          : preferences.getString(_marksDataKey);

      if (isCurrent) {
        await MarksStorage.compareAndHighlightNewMarks(decoded, oldJsonString);
      }
      await MarksStorage.save(decoded, activeSemId, isCurrent);
      return true;
    } catch (_) {
      return false;
    }
  }

  String _normalizeJavaScriptResult(Object? result) {
    if (result == null) {
      return '';
    }

    if (result is String) {
      final raw = result.trim();
      if (raw.isEmpty) {
        return '';
      }

      if (raw.startsWith('"') && raw.endsWith('"')) {
        try {
          final unwrapped = jsonDecode(raw);
          if (unwrapped is String) {
            return unwrapped;
          }
        } catch (_) {
          return raw;
        }
      }

      return raw;
    }

    return result.toString();
  }

  Future<void> _injectCredentials() async {
    _hasInjectedCredentials = true;

    await _controller.runJavaScript('''
      (function() {
        const usernameField = document.querySelector('input[name="username"]');
        const passwordField = document.querySelector('input#pass[name="password"]');

        if (usernameField) {
          usernameField.value = ${_jsString(widget.rollNumber)};
          usernameField.dispatchEvent(new Event('input', { bubbles: true }));
          usernameField.dispatchEvent(new Event('change', { bubbles: true }));
        }

        if (passwordField) {
          passwordField.value = ${_jsString(widget.password)};
          passwordField.dispatchEvent(new Event('input', { bubbles: true }));
          passwordField.dispatchEvent(new Event('change', { bubbles: true }));
        }
      })();
    ''');
  }

  Future<void> _waitForCaptchaAndIsolate() async {
    for (var attempt = 0; attempt < 30; attempt++) {
      if (!mounted) {
        return;
      }

      final ready = await _isolateCaptchaOnly();
      if (ready == true) {
        if (mounted) {
          setState(() {
            _isCaptchaReady = true;
          });
        }
        return;
      }

      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  Future<bool?> _isolateCaptchaOnly() async {
    return _controller
        .runJavaScriptReturningResult('''
      (function() {
        const captcha = document.querySelector('.cf-turnstile') ||
                        document.querySelector('.g-recaptcha') ||
                        document.querySelector('[data-sitekey]') ||
                        document.querySelector('iframe[src*="cloudflare"]') ||
                        document.querySelector('iframe[src*="turnstile"]') ||
                        document.querySelector('iframe[src*="recaptcha"]');
        if (!captcha) {
          return false;
        }

        if (document.getElementById('flex-captcha-only-style')) {
          return true;
        }

        const style = document.createElement('style');
        style.id = 'flex-captcha-only-style';
        const isCaptchaElement = (element) => {
          if (!element || element === document.body || element === document.documentElement) {
            return true;
          }

          if (element === captcha || captcha.contains(element) || element.contains(captcha)) {
            return true;
          }

          if (element.tagName === 'SCRIPT' || element.tagName === 'STYLE' || element.tagName === 'LINK') {
            return true;
          }

          if (element.tagName === 'INPUT') {
            const name = (element.getAttribute('name') || '').toLowerCase();
            const id = (element.getAttribute('id') || '').toLowerCase();
            if (name.includes('turnstile') || name.includes('recaptcha') || id.includes('turnstile') || id.includes('recaptcha') || id.includes('cf-chl')) {
              return true;
            }
          }

          if (element.tagName === 'IFRAME') {
            const src = (element.getAttribute('src') || '').toLowerCase();
            const title = (element.getAttribute('title') || '').toLowerCase();
            if (src.includes('recaptcha') || title.includes('recaptcha') || src.includes('cloudflare') || src.includes('turnstile') || title.includes('cloudflare') || title.includes('turnstile') || title.includes('challenge')) {
              return true;
            }
          }

          if (element.tagName === 'DIV' || element.tagName === 'SPAN' || element.tagName === 'FORM') {
            if (element.classList && (element.classList.contains('cf-turnstile') || element.classList.contains('g-recaptcha'))) {
              return true;
            }
            if (element.hasAttribute && element.hasAttribute('data-sitekey')) {
              return true;
            }
            const iframe = element.querySelector('iframe[src*="recaptcha"], iframe[title*="recaptcha"], iframe[src*="cloudflare"], iframe[src*="turnstile"], iframe[title*="cloudflare"], iframe[title*="turnstile"], iframe[title*="challenge"]');
            if (iframe) {
              return true;
            }
          }

          return false;
        };

        const revealCaptchaElements = () => {
          // Hide all elements that are not part of the captcha system
          document.querySelectorAll('body *').forEach((element) => {
            if (isCaptchaElement(element)) {
              return;
            }

            element.style.setProperty('display', 'none', 'important');
          });

          // Style and show the captcha elements and their ancestors
          document.querySelectorAll('.cf-turnstile, .g-recaptcha, [data-sitekey], iframe[src*="recaptcha"], iframe[title*="recaptcha"], iframe[src*="cloudflare"], iframe[src*="turnstile"], iframe[title*="cloudflare"], iframe[title*="turnstile"], iframe[title*="challenge"]').forEach((element) => {
            let node = element;
            while (node) {
              if (node !== document.body && node !== document.documentElement) {
                // Check if this node is the wrapper parent of a challenge iframe
                const challengeIframe = document.querySelector('iframe[src*="bframe"], iframe[title*="challenge"], iframe[src*="challenges.cloudflare.com"]');
                const isChallengeWrapper = challengeIframe && (node === challengeIframe.parentElement || node === challengeIframe);

                if (isChallengeWrapper) {
                  node.style.setProperty('display', 'block', 'important');
                  node.style.setProperty('visibility', 'visible', 'important');
                  node.style.setProperty('overflow', 'visible', 'important');
                  node.style.setProperty('position', 'fixed', 'important');
                  node.style.setProperty('top', '50%', 'important');
                  node.style.setProperty('left', '50%', 'important');
                  node.style.setProperty('z-index', '2000000000', 'important');
                  node.style.setProperty('background-color', '#ffffff', 'important');
                  node.style.setProperty('border', '1px solid #d3d3d3', 'important');
                  node.style.setProperty('border-radius', '8px', 'important');
                  node.style.setProperty('box-shadow', '0 4px 15px rgba(0,0,0,0.15)', 'important');
                  node.style.setProperty('padding', '0', 'important');
                  node.style.setProperty('margin', '0', 'important');

                  // Scale the challenge window if it exceeds the viewport size
                  const screenWidth = window.innerWidth;
                  const screenHeight = window.innerHeight;
                  const wrapperWidth = node.offsetWidth || 400;
                  const wrapperHeight = node.offsetHeight || 580;
                  let scaleX = 1;
                  let scaleY = 1;
                  if (screenWidth < wrapperWidth + 20) {
                    scaleX = (screenWidth - 20) / wrapperWidth;
                  }
                  if (screenHeight < wrapperHeight + 20) {
                    scaleY = (screenHeight - 20) / wrapperHeight;
                  }
                  const scale = Math.min(scaleX, scaleY);
                  node.style.setProperty('transform', `translate(-50%, -50%) scale(\${scale})`, 'important');
                  node.style.setProperty('transform-origin', 'center center', 'important');
                } else {
                  // Regular ancestor element
                  node.style.setProperty('display', 'block', 'important');
                  node.style.setProperty('visibility', 'visible', 'important');
                  node.style.setProperty('overflow', 'visible', 'important');
                  node.style.setProperty('background', 'transparent', 'important');
                  node.style.setProperty('border', 'none', 'important');
                  node.style.setProperty('padding', '0', 'important');
                  node.style.setProperty('margin', '0', 'important');
                }
              } else {
                // Ensure body/html are visible
                node.style.setProperty('visibility', 'visible', 'important');
                node.style.setProperty('overflow', 'visible', 'important');
              }
              node = node.parentElement;
            }
          });
        };

        style.textContent = `
          html, body {
            margin: 0 !important;
            padding: 0 !important;
            background: #ffffff !important;
            overflow: visible !important;
            height: 100% !important;
          }

          #g-recaptcha-response, input[name="g-recaptcha-response"], input[name="cf-turnstile-response"] {
            display: none !important;
          }
        `;
        document.head.appendChild(style);

        revealCaptchaElements();

        captcha.style.cssText = [
          'display:block',
          'visibility:visible',
          'position:relative',
          'margin:0 auto',
          'z-index:1',
          'min-height:65px'
        ].join(' !important;') + ' !important;';

        document.body.style.setProperty('background', '#ffffff', 'important');
        document.body.style.setProperty('display', 'flex', 'important');
        document.body.style.setProperty('flex-direction', 'column', 'important');
        document.body.style.setProperty('align-items', 'center', 'important');
        document.body.style.setProperty('justify-content', 'center', 'important');
        document.body.style.setProperty('height', '100vh', 'important');
        document.body.style.setProperty('min-height', '100vh', 'important');
        document.body.style.setProperty('margin', '0', 'important');
        document.documentElement.style.setProperty('background', '#ffffff', 'important');

        if (!window.flexCaptchaObserver) {
          window.flexCaptchaObserver = new MutationObserver(revealCaptchaElements);
          window.flexCaptchaObserver.observe(document.body, {
            childList: true,
            subtree: true
          });
        }

        return true;
      })();
    ''')
        .then((result) => result == true);
  }

  Future<void> _attachAutoSubmitWhenCaptchaSolved() async {
    if (_hasAttachedAutoSubmit) {
      return;
    }

    _hasAttachedAutoSubmit = true;

    await _controller.runJavaScript('''
      (function() {
        const form = document.getElementById('frmlogin') || document.querySelector('form');
        const submitButton = document.getElementById('m_login_signin_submit') || (form ? form.querySelector('button[type="submit"]') : null);

        if (!form || !submitButton) {
          return;
        }

        const getCaptchaToken = () => {
          // 1. Check Cloudflare Turnstile response input
          const cfInput = document.querySelector('input[name="cf-turnstile-response"]');
          if (cfInput && cfInput.value && cfInput.value.trim().length > 0) {
            return cfInput.value.trim();
          }

          // 2. Check Google reCAPTCHA response input
          const recaptchaInput = document.querySelector('#g-recaptcha-response, input[name="g-recaptcha-response"]');
          if (recaptchaInput && recaptchaInput.value && recaptchaInput.value.trim().length > 0) {
            return recaptchaInput.value.trim();
          }

          // 3. Check Turnstile JS API
          try {
            if (window.turnstile && typeof window.turnstile.getResponse === 'function') {
              const resp = window.turnstile.getResponse();
              if (resp && resp.trim().length > 0) return resp.trim();
            }
          } catch (e) {}

          // 4. Check reCAPTCHA JS API
          try {
            if (window.grecaptcha && typeof window.grecaptcha.getResponse === 'function') {
              const resp = window.grecaptcha.getResponse();
              if (resp && resp.trim().length > 0) return resp.trim();
            }
          } catch (e) {}

          return '';
        };

        const submitWhenSolved = () => {
          const token = getCaptchaToken();
          if (token && !submitButton.dataset.flexAutoSubmitted) {
            submitButton.dataset.flexAutoSubmitted = 'true';
            submitButton.click();
          }
        };

        submitWhenSolved();

        const observer = new MutationObserver(submitWhenSolved);
        observer.observe(form, { childList: true, subtree: true, attributes: true, attributeFilter: ['value'] });

        const observeInputs = () => {
          document.querySelectorAll('input[name="cf-turnstile-response"], #g-recaptcha-response, input[name="g-recaptcha-response"]').forEach((inp) => {
            if (!inp.dataset.flexObserved) {
              inp.dataset.flexObserved = 'true';
              observer.observe(inp, { attributes: true, attributeFilter: ['value'] });
            }
          });
        };
        observeInputs();

        const timer = setInterval(() => {
          observeInputs();
          submitWhenSolved();
        }, 300);

        form.addEventListener('submit', () => {
          clearInterval(timer);
          observer.disconnect();
        });
      })();
    ''');
  }

  String _jsString(String value) {
    return jsonEncode(value);
  }

  double _sheetHeight(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    return (screenHeight * 0.78).clamp(560.0, screenHeight * 0.9);
  }

  @override
  Widget build(BuildContext context) {
    final sheetHeight = _sheetHeight(context);

    return Material(
      color: Colors.white,
      child: SizedBox(
        height: sheetHeight,
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: _isCaptchaReady ? 1 : 0,
                child: WebViewWidget(controller: _controller),
              ),
            ),
            if (!_isCaptchaReady)
              const Positioned.fill(
                child: ColoredBox(
                  color: Colors.white,
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
