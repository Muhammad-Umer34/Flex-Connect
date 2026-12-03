import 'package:flutter/material.dart';
import '../../models/faculty.dart';
import '../../models/faculty_review.dart';
import '../../services/faculty_review_storage.dart';
import 'widgets/faculty_avatar.dart';
import 'widgets/faculty_details_sheet.dart';
import 'package:app/theme/tones.dart';


class FacultyReviewScreen extends StatefulWidget {
  const FacultyReviewScreen({super.key});

  @override
  State<FacultyReviewScreen> createState() => _FacultyReviewScreenState();
}

class _FacultyReviewScreenState extends State<FacultyReviewScreen> {
  List<Faculty> _allFaculty = [];
  List<Faculty> _filteredFaculty = [];
  Map<String, List<String>> _campusDepartmentsMap = {};
  List<String> _campusesList = [];
  List<String> _departmentsList = [];
  Map<String, List<FacultyReview>> _reviewsMap = {};

  String _selectedCampus = 'All Campuses';
  String _selectedDepartment = 'All Departments';
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();


  @override
  void initState() {
    super.initState();
    _loadData();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final facultyList = await Faculty.loadFromAssets();
    final campusDeps = await Faculty.loadCampusesAndDepartments();
    final reviewsMap = await FacultyReviewStorage.loadAllReviews();

    // Setup campus list
    final campuses = ['All Campuses', ...campusDeps.keys.toList()..sort()];

    if (mounted) {
      setState(() {
        _allFaculty = facultyList;
        _filteredFaculty = facultyList;
        _campusDepartmentsMap = campusDeps;
        _campusesList = campuses;
        _reviewsMap = reviewsMap;
        _updateDepartmentsList();
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged() {
    _filterFaculty();
  }

  void _updateDepartmentsList() {
    if (_selectedCampus == 'All Campuses') {
      // Get all unique departments across all campuses
      final allDepts = <String>{};
      for (final depts in _campusDepartmentsMap.values) {
        allDepts.addAll(depts);
      }
      _departmentsList = ['All Departments', ...allDepts.toList()..sort()];
    } else {
      // Get departments of selected campus
      final depts = _campusDepartmentsMap[_selectedCampus] ?? [];
      _departmentsList = ['All Departments', ...depts.toList()..sort()];
    }
  }

  void _filterFaculty() {
    final query = _searchController.text.toLowerCase().trim();
    final campus = _selectedCampus == 'All Campuses' ? null : _selectedCampus;
    final department = _selectedDepartment == 'All Departments' ? null : _selectedDepartment;

    setState(() {
      _filteredFaculty = _allFaculty.where((faculty) {
        final matchesQuery = query.isEmpty ||
            faculty.name.toLowerCase().contains(query) ||
            faculty.email.toLowerCase().contains(query);

        final matchesCampus = campus == null || faculty.campus.toLowerCase() == campus.toLowerCase();
        final matchesDept = department == null || faculty.department.toLowerCase() == department.toLowerCase();

        return matchesQuery && matchesCampus && matchesDept;
      }).toList();
    });
  }

  void _showFacultyDetails(Faculty faculty) {
    final email = faculty.email.trim();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return FacultyDetailsSheet(
          faculty: faculty,
          reviews: _reviewsMap[email] ?? [],
          onReviewSubmitted: (updatedReviews) {
            setState(() {
              _reviewsMap[email] = updatedReviews;
            });
          },
        );
      },
    );
  }

  Future<void> _pickFrom({
    required String title,
    required List<String> options,
    required String current,
    required ValueChanged<String> onPicked,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final t = Tones.of(context);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink)),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: options.length,
                  itemBuilder: (context, i) {
                    final option = options[i];
                    final selected = option == current;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      title: Text(
                        option,
                        style: TextStyle(fontSize: 15, color: t.ink, fontWeight: selected ? FontWeight.w500 : FontWeight.w400),
                      ),
                      trailing: selected ? Icon(Icons.check_rounded, color: t.accent) : null,
                      onTap: () => Navigator.pop(context, option),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked != null) onPicked(picked);
  }

  Widget _filterButton(Tones t, {required String label, required String value, required bool active, required VoidCallback onTap}) {
    return Expanded(
      child: Material(
        color: active ? t.accentSoft : t.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: active ? BorderSide(color: t.accent, width: 1.5) : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: TextStyle(fontSize: 11, color: t.muted)),
                      Text(
                        value,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: active ? t.accent : t.ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: t.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    final campusActive = _selectedCampus != 'All Campuses';
    final deptActive = _selectedDepartment != 'All Departments';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Faculty reviews', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Read what students say, and add your own review.', style: TextStyle(fontSize: 13, color: t.muted)),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _searchController,
                          style: TextStyle(fontSize: 14, color: t.ink),
                          decoration: InputDecoration(
                            hintText: 'Search by name or email',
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
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _filterButton(
                              t,
                              label: 'Campus',
                              value: campusActive ? _selectedCampus : 'All',
                              active: campusActive,
                              onTap: () => _pickFrom(
                                title: 'Campus',
                                options: _campusesList,
                                current: _selectedCampus,
                                onPicked: (val) => setState(() {
                                  _selectedCampus = val;
                                  _selectedDepartment = 'All Departments';
                                  _updateDepartmentsList();
                                  _filterFaculty();
                                }),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _filterButton(
                              t,
                              label: 'Department',
                              value: deptActive ? _selectedDepartment : 'All',
                              active: deptActive,
                              onTap: () => _pickFrom(
                                title: 'Department',
                                options: _departmentsList,
                                current: _selectedDepartment,
                                onPicked: (val) => setState(() {
                                  _selectedDepartment = val;
                                  _filterFaculty();
                                }),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          _filteredFaculty.length == 1 ? '1 teacher' : '${_filteredFaculty.length} teachers',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_filteredFaculty.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Icon(Icons.person_search_outlined, size: 32, color: t.muted),
                          const SizedBox(height: 10),
                          Text('No teachers match', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                          const SizedBox(height: 2),
                          Text('Check the spelling or clear a filter.', style: TextStyle(fontSize: 13, color: t.muted)),
                        ],
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    sliver: DecoratedSliver(
                      decoration: BoxDecoration(
                        color: t.surface,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      sliver: SliverList.separated(
                        itemCount: _filteredFaculty.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: t.border, indent: 72),
                        itemBuilder: (context, index) {
                          final faculty = _filteredFaculty[index];
                          final reviews = _reviewsMap[faculty.email.trim()] ?? const <FacultyReview>[];
                          return _FacultyRow(
                            faculty: faculty,
                            reviews: reviews,
                            tones: t,
                            onTap: () => _showFacultyDetails(faculty),
                            isFirst: index == 0,
                            isLast: index == _filteredFaculty.length - 1,
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _FacultyRow extends StatelessWidget {
  const _FacultyRow({
    required this.faculty,
    required this.reviews,
    required this.tones,
    required this.onTap,
    required this.isFirst,
    required this.isLast,
  });

  final Faculty faculty;
  final List<FacultyReview> reviews;
  final Tones tones;
  final VoidCallback onTap;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final t = tones;
    final hasReviews = reviews.isNotEmpty;
    final avg = hasReviews ? reviews.map((r) => r.rating).reduce((a, b) => a + b) / reviews.length : 0.0;
    final where = [faculty.department, faculty.campus].where((s) => s.trim().isNotEmpty).join(', ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.vertical(
        top: isFirst ? const Radius.circular(22) : Radius.zero,
        bottom: isLast ? const Radius.circular(22) : Radius.zero,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            FacultyAvatar(faculty: faculty, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          faculty.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink),
                        ),
                      ),
                      if (faculty.hecApproved) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.verified_outlined, size: 14, color: t.muted, semanticLabel: 'HEC approved supervisor'),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    faculty.designation,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: t.muted),
                  ),
                  if (where.isNotEmpty)
                    Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.faint)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            hasReviews
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star_rounded, size: 15, color: t.warning),
                          const SizedBox(width: 2),
                          Text(avg.toStringAsFixed(1), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: t.ink)),
                        ],
                      ),
                      Text('${reviews.length} ${reviews.length == 1 ? 'review' : 'reviews'}', style: TextStyle(fontSize: 11, color: t.muted)),
                    ],
                  )
                : Text('No reviews', style: TextStyle(fontSize: 12, color: t.faint)),
          ],
        ),
      ),
    );
  }
}
