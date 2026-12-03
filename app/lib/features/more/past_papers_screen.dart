import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/past_paper.dart';
import 'package:app/theme/app_palette.dart';

/// Resolved colors for the active theme.
class _Tones {
  _Tones(bool d)
      : ink = d ? AppPalette.dText : AppPalette.ink,
        muted = d ? AppPalette.dMuted : AppPalette.muted,
        faint = d ? AppPalette.dFaint : AppPalette.faint,
        surface = d ? AppPalette.dSurface : AppPalette.surface,
        fill = d ? AppPalette.dRaised : AppPalette.fill,
        border = d ? AppPalette.dBorder : AppPalette.border,
        accent = AppPalette.accent(d),
        onAccent = AppPalette.onAccent(d);

  factory _Tones.of(BuildContext context) => _Tones(Theme.of(context).brightness == Brightness.dark);

  final Color ink, muted, faint, surface, fill, border, accent, onAccent;
}

Widget _sheet(_Tones t, List<Widget> rows, {double indent = 0}) {
  return Container(
    decoration: BoxDecoration(
      color: t.surface,
      borderRadius: BorderRadius.circular(22),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(height: 1, color: t.border, indent: indent),
          rows[i],
        ],
      ],
    ),
  );
}

class PastPapersScreen extends StatefulWidget {
  const PastPapersScreen({super.key});

  @override
  State<PastPapersScreen> createState() => _PastPapersScreenState();
}

class _PastPapersScreenState extends State<PastPapersScreen> {
  Map<String, List<PastPaper>> _papersBySubject = {};
  List<String> _uniqueSubjects = [];
  List<String> _filteredSubjects = [];
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadPapersData();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPapersData() async {
    final papers = await PastPaper.loadFromAssets();

    final grouped = <String, List<PastPaper>>{};
    for (final paper in papers) {
      (grouped[paper.subject] ??= []).add(paper);
    }
    final subjects = grouped.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    if (mounted) {
      setState(() {
        _papersBySubject = grouped;
        _uniqueSubjects = subjects;
        _filteredSubjects = subjects;
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredSubjects = _uniqueSubjects.where((subject) => subject.toLowerCase().contains(query)).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final totalFiles = _papersBySubject.values.fold<int>(0, (sum, list) => sum + list.length);

    // Group the visible courses under their first letter.
    final byLetter = <String, List<String>>{};
    for (final s in _filteredSubjects) {
      final first = s.trim().isEmpty ? '#' : s.trim()[0].toUpperCase();
      (byLetter[RegExp(r'[A-Z]').hasMatch(first) ? first : '#'] ??= []).add(s);
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Past papers', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Text(
                  '${_uniqueSubjects.length} courses, $totalFiles files from the FAST Drive archive',
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _searchController,
                  style: TextStyle(fontSize: 14, color: t.ink),
                  decoration: InputDecoration(
                    hintText: 'Search a course, like Data Structures',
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
                const SizedBox(height: 20),
                if (_filteredSubjects.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        Icon(Icons.search_off_rounded, size: 32, color: t.muted),
                        const SizedBox(height: 10),
                        Text('No courses match', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                        const SizedBox(height: 2),
                        Text('Try a shorter word or the course code.', style: TextStyle(fontSize: 13, color: t.muted)),
                      ],
                    ),
                  )
                else
                  for (final entry in byLetter.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
                      child: Text(entry.key, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.muted)),
                    ),
                    _sheet(t, [
                      for (final subject in entry.value)
                        _SubjectRow(
                          subject: subject,
                          count: _papersBySubject[subject]?.length ?? 0,
                          tones: t,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => SubjectPapersScreen(
                                subjectName: subject,
                                papers: _papersBySubject[subject] ?? const [],
                              ),
                            ),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 16),
                  ],
              ],
            ),
    );
  }
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({required this.subject, required this.count, required this.tones, required this.onTap});

  final String subject;
  final int count;
  final _Tones tones;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tones;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
        child: Row(
          children: [
            Expanded(
              child: Text(subject, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink, height: 1.25)),
            ),
            const SizedBox(width: 12),
            Text('$count ${count == 1 ? 'file' : 'files'}', style: TextStyle(fontSize: 12, color: t.muted)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 20, color: t.faint),
          ],
        ),
      ),
    );
  }
}

class SubjectPapersScreen extends StatefulWidget {
  final String subjectName;
  final List<PastPaper> papers;

