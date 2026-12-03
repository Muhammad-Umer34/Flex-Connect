import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/timetable_models.dart';
import '../../services/timetable_storage.dart';
import '../../services/timetable_parser.dart';
import '../../services/lahore_timetable_service.dart';
import '../../widgets/custom_toast.dart';
import 'package:app/theme/app_palette.dart';
import 'package:app/widgets/hero_card.dart';

class FreeRoomFinderScreen extends StatefulWidget {
  const FreeRoomFinderScreen({super.key});

  @override
  State<FreeRoomFinderScreen> createState() => _FreeRoomFinderScreenState();
}

class _FreeRoomFinderScreenState extends State<FreeRoomFinderScreen> {
  bool _isLoading = true;
  bool _isAutoFetching = false;
  bool _timetableNotConfigured = false;
  bool _isLahoreCampus = false;

  List<TimetableDayEvent> _allEvents = [];
  List<String> _allRooms = [];

  late String _selectedDay;
  String _selectedSlot = '08:30-10:00';
  String _searchQuery = '';
  String _status = 'Free';
  bool _showTime = false;
  String _selectedCategory = 'All';

  final TextEditingController _searchController = TextEditingController();

  static const List<String> _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  static const List<String> _standardSlots = [
    '08:30-10:00',
    '10:00-11:30',
    '11:30-13:00',
    '13:00-14:30',
    '14:30-16:00',
    '16:00-17:30',
    '17:30-19:00',
    '19:00-20:30',
  ];

  static const List<String> _statuses = ['Free', 'Occupied', 'All rooms'];

  static const List<String> _categories = [
    'All',
    'F-Block (2nd Flr)',
    'F-Block (3rd Flr)',
    'C-Block',
    'Computer Labs',
    'Eng Labs',
  ];


