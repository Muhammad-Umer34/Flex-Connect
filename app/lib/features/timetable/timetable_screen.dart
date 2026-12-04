import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:file_picker/file_picker.dart';
import 'package:gal/gal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/timetable_models.dart';
import '../../models/transcript_models.dart';
import '../../services/timetable_parser.dart';
import '../../services/timetable_storage.dart';
import '../../services/lahore_timetable_service.dart';
import '../../services/transcript_storage.dart';
import '../../services/home_widget_service.dart';
import '../../widgets/custom_toast.dart';
import 'utils/timetable_utils.dart';
import 'widgets/timetable_setup_wizard.dart';
import 'widgets/timetable_grid_view.dart';
import 'widgets/timetable_planner_view.dart';
import 'package:app/theme/app_palette.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  // Wizard steps: 1 = Config/Upload, 4 = Timetable View
  int _step = 1;
  bool _isLoading = false;
  String? _errorMessage;

  // Configuration State
  Uint8List? _selectedBytes;
  String? _selectedFileName;
  final TextEditingController _sectionInputController = TextEditingController();

  // Auto-download State for Lahore Campus
  bool _isLahoreCampus = false;
  bool _isAutoFetchingLahoreTimetable = false;
  bool _isAutoDownloadedLahore = false;
  String? _autoDownloadTitle;

  // Parsed Response State
  TimetableSnapshot? _snapshot;
  String? _selectedDept;
  String? _selectedSection;



  // Custom Timetable States
  List<TimetableDayEvent> _customEvents = [];
  int _activeTab = 0; // 0 = Grid, 1 = Planner
  final GlobalKey _gridBoundaryKey = GlobalKey();

  static Color get _accent => AppPalette.accentNow; // Royal Blue
  static Color get _ink => AppPalette.isDarkNow ? AppPalette.dText : AppPalette.ink; // Dark Slate

  static const Map<String, String> _deptMapping = {
    'BCS': 'CS',
    'BSE': 'SE',
    'BAI': 'AI',
    'BDS': 'DS',
    'BSD': 'DS',
    'BCY': 'CY',
    'BBA': 'BA',
    'BFT': 'FT',
    'BS': 'CS',
    'MCS': 'CS',
    'MS': 'MS',
    'MSP': 'MS',
    'MCY': 'CY',
    'MDS': 'DS',
    'PHD': 'PhD',
  };


  @override
  void initState() {
    super.initState();
    _loadStoredTimetable();
  }

  @override
  void dispose() {
    _sectionInputController.dispose();
    super.dispose();
  }






  Future<void> _loadStoredTimetable() async {
    setState(() => _isLoading = true);
    final snapshot = await TimetableStorage.load();
    final dept = await TimetableStorage.loadSelectedDept();
    final section = await TimetableStorage.loadSelectedSection();
    final customEvents = await TimetableStorage.loadCustomEvents();

    if (snapshot != null && dept != null && section != null) {
      setState(() {
        _snapshot = snapshot;
        _selectedDept = dept;
        _selectedSection = section;
        _customEvents = customEvents;
        _step = 4;
        _isLoading = false;
      });
      _sectionInputController.text = section;
    } else {
      setState(() {
        _isLoading = false;
      });
      _checkCampusAndAutoDownload();
    }
  }

  Map<String, dynamic>? _parseSectionInput(String input) {
    final cleanInput = input.trim().replaceAll(' ', '').toUpperCase();
    final regex = RegExp(r'^([A-Za-z]+)-?([0-9]+)([A-Za-z]*[0-9]*)$');
    final match = regex.firstMatch(cleanInput);
    if (match == null) return null;

    final rawDept = match.group(1)!;
    final semesterStr = match.group(2)!;
    final sectionLetter = match.group(3) ?? '';

    final mappedDept = _deptMapping[rawDept] ?? rawDept;
    final semester = int.tryParse(semesterStr) ?? 1;

    return {
      'dept': mappedDept,
      'semester': semester,
      'letter': sectionLetter,
      'canonicalSection': '$mappedDept-$semester$sectionLetter',
    };
  }

  bool _sectionMatches(String eventSection, String targetSection) {
    if (eventSection == targetSection) return true;
    if (eventSection.startsWith(targetSection)) {
      final suffix = eventSection.substring(targetSection.length);
      return RegExp(r'^[0-9]+$').hasMatch(suffix);
    }
    return false;
  }

  Future<void> _checkCampusAndAutoDownload() async {
    final preferences = await SharedPreferences.getInstance();
    final campus = preferences.getString('student_campus')?.trim() ?? '';
    final isLahore = campus.toLowerCase().contains('lahore');

    // Attempt to pre-fill section input from recent transcript if available and empty
    if (_sectionInputController.text.trim().isEmpty) {
      try {
        final transcript = await TranscriptStorage.load();
        if (transcript != null && transcript.semesters.isNotEmpty) {
          final latestSem = transcript.semesters.last;
          for (final c in latestSem.courses) {
            if (c.section.trim().isNotEmpty) {
              final parsed = _parseSectionInput(c.section);
              if (parsed != null) {
                _sectionInputController.text = c.section.trim().toUpperCase();
                break;
              }
            }
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _isLahoreCampus = isLahore;
    });

    if (isLahore && _selectedBytes == null && !_isAutoFetchingLahoreTimetable) {
      await _fetchLahoreTimetable();
    }
  }

  Future<void> _fetchLahoreTimetable() async {
    setState(() {
      _isAutoFetchingLahoreTimetable = true;
      _errorMessage = null;
    });

    try {
      final result = await LahoreTimetableService.downloadTimetable();
      if (!mounted) return;
      setState(() {
        _selectedBytes = result.bytes;
        _selectedFileName = result.fileName;
        _autoDownloadTitle = result.title;
        _isAutoDownloadedLahore = true;
        _isAutoFetchingLahoreTimetable = false;
        _errorMessage = null;
      });
      debugPrint('Lahore timetable downloaded: ${result.title} (${result.fileName}, ${result.bytes.length} bytes)');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAutoFetchingLahoreTimetable = false;
        _errorMessage = 'Failed to auto-download timetable from FSC portal: $e';
      });
      debugPrint('Failed to download Lahore timetable: $e');
    }
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
      );

      if (result != null) {
        Uint8List? fileBytes = result.files.single.bytes;
        
        // On mobile, bytes might be null. Try reading path if available
        if (fileBytes == null && result.files.single.path != null) {
          final file = File(result.files.single.path!);
          fileBytes = await file.readAsBytes();
        }

        if (fileBytes != null) {
          setState(() {
            _selectedBytes = fileBytes;
            _selectedFileName = result.files.single.name;
            _isAutoDownloadedLahore = false;
            _errorMessage = null;
          });
        } else {
          setState(() {
            _errorMessage = 'Could not read file contents. Please try again.';
          });
        }
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error picking file: $e';
      });
    }
  }

  Future<void> _generateTimetable() async {
    if (_selectedBytes == null || _selectedFileName == null) {
      setState(() {
        _errorMessage = 'Please select a timetable Excel file first.';
      });
      return;
    }

    final sectionText = _sectionInputController.text.trim();
    if (sectionText.isEmpty) {
      setState(() {
        _errorMessage = 'Please enter your section (e.g. BCS-6B).';
      });
      return;
    }

    final parsedSection = _parseSectionInput(sectionText);
    if (parsedSection == null) {
      setState(() {
        _errorMessage = 'Invalid section format. Please enter a format like "BCS-6B".';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      debugPrint('------------------- LOCAL TIMETABLE PARSE -------------------');
      debugPrint('File: $_selectedFileName');
      debugPrint('Section Text: $sectionText');

      // Load user campus and degree dynamically from SharedPreferences
      final preferences = await SharedPreferences.getInstance();
      final campus = preferences.getString('student_campus')?.trim() ?? 'Islamabad';
      final degreeText = (preferences.getString('student_degree') ?? '').toLowerCase();
      final degreeLevel = degreeText.contains('master') || degreeText.contains('ms') || degreeText.contains('phd')
          ? 'masters'
          : 'bachelors';

      debugPrint('Dynamic User Campus: $campus, Degree Level: $degreeLevel');

      final parsedSnapshot = await TimetableParser.parse(
        fileBytes: _selectedBytes!,
        campus: campus,
        degreeLevel: degreeLevel,
      );

      final finalSection = parsedSection['canonicalSection'];
      final dept = parsedSection['dept'];
      final semester = parsedSection['semester'];

      debugPrint('Parsed successfully.');
      debugPrint('Checking for section: $finalSection');

      // Check if section exists in schedule
      final sectionExists = parsedSnapshot.schedule.any((e) => _sectionMatches(e.section, finalSection));

      if (!sectionExists) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Section "$sectionText" (parsed as "$finalSection") was not found in the uploaded timetable. Please verify the section code.';
        });
        return;
      }

      final sectionEvents = parsedSnapshot.schedule.where((e) => _sectionMatches(e.section, finalSection)).toList();
      debugPrint('Section events for "$finalSection": ${sectionEvents.length}');
      final coreSectionEvents = sectionEvents.where((e) => _isCoreCourse(e.course, dept, semester, parsedSnapshot)).toList();
      debugPrint('Core section events: ${coreSectionEvents.length}');

      // Look up enrolled courses from student's transcript for this semester
      List<TimetableDayEvent> transcriptMatchedEvents = [];
      int transcriptMatchedCoursesCount = 0;

      try {
        final transcript = await TranscriptStorage.load();
        if (transcript != null && transcript.semesters.isNotEmpty) {
          TranscriptSemester? targetSemester;

          // Method A: Check by index (1-indexed: semester 7 is at index 6)
          if (semester >= 1 && semester <= transcript.semesters.length) {
            targetSemester = transcript.semesters[semester - 1];
          }

          // Method B: Search semester name (e.g. "Semester 7" or "7th Semester")
          if (targetSemester == null) {
            final semOrdinal = _getOrdinal(semester).toLowerCase();
            for (final s in transcript.semesters) {
              final nameLower = s.name.toLowerCase();
              if (nameLower.contains('semester $semester') ||
                  nameLower.contains('sem $semester') ||
                  nameLower.contains(semOrdinal)) {
                targetSemester = s;
                break;
              }
            }
          }

          if (targetSemester != null && targetSemester.courses.isNotEmpty) {
            final enrolledCourses = targetSemester.courses;
            final matchedList = <TimetableDayEvent>[];
            final seenKeys = <String>{};
            int courseCount = 0;

            for (final course in enrolledCourses) {
              final courseTargetSection = _resolveCourseSection(
                course.section,
                defaultDept: dept,
                defaultSemester: semester,
                defaultSection: finalSection,
              );

              final matchingEvents = parsedSnapshot.schedule.where((e) {
                final matchesSection = _sectionMatches(e.section, courseTargetSection);
                final matchesCourse = _doesCourseMatch(e.course, course.courseName, course.code);
                return matchesSection && matchesCourse;
              }).toList();

              if (matchingEvents.isNotEmpty) {
                courseCount++;
                for (final ev in matchingEvents) {
                  final key = '${ev.day}|${ev.time}|${ev.course}|${ev.section}';
                  if (!seenKeys.contains(key)) {
                    seenKeys.add(key);
                    matchedList.add(ev);
                  }
                }
              }
            }

            if (matchedList.isNotEmpty) {
              transcriptMatchedEvents = matchedList;
              transcriptMatchedCoursesCount = courseCount;
              debugPrint('Transcript matching: matched $courseCount enrolled courses (${matchedList.length} class slots)');
            }
          }
        }
      } catch (err) {
        debugPrint('Transcript matching error (falling back to core section events): $err');
      }
      
      final currentCustom = await TimetableStorage.loadCustomEvents();
      final oldSection = await TimetableStorage.loadSelectedSection();
      final hasSectionChanged = oldSection != finalSection;

      final finalEvents = (currentCustom.isNotEmpty && !hasSectionChanged)
          ? currentCustom
          : (transcriptMatchedEvents.isNotEmpty ? transcriptMatchedEvents : coreSectionEvents);
      debugPrint('Final events count: ${finalEvents.length} (hasSectionChanged=$hasSectionChanged, currentCustom=${currentCustom.length}, fromTranscript=${transcriptMatchedEvents.isNotEmpty})');

      setState(() {
        _snapshot = parsedSnapshot;
        _selectedDept = dept;
        _selectedSection = finalSection;
        _customEvents = finalEvents;
        _step = 4;
        _isLoading = false;
      });

      if (transcriptMatchedEvents.isNotEmpty && mounted) {
        CustomToast.showSuccess(
          context,
          'Matched $transcriptMatchedCoursesCount of your courses from semester $semester',
        );
      }

      await TimetableStorage.save(parsedSnapshot);
      await TimetableStorage.saveSelectedDept(dept);
      await TimetableStorage.saveSelectedSection(finalSection);
      await TimetableStorage.saveCustomEvents(finalEvents);
      
      // Update next class home screen widget
      await HomeWidgetService.updateNextClassWidget();

      debugPrint('Saved all data to local SharedPreferences successfully.');
      debugPrint('------------------------------------------------------------');
    } catch (e) {
      debugPrint('Parse error: $e');
      debugPrint('------------------------------------------------------------');
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error parsing Excel file: ${e.toString().replaceAll('Exception: ', '')}';
      });
    }
  }



  Future<void> _resetTimetable() async {
    await TimetableStorage.clear();
    _sectionInputController.clear();
    setState(() {
      _snapshot = null;
      _selectedDept = null;
      _selectedSection = null;
      _selectedBytes = null;
      _selectedFileName = null;
      _isAutoDownloadedLahore = false;
      _autoDownloadTitle = null;
      _step = 1;
      _errorMessage = null;
    });
    _checkCampusAndAutoDownload();
  }

  // PDF extract methods removed (moved to dedicated Rechecking Schedule feature)

  void _confirmReset(bool isDark) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace your timetable?'),
        content: const Text('You\'ll upload a new Excel file. Your current timetable and custom courses will be replaced.'),
        actions: [
          TextButton(child: const Text('Cancel'), onPressed: () => Navigator.pop(context)),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: isDark ? AppPalette.dDanger : AppPalette.danger),
            onPressed: () {
              Navigator.pop(context);
              _resetTimetable();
            },
            child: const Text('Replace'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? AppPalette.dText : AppPalette.ink;
    final muted = isDark ? AppPalette.dMuted : AppPalette.muted;

    final isPlanner = _step == 4;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text(isPlanner ? 'Your week' : 'Set up your timetable'),
        actions: [
          if (isPlanner && !_isLoading)
            IconButton(
              tooltip: 'Upload a new timetable',
              icon: const Icon(Icons.upload_file_rounded),
              onPressed: () => _confirmReset(isDark),
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: _accent),
                    const SizedBox(height: 16),
                    Text('Reading your spreadsheet…', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink)),
                    const SizedBox(height: 4),
                    Text('This can take a few seconds.', style: TextStyle(color: muted, fontSize: 13)),
                  ],
                ),
              )
            : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_step > 1 && _step < 4)
                      TextButton.icon(
                        onPressed: () => setState(() => _step--),
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                        label: const Text('Previous step'),
                        style: TextButton.styleFrom(foregroundColor: muted),
                      ),
                    Text(
                      isPlanner
                          ? 'Tap a class for details, or customise your courses'
                          : 'Load your campus timetable and pick your section',
                      style: TextStyle(color: muted, fontSize: 14, height: 1.5),
                    ),
                    const SizedBox(height: 20),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _buildStepContent(isDark),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSetupWizard() {
    return TimetableSetupWizard(
      sectionInputController: _sectionInputController,
      onPickFile: _pickFile,
      selectedBytes: _selectedBytes,
      selectedFileName: _selectedFileName,
      errorMessage: _errorMessage,
      onGenerateTimetable: _generateTimetable,
      isLahoreCampus: _isLahoreCampus,
      isAutoFetching: _isAutoFetchingLahoreTimetable,
      isAutoDownloaded: _isAutoDownloadedLahore,
      autoDownloadTitle: _autoDownloadTitle,
      onRetryAutoDownload: _fetchLahoreTimetable,
    );
  }

  Widget _buildStepContent(bool isDark) {
    if (_step != 4) return _buildSetupWizard();
    if (_snapshot == null || _selectedSection == null) return const SizedBox.shrink();

    final ink = isDark ? AppPalette.dText : AppPalette.ink;
    final muted = isDark ? AppPalette.dMuted : AppPalette.muted;
    final surface = isDark ? AppPalette.dSurface : AppPalette.surface;

    Widget segment(String label, int index) {
      final selected = _activeTab == index;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: InkWell(
            onTap: () => setState(() => _activeTab = index),
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: selected ? AppPalette.accent(isDark) : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: TextStyle(color: selected ? AppPalette.onAccent(isDark) : muted, fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      key: const ValueKey(4),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_selectedSection!, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ink)),
                    const SizedBox(height: 2),
                    Text(
                      [getDeptFullName(_selectedDept ?? ''), _snapshot!.campus].where((s) => s.trim().isNotEmpty).join(', '),
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.school_outlined, size: 20, color: muted),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: isDark ? AppPalette.dSurface : AppPalette.lSurface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              segment('Week grid', 0),
              segment('Customise courses', 1),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _activeTab == 0
            ? TimetableGridView(
                customEvents: _customEvents,
                gridBoundaryKey: _gridBoundaryKey,
                selectedSection: _selectedSection,
                snapshot: _snapshot,
                onExportGridToGallery: _exportGridToGallery,
                onEventPressed: (event) => _showEventDetailsBottomSheet(event, isDark),
              )
            : TimetablePlannerView(
                selectedDept: _selectedDept,
                snapshot: _snapshot,
                selectedSection: _selectedSection,
                customEvents: _customEvents,
                onAddCourse: _addCourse,
                onRemoveCourse: _removeCourse,
                onChangeCourseSection: _changeCourseSection,
                isCourseSelected: _isCourseSelected,
                getSelectedSectionForCourse: _getSelectedSectionForCourse,
                getAvailableSectionsForCourse: _getAvailableSectionsForCourse,
                doesSectionClashWithTimetable: _doesSectionClashWithTimetable,
                sectionMatches: _sectionMatches,
                formatCourseEventsSubtitle: _formatCourseEventsSubtitle,
              ),
      ],
    );
  }

  void _showEventDetailsBottomSheet(TimetableDayEvent event, bool isDark) {
    final deptColor = getDeptColor(event.section.split('-')[0]);

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppPalette.dSurface : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: deptColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        event.section,
                        style: TextStyle(fontFamily: 'Manrope', color: deptColor, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: isDark ? AppPalette.dFaint : AppPalette.muted),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  event.course,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppPalette.dText : _ink,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.access_time, color: isDark ? AppPalette.dFaint : AppPalette.faint, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '${event.day} • ${event.time}',
                      style: TextStyle(
                        fontSize: 15,
                        color: isDark ? AppPalette.dText2 : AppPalette.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.room, color: isDark ? AppPalette.dFaint : AppPalette.faint, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Room: ${event.room}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppPalette.dText2 : AppPalette.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.person, color: isDark ? AppPalette.dFaint : AppPalette.faint, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Teacher: ${event.teacher}',
                      style: TextStyle(
                        fontSize: 15,
                        color: isDark ? AppPalette.dText2 : AppPalette.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark ? AppPalette.dDangerSoft.withValues(alpha: 0.3) : AppPalette.dangerSoft,
                      foregroundColor: isDark ? AppPalette.dDanger : AppPalette.danger,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      Navigator.pop(context);
                      await _removeCourse(event.course);
                    },
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.delete_outline),
                        SizedBox(width: 8),
                        Text(
                          'Remove from Timetable',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Customize and Search classes


  List<int> _getEventBlockIndices(TimetableDayEvent event) {
    final blockTimes = [
      "08:30-10:00",
      "10:00-11:30",
      "11:30-13:00",
      "13:00-14:30",
      "14:30-16:00",
      "16:00-17:30",
      "17:30-19:00",
      "19:00-20:30"
    ];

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
        for (int i = startIndex; i < blockTimes.length; i++) {
          final bEnd = blockTimes[i].split('-')[1].trim();
          final diff = _diffInMinutes(end, bEnd);
          if (diff < minDiff) {
            minDiff = diff;
            endIndex = i;
          }
        }
      }

      if (startIndex > endIndex) {
        final temp = startIndex;
        startIndex = endIndex;
        endIndex = temp;
      }

      return List.generate(endIndex - startIndex + 1, (index) => startIndex + index);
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



  List<String> _getAvailableSectionsForCourse(String courseName) {
    if (_snapshot == null || _selectedDept == null) return [];
    final deptSections = _snapshot!.sections[_selectedDept!] ?? [];
    return _snapshot!.schedule
        .where((e) => e.course.toLowerCase().trim() == courseName.toLowerCase().trim() && deptSections.contains(e.section))
        .map((e) => e.section)
        .toSet()
        .toList()
      ..sort();
  }

  String? _getSelectedSectionForCourse(String courseName) {
    final events = _customEvents.where((e) => e.course.toLowerCase().trim() == courseName.toLowerCase().trim()).toList();
    if (events.isEmpty) return null;
    return events.first.section;
  }

  bool _isCourseSelected(String courseName) {
    return _customEvents.any((e) => e.course.toLowerCase().trim() == courseName.toLowerCase().trim());
  }

  Future<void> _addCourse(String courseName, String section) async {
    if (_snapshot == null) return;
    
    // 1. Remove old slots if they exist
    _customEvents.removeWhere((e) => e.course.toLowerCase().trim() == courseName.toLowerCase().trim());
    
    // 2. Add all matching slots for this course and section
    final newEvents = _snapshot!.schedule.where((e) =>
      e.course.toLowerCase().trim() == courseName.toLowerCase().trim() &&
      e.section == section
    ).toList();
    
    setState(() {
      _customEvents.addAll(newEvents);
    });
    
    await TimetableStorage.saveCustomEvents(_customEvents);
    await HomeWidgetService.updateNextClassWidget();
    if (!mounted) return;
    
    CustomToast.showSuccess(context, 'Added "$courseName" (Section $section) to final timetable.');
  }

  Future<void> _removeCourse(String courseName) async {
    setState(() {
      _customEvents.removeWhere((e) => e.course.toLowerCase().trim() == courseName.toLowerCase().trim());
    });
    await TimetableStorage.saveCustomEvents(_customEvents);
    await HomeWidgetService.updateNextClassWidget();
    if (!mounted) return;
    
    CustomToast.showSuccess(context, 'Removed "$courseName" from final timetable.');
  }

  Future<void> _changeCourseSection(String courseName, String newSection) async {
    if (_snapshot == null) return;
    
    // Find all events for the course in the new section
    final newEvents = _snapshot!.schedule.where((e) =>
      e.course.toLowerCase().trim() == courseName.toLowerCase().trim() &&
      e.section == newSection
    ).toList();
    
    setState(() {
      // Remove old events
      _customEvents.removeWhere((e) => e.course.toLowerCase().trim() == courseName.toLowerCase().trim());
      // Add new events
      _customEvents.addAll(newEvents);
    });
    
    await TimetableStorage.saveCustomEvents(_customEvents);
    await HomeWidgetService.updateNextClassWidget();
    if (!mounted) return;
    
    CustomToast.showSuccess(context, 'Changed "$courseName" section to $newSection.');
  }

  String _formatCourseEventsSubtitle(List<TimetableDayEvent> events) {
    if (events.isEmpty) return 'No classes scheduled';
    final slotsStr = events.map((e) => '${e.day.substring(0, 3)} ${e.time} (${e.room})').join(' • ');
    final teachers = events.map((e) => e.teacher.trim()).where((t) => t.isNotEmpty).toSet().join(', ');
    return '$slotsStr\nTeacher: ${teachers.isNotEmpty ? teachers : 'N/A'}';
  }

  bool _doesSectionClashWithTimetable(String courseName, String section) {
    if (_snapshot == null) return false;
    
    final newEvents = _snapshot!.schedule.where((e) =>
      e.course.toLowerCase().trim() == courseName.toLowerCase().trim() &&
      e.section == section
    ).toList();
    
    for (final e1 in newEvents) {
      final e1Blocks = _getEventBlockIndices(e1);
      
      final otherCourseEvents = _customEvents.where((e2) =>
        e2.course.toLowerCase().trim() != courseName.toLowerCase().trim() &&
        e2.day.toLowerCase() == e1.day.toLowerCase()
      );
      
      for (final e2 in otherCourseEvents) {
        final e2Blocks = _getEventBlockIndices(e2);
        if (e1Blocks.any((b) => e2Blocks.contains(b))) {
          return true;
        }
      }
    }
    
    return false;
  }

  Future<void> _exportGridToGallery() async {
    try {
      // Check for permission first
      bool hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        hasAccess = await Gal.requestAccess();
      }
      if (!mounted) return;
      if (!hasAccess) {
        CustomToast.showError(context, 'Gallery save permission is required to download the timetable.');
        return;
      }

      // Show progress dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Generating timetable image...'),
                ],
              ),
            ),
          ),
        ),
      );

      // Delay to ensure the repaint boundary is rendered
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;

      final boundary = _gridBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        Navigator.pop(context);
        throw Exception("Could not locate timetable boundary renderer.");
      }

      final image = await boundary.toImage(pixelRatio: 3.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        if (mounted) Navigator.pop(context);
        throw Exception("Failed to extract image byte data.");
      }
      final pngBytes = byteData.buffer.asUint8List();

      // Close loading dialog
      if (mounted) Navigator.pop(context);

      // Save to gallery
      await Gal.putImageBytes(pngBytes);

      if (mounted) {
        CustomToast.showSuccess(context, 'Timetable saved to your gallery');
      }
    } catch (e) {
      debugPrint("Export to gallery error: $e");
      if (mounted) {
        CustomToast.showError(context, 'Failed to save to gallery: $e');
      }
    }
  }

  bool _isCoreCourse(String course, String dept, int semester, [TimetableSnapshot? snapshotOverride]) {
    final snap = snapshotOverride ?? _snapshot;
    if (snap == null) return false;

    // 1. Get all parent sections (e.g. CS-6A, CS-6B) in this department and semester
    final regex = RegExp('^${RegExp.escape(dept)}-$semester([A-Z]+)\$', caseSensitive: false);
    
    final allSectionsInDeptSem = snap.schedule
        .map((e) => e.section.replaceAll(RegExp(r'[0-9]+$'), ''))
        .where((s) => regex.hasMatch(s))
        .toSet()
        .toList();

    if (allSectionsInDeptSem.isEmpty) return false;

    // 2. Count unique parent sections that have this course scheduled
    final sectionsWithThisCourse = snap.schedule
        .where((e) => e.course.toLowerCase().trim() == course.toLowerCase().trim())
        .map((e) => e.section.replaceAll(RegExp(r'[0-9]+$'), ''))
        .where((s) => allSectionsInDeptSem.contains(s))
        .toSet();

    final ratio = sectionsWithThisCourse.length / allSectionsInDeptSem.length;
    return ratio >= 0.7;
  }

  bool _doesCourseMatch(String timetableCourse, String transcriptCourseName, String transcriptCourseCode) {
    final tt = _normalizeCourseString(timetableCourse);
    final name = _normalizeCourseString(transcriptCourseName);
    final code = _normalizeCode(transcriptCourseCode);

    if (tt.isEmpty) return false;

    // 1. Exact match
    if (tt == name) return true;

    // 2. Code match (e.g. "CS3001" or "CS-3001" in timetable course string)
    if (code.isNotEmpty) {
      final ttCode = _normalizeCode(timetableCourse);
      if (ttCode.contains(code) || tt.contains(code)) return true;
    }

    // 3. Substring containment
    if (name.isNotEmpty) {
      if (tt.contains(name) || name.contains(tt)) return true;
    }

    // 4. Token / Word overlap (e.g. "Parallel and Distributed Computing" vs "Parallel & Distributed Computing")
    final ttWords = tt.split(' ').where((w) => w.length > 2 && w != 'and' && w != 'the' && w != 'for').toSet();
    final nameWords = name.split(' ').where((w) => w.length > 2 && w != 'and' && w != 'the' && w != 'for').toSet();
    if (ttWords.isNotEmpty && nameWords.isNotEmpty) {
      final common = ttWords.intersection(nameWords);
      final ratio = common.length / nameWords.length;
      if (ratio >= 0.5) return true;
    }

    // 5. Acronym match (e.g. "PDC" for "Parallel and Distributed Computing")
    if (nameWords.length >= 2) {
      final acronym = nameWords.map((w) => w[0]).join();
      if (tt == acronym) return true;
    }

    return false;
  }

  String _normalizeCourseString(String text) {
    return text
        .toLowerCase()
        .replaceAll('&', 'and')
        .replaceAll(RegExp(r'\(.*?\)'), '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _normalizeCode(String code) {
    return code.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '').trim();
  }

  String _resolveCourseSection(
    String rawSection, {
    required String defaultDept,
    required int defaultSemester,
    required String defaultSection,
  }) {
    final clean = rawSection.trim().toUpperCase().replaceAll(' ', '');
    if (clean.isEmpty) return defaultSection;

    // Pattern 1: Full section e.g. "BCS-7B" or "CS-7B" or "SE-6A"
    final fullRegex = RegExp(r'^([A-Za-z]+)-?([0-9]+)([A-Za-z]*[0-9]*)$');
    final fullMatch = fullRegex.firstMatch(clean);
    if (fullMatch != null) {
      final rawDept = fullMatch.group(1)!;
      final sem = fullMatch.group(2)!;
      final letter = fullMatch.group(3) ?? '';
      final mappedDept = _deptMapping[rawDept] ?? rawDept;
      return '$mappedDept-$sem$letter';
    }

    // Pattern 2: e.g. "7B" or "7B1"
    final semLetterRegex = RegExp(r'^([0-9]+)([A-Za-z]+[0-9]*)$');
    final semLetterMatch = semLetterRegex.firstMatch(clean);
    if (semLetterMatch != null) {
      final sem = semLetterMatch.group(1)!;
      final letter = semLetterMatch.group(2)!;
      return '$defaultDept-$sem$letter';
    }

    // Pattern 3: e.g. "B" or "B1" or "A"
    final letterOnlyRegex = RegExp(r'^([A-Za-z]+[0-9]*)$');
    final letterOnlyMatch = letterOnlyRegex.firstMatch(clean);
    if (letterOnlyMatch != null) {
      final letter = letterOnlyMatch.group(1)!;
      return '$defaultDept-$defaultSemester$letter';
    }

    return defaultSection;
  }

  String _getOrdinal(int number) {
    switch (number) {
      case 1: return '1st';
      case 2: return '2nd';
      case 3: return '3rd';
      case 4: return '4th';
      case 5: return '5th';
      case 6: return '6th';
      case 7: return '7th';
      case 8: return '8th';
      default: return '${number}th';
    }
  }
}