  const SubjectPapersScreen({
    super.key,
    required this.subjectName,
    required this.papers,
  });

  @override
  State<SubjectPapersScreen> createState() => _SubjectPapersScreenState();
}

class _SubjectPapersScreenState extends State<SubjectPapersScreen> {
  final Map<String, List<PastPaper>> _groupedPapers = {};
  String? _selectedCategory; // null = all

  @override
  void initState() {
    super.initState();
    _groupAndFilterPapers();
  }

  void _groupAndFilterPapers() {
    for (final key in const ['Finals', 'Mid 1', 'Mid 2', 'Quizzes', 'Assignments', 'Slides', 'Other']) {
      _groupedPapers[key] = [];
    }

    for (final paper in widget.papers) {
      final pc = paper.category.trim().toLowerCase();
      if (pc == 'mid 1' || pc == 'mid1') {
        _groupedPapers['Mid 1']!.add(paper);
      } else if (pc == 'mid 2' || pc == 'mid2') {
        _groupedPapers['Mid 2']!.add(paper);
      } else if (pc == 'finals' || pc == 'final') {
        _groupedPapers['Finals']!.add(paper);
      } else if (pc == 'quizzes' || pc == 'quiz') {
        _groupedPapers['Quizzes']!.add(paper);
      } else if (pc == 'assignments' || pc == 'assignment') {
        _groupedPapers['Assignments']!.add(paper);
      } else if (pc == 'slides' || pc == 'slide' || pc == 'lecture' || pc == 'lectures') {
        _groupedPapers['Slides']!.add(paper);
      } else {
        _groupedPapers['Other']!.add(paper);
      }
    }

    _groupedPapers.removeWhere((key, list) => list.isEmpty);
  }

  Future<void> _openPaperLink(String url) async {
    void fail() {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't open this file. Check your connection and try again.")),
        );
      }
    }

    try {
      if (!await launchUrl(Uri.parse(url), mode: LaunchMode.inAppWebView)) fail();
    } catch (_) {
      fail();
    }
  }

  static String _fileKind(String fileName) {
    final name = fileName.toLowerCase();
    if (name.endsWith('.pdf')) return 'PDF';
    if (name.endsWith('.ppt') || name.endsWith('.pptx')) return 'PPT';
    if (name.endsWith('.doc') || name.endsWith('.docx')) return 'DOC';
    if (name.endsWith('.xlsx') || name.endsWith('.xls') || name.endsWith('.csv')) return 'XLS';
    if (name.endsWith('.zip') || name.endsWith('.rar')) return 'ZIP';
    return 'FILE';
  }

  static String _displayName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    return base.replaceAll('_', ' ').trim();
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tones.of(context);
    final categories = _groupedPapers.keys.toList();
    final visible = _selectedCategory == null ? categories : [_selectedCategory!];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text(
          widget.subjectName,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: categories.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.folder_off_outlined, size: 32, color: t.muted),
                    const SizedBox(height: 10),
                    Text('No files for this course yet', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Text(
                  '${widget.papers.length} ${widget.papers.length == 1 ? 'file' : 'files'}. Tap one to open it.',
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _chip(t, 'All', widget.papers.length, null),
                    for (final c in categories) _chip(t, c, _groupedPapers[c]!.length, c),
                  ],
                ),
                const SizedBox(height: 20),
                for (final category in visible) ...[
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(category, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.muted)),
                  ),
                  _sheet(
                    t,
                    [
                      for (final paper in _groupedPapers[category]!)
                        InkWell(
                          onTap: () => _openPaperLink(paper.link),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: t.fill, borderRadius: BorderRadius.circular(14)),
                                  child: Text(
                                    _fileKind(paper.fileName),
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: t.muted),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    _displayName(paper.fileName),
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: t.ink, height: 1.3),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(Icons.open_in_new_rounded, size: 18, color: t.faint, semanticLabel: 'Open'),
                              ],
                            ),
                          ),
                        ),
                    ],
                    indent: 68,
                  ),
                  const SizedBox(height: 20),
                ],
              ],
            ),
    );
  }

  Widget _chip(_Tones t, String label, int count, String? value) {
    final selected = _selectedCategory == value;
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
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$label  '),
              TextSpan(text: '$count', style: TextStyle(color: selected ? t.onAccent.withValues(alpha: 0.7) : t.faint)),
            ]),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: selected ? t.onAccent : t.muted),
          ),
        ),
      ),
    );
  }
}