  @override
  void initState() {
    super.initState();
    _initDayAndSlot();
    _loadTimetableData();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static int _timeToMinutes(String timeStr) {
    final clean = timeStr.trim();
    final parts = clean.split(':');
    if (parts.length < 2) return 0;
    int h = int.tryParse(parts[0]) ?? 0;
    int m = int.tryParse(parts[1].split(RegExp(r'\D')).first) ?? 0;
    if (clean.toLowerCase().contains('pm') && h < 12) h += 12;
    if (clean.toLowerCase().contains('am') && h == 12) h = 0;
    return h * 60 + m;
  }

  static bool _isSlotOverlapping(String eventTime, String targetSlot) {
    final eParts = eventTime.split('-');
    final tParts = targetSlot.split('-');
    if (eParts.length != 2 || tParts.length != 2) return false;

    final eStart = _timeToMinutes(eParts[0]);
    final eEnd = _timeToMinutes(eParts[1]);
    final tStart = _timeToMinutes(tParts[0]);
    final tEnd = _timeToMinutes(tParts[1]);

    // Interval overlap: [eStart, eEnd) intersects [tStart, tEnd)
    return eStart < tEnd && eEnd > tStart;
  }

  static String _formatSlotLabel(String slot) {
    final parts = slot.split('-');
    if (parts.length != 2) return slot;
    return '${_formatTime12(parts[0])} - ${_formatTime12(parts[1])}';
  }

  static String _formatTime12(String t24) {
    final parts = t24.trim().split(':');
    if (parts.length < 2) return t24;
    int h = int.tryParse(parts[0]) ?? 0;
    int m = int.tryParse(parts[1]) ?? 0;
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  void _initDayAndSlot() {
    final now = DateTime.now();
    final dayIndex = now.weekday - 1;
    _selectedDay = (dayIndex >= 0 && dayIndex < _days.length) ? _days[dayIndex] : 'Monday';

    // Auto-detect current active time slot based on device time
    final currentTimeInMins = now.hour * 60 + now.minute;
    for (final slot in _standardSlots) {
      final parts = slot.split('-');
      final start = _timeToMinutes(parts[0]);
      final end = _timeToMinutes(parts[1]);
      if (currentTimeInMins >= start && currentTimeInMins < end) {
        _selectedSlot = slot;
        return;
      }
    }
    _selectedSlot = _standardSlots.first;
  }

  Future<void> _loadTimetableData() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final campus = preferences.getString('student_campus')?.trim() ?? '';
      _isLahoreCampus = campus.toLowerCase().contains('lahore');

      final snapshot = await TimetableStorage.load();
      if (snapshot == null || snapshot.schedule.isEmpty) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _timetableNotConfigured = true;
          });
        }
        return;
      }

      _processSnapshot(snapshot);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _processSnapshot(TimetableSnapshot snapshot) {
    final events = snapshot.schedule;

    // Extract unique clean room list
    final roomsSet = <String>{};
    for (final e in events) {
      final r = e.room.trim();
      if (r.isNotEmpty &&
          !r.toLowerCase().contains('virtual') &&
          !r.toLowerCase().contains('online') &&
          r != '-' &&
          r.toLowerCase() != 'n/a' &&
          r.toLowerCase() != 'room') {
        roomsSet.add(r);
      }
    }

    final roomsList = roomsSet.toList()
      ..sort((a, b) {
        // Natural sorting: numbers, blocks, etc.
        return a.compareTo(b);
      });

    if (mounted) {
      setState(() {
        _allEvents = events;
        _allRooms = roomsList;
        _timetableNotConfigured = false;
        _isLoading = false;
      });
    }
  }

  Future<void> _autoDownloadLahoreTimetable() async {
    setState(() {
      _isAutoFetching = true;
    });

    try {
      final result = await LahoreTimetableService.downloadTimetable();
      final preferences = await SharedPreferences.getInstance();
      final campus = preferences.getString('student_campus')?.trim() ?? 'Lahore';
      final degreeText = (preferences.getString('student_degree') ?? '').toLowerCase();
      final degreeLevel = degreeText.contains('master') || degreeText.contains('ms') || degreeText.contains('phd')
          ? 'masters'
          : 'bachelors';

      final snapshot = await TimetableParser.parse(
        fileBytes: result.bytes,
        campus: campus,
        degreeLevel: degreeLevel,
      );

      await TimetableStorage.save(snapshot);

      if (!mounted) return;
      _processSnapshot(snapshot);
      setState(() {
        _isAutoFetching = false;
      });
      CustomToast.showSuccess(context, 'Lahore timetable loaded');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAutoFetching = false;
      });
      CustomToast.showError(context, "Couldn't load the timetable. Check your connection and try again.");
    }
  }

  bool _matchesCategory(String room, String category) {
    if (category == 'All') return true;
    final r = room.toUpperCase();
    switch (category) {
      case 'F-Block (2nd Flr)':
        return r.startsWith('F-2');
      case 'F-Block (3rd Flr)':
        return r.startsWith('F-3');
      case 'C-Block':
        return r.startsWith('C-');
      case 'Computer Labs':
        return r.startsWith('LAB-') || r == 'LAB' || r.contains('CS LAB');
      case 'Eng Labs':
        return r.contains('ENG LAB') || r.startsWith('ENG');
      default:
        return true;
    }
  }

  /// Start (in minutes) of the room's next class after [targetSlot], or null if it stays free.
  int? _nextStartFor(List<TimetableDayEvent> dayEvents, String room, String targetSlot) {
    final tParts = targetSlot.split('-');
    final targetEnd = tParts.length == 2 ? _timeToMinutes(tParts[1]) : 0;
    int? best;
    for (final e in dayEvents) {
      if (e.room.trim().toLowerCase() != room.trim().toLowerCase()) continue;
      final parts = e.time.split('-');
      if (parts.length < 2) continue;
      final start = _timeToMinutes(parts[0]);
      if (start >= targetEnd && (best == null || start < best)) best = start;
    }
    return best;
  }

  static String _minutesLabel(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$h12:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Free rooms', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _timetableNotConfigured
              ? _buildNotConfigured(t)
              : _buildMainContent(t),
    );
  }

  Widget _buildNotConfigured(_Tones t) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.meeting_room_outlined, size: 40, color: t.muted),
            const SizedBox(height: 16),
            Text(
              'Load your campus timetable first',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink),
            ),
            const SizedBox(height: 6),
            Text(
              _isLahoreCampus
                  ? 'The official Lahore timetable can be loaded in one tap. Free rooms are worked out from it.'
                  : 'Upload your campus timetable from More, then Weekly timetable. Free rooms are worked out from it.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.muted, height: 1.5),
            ),
            if (_isLahoreCampus) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _isAutoFetching ? null : _autoDownloadLahoreTimetable,
                  icon: _isAutoFetching
                      ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: t.muted))
                      : const Icon(Icons.cloud_download_outlined, size: 18),
                  label: Text(_isAutoFetching ? 'Loading timetable…' : 'Load the Lahore timetable'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent(_Tones t) {
    final dayEvents = _allEvents.where((e) => e.day.trim().toLowerCase() == _selectedDay.toLowerCase()).toList();

    final occupied = <String, TimetableDayEvent>{};
    for (final e in dayEvents) {
      if (_isSlotOverlapping(e.time, _selectedSlot)) occupied[e.room.trim()] = e;
    }

    final inCategory = _allRooms.where((r) => _matchesCategory(r, _selectedCategory)).toList();
    final freeCount = inCategory.where((r) => !occupied.containsKey(r)).length;
    final rooms = inCategory.where((room) {
      if (_status == 'Free' && occupied.containsKey(room)) return false;
      if (_status == 'Occupied' && !occupied.containsKey(room)) return false;
      return _searchQuery.isEmpty || room.toLowerCase().contains(_searchQuery);
    }).toList()
      // Free rooms first, then by name.
      ..sort((a, b) {
        final byState = (occupied.containsKey(a) ? 1 : 0).compareTo(occupied.containsKey(b) ? 1 : 0);
        return byState != 0 ? byState : a.compareTo(b);
      });

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeroCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Where can I sit?', style: TextStyle(fontSize: 13, color: HeroCard.sub)),
                      const SizedBox(height: 6),
                      Text(
                        freeCount == 1 ? '1 room free' : '$freeCount rooms free',
                        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.15, color: HeroCard.fg),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$_selectedDay, ${_formatSlotLabel(_selectedSlot)}',
                              style: TextStyle(fontSize: 13, color: HeroCard.sub),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => setState(() => _showTime = !_showTime),
                            icon: Icon(_showTime ? Icons.expand_less_rounded : Icons.schedule_rounded, size: 18),
                            label: Text(_showTime ? 'Done' : 'Change time'),
                            style: TextButton.styleFrom(
                              foregroundColor: HeroCard.fg,
                              backgroundColor: Colors.white.withValues(alpha: 0.14),
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_showTime) ...[
                  const SizedBox(height: 16),
                  _buildSegments(t, _days, _selectedDay, (v) => setState(() => _selectedDay = v), label: (d) => d.substring(0, 3)),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
        if (_showTime) SliverToBoxAdapter(child: _buildSlotPills(t)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSegments(t, _statuses, _status, (v) => setState(() => _status = v), label: (v) {
                  final n = switch (v) { 'Free' => freeCount, 'Occupied' => inCategory.length - freeCount, _ => inCategory.length };
                  return '${v == 'All rooms' ? 'All' : v} $n';
                }),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchController,
                  style: TextStyle(fontSize: 14, color: t.ink),
                  decoration: InputDecoration(
                    hintText: 'Search rooms',
                    prefixIcon: Icon(Icons.search_rounded, size: 20, color: t.muted),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: Icon(Icons.close_rounded, size: 18, color: t.muted),
                            onPressed: _searchController.clear,
                          ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final cat in _categories) _buildFilterChip(t, cat == 'All' ? 'All buildings' : cat, cat),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        if (rooms.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Icon(Icons.search_off_rounded, size: 32, color: t.muted),
                  const SizedBox(height: 10),
                  Text('No rooms match', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                  const SizedBox(height: 2),
                  Text('Try another filter, building or time slot.', style: TextStyle(fontSize: 13, color: t.muted)),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 84,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  final room = rooms[i];
                  final event = occupied[room];
                  final String detail;
                  if (event != null) {
                    detail = event.course.isNotEmpty ? event.course : 'Class in session';
                  } else {
                    final next = _nextStartFor(dayEvents, room, _selectedSlot);
                    detail = next == null ? 'Free for the rest of the day' : 'Free until ${_minutesLabel(next)}';
                  }
                  return _RoomTile(room: room, detail: detail, inUse: event != null, tones: t);
                },
                childCount: rooms.length,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSegments(_Tones t, List<String> values, String current, ValueChanged<String> onSelect, {String Function(String)? label}) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          for (final value in values)
            Expanded(
              child: Semantics(
                selected: value == current,
                button: true,
                label: value,
                excludeSemantics: true,
                onTap: () => onSelect(value),
                child: InkWell(
                  onTap: () => onSelect(value),
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == current ? t.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      label?.call(value) ?? value,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: value == current ? t.onAccent : t.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSlotPills(_Tones t) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: _standardSlots.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final slot = _standardSlots[i];
          final selected = slot == _selectedSlot;
          return Semantics(
            selected: selected,
            button: true,
            child: InkWell(
              onTap: () => setState(() => _selectedSlot = slot),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? t.accent : t.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _formatTime12(slot.split('-').first),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: selected ? t.onAccent : t.ink),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterChip(_Tones t, String label, String value) {
    final selected = value == _selectedCategory;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: () => setState(() => _selectedCategory = value),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? t.accent : t.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: selected ? t.onAccent : t.muted),
          ),
        ),
      ),
    );
  }
}

/// Resolved colors for the active theme.
class _Tones {
  _Tones(bool d)
      : ink = d ? AppPalette.dText : AppPalette.ink,
        muted = d ? AppPalette.dMuted : AppPalette.muted,
        surface = d ? AppPalette.dSurface : AppPalette.surface,
        fill = d ? AppPalette.dBg : AppPalette.fill,
        border = d ? AppPalette.dBorder : AppPalette.border,
        accent = AppPalette.accent(d),
        accentSoft = d ? AppPalette.dAccentSoft : AppPalette.accentSoft,
        onAccent = AppPalette.onAccent(d),
        success = d ? AppPalette.dSuccess : AppPalette.success,
        danger = d ? AppPalette.dDanger : AppPalette.danger;

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, surface, fill, border, accent, accentSoft, onAccent, success, danger;
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room, required this.detail, required this.inUse, required this.tones});

  final String room;
  final String detail;
  final bool inUse;
  final _Tones tones;

  @override
  Widget build(BuildContext context) {
    final t = tones;
    return Semantics(
      label: '$room, ${inUse ? 'occupied' : 'free'}. $detail',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    room,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: inUse ? t.muted : t.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: inUse ? t.danger : t.success, shape: BoxShape.circle),
                ),
              ],
            ),
            const Spacer(),
            Text(
              inUse ? 'Occupied: $detail' : detail,
              style: TextStyle(fontSize: 12, color: t.muted, height: 1.3),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
