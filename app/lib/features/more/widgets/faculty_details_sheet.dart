import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/faculty.dart';
import '../../../models/faculty_review.dart';
import '../../../services/faculty_review_storage.dart';
import 'faculty_avatar.dart';
import 'faculty_review_form.dart';
import 'package:app/theme/tones.dart';

class FacultyDetailsSheet extends StatefulWidget {
  const FacultyDetailsSheet({
    super.key,
    required this.faculty,
    required this.reviews,
    required this.onReviewSubmitted,
  });

  final Faculty faculty;
  final List<FacultyReview> reviews;
  final ValueChanged<List<FacultyReview>> onReviewSubmitted;

  @override
  State<FacultyDetailsSheet> createState() => _FacultyDetailsSheetState();
}

class _FacultyDetailsSheetState extends State<FacultyDetailsSheet> {
  late List<FacultyReview> _localReviews;

  @override
  void initState() {
    super.initState();
    _localReviews = List.from(widget.reviews);
  }

  @override
  void didUpdateWidget(covariant FacultyDetailsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reviews != widget.reviews) {
      _localReviews = List.from(widget.reviews);
    }
  }

  void _toast(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _launch(Uri uri, {LaunchMode mode = LaunchMode.platformDefault, required String failure}) async {
    try {
      if (!await launchUrl(uri, mode: mode)) _toast(failure);
    } catch (_) {
      _toast(failure);
    }
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _formatDate(DateTime dt) => '${dt.day} ${_months[dt.month - 1]} ${dt.year}';

  void _showAddReviewDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return FacultyReviewFormDialog(
          faculty: widget.faculty,
          onSubmitReview: (review) async {
            final email = widget.faculty.email.trim();
            await FacultyReviewStorage.addReview(email, review);
            final updatedReviews = await FacultyReviewStorage.getReviews(email);
            setState(() => _localReviews = updatedReviews);
            widget.onReviewSubmitted(updatedReviews);
            _toast('Review posted');
          },
        );
      },
    );
  }

  Widget _stars(Tones t, double rating, double size) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          Icon(
            i < rating.round() ? Icons.star_rounded : Icons.star_outline_rounded,
            size: size,
            color: i < rating.round() ? t.warning : t.faint,
          ),
      ],
    );
  }

  Widget _infoRow(Tones t, {required String label, required String value, VoidCallback? onTap, IconData? trailing, String? tooltip}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            SizedBox(width: 92, child: Text(label, style: TextStyle(fontSize: 13, color: t.muted))),
            Expanded(
              child: Text(value.isNotEmpty ? value : '—', style: TextStyle(fontSize: 14, color: t.ink)),
            ),
            if (trailing != null) Icon(trailing, size: 16, color: t.faint, semanticLabel: tooltip),
          ],
        ),
      ),
    );
  }

  Widget _reviewsSection(Tones t) {
    final hasReviews = _localReviews.isNotEmpty;
    final avg = hasReviews ? _localReviews.map((r) => r.rating).reduce((a, b) => a + b) / _localReviews.length : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Reviews', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink))),
            TextButton.icon(
              onPressed: _showAddReviewDialog,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Write a review'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.well, borderRadius: BorderRadius.circular(22)),
          child: Row(
            children: [
              Text(
                hasReviews ? avg.toStringAsFixed(1) : '—',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1, color: t.ink),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _stars(t, avg, 18),
                    const SizedBox(height: 2),
                    Text(
                      hasReviews
                          ? 'From ${_localReviews.length} ${_localReviews.length == 1 ? 'student' : 'students'}'
                          : 'No reviews yet',
                      style: TextStyle(fontSize: 12, color: t.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        if (!hasReviews)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'Be the first to say what this teacher is like.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.muted),
            ),
          )
        else
          for (var i = 0; i < _localReviews.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _localReviews[i].userName,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: t.ink),
                        ),
                      ),
                      _stars(t, _localReviews[i].rating, 14),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(_localReviews[i].comment, style: TextStyle(fontSize: 14, color: t.ink, height: 1.5)),
                  const SizedBox(height: 4),
                  Text(_formatDate(_localReviews[i].timestamp), style: TextStyle(fontSize: 12, color: t.faint)),
                ],
              ),
            ),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    final f = widget.faculty;
    final hasExtension = f.extension.isNotEmpty && f.extension != '-';

    final actions = <Widget>[
      if (f.email.isNotEmpty)
        FilledButton.icon(
          onPressed: () => _launch(Uri(scheme: 'mailto', path: f.email), failure: 'No email app found on this phone.'),
          icon: const Icon(Icons.mail_outline_rounded, size: 18),
          label: const Text('Email'),
        ),
      if (f.profileUrl.isNotEmpty)
        OutlinedButton.icon(
          onPressed: () => _launch(Uri.parse(f.profileUrl), mode: LaunchMode.externalApplication, failure: "Couldn't open the profile."),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text('Profile'),
        ),
      if (f.linkedin.isNotEmpty)
        OutlinedButton.icon(
          onPressed: () => _launch(Uri.parse(f.linkedin), mode: LaunchMode.externalApplication, failure: "Couldn't open LinkedIn."),
          icon: const Icon(Icons.link_rounded, size: 18),
          label: const Text('LinkedIn'),
        ),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: FacultyAvatar(faculty: f, size: 80)),
            const SizedBox(height: 14),
            Text(
              f.name,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: t.ink),
            ),
            const SizedBox(height: 2),
            Text(f.designation, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: t.muted)),
            if (f.hecApproved) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_outlined, size: 15, color: t.success),
                  const SizedBox(width: 4),
                  Text('HEC approved supervisor', style: TextStyle(fontSize: 12, color: t.success)),
                ],
              ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: actions[i]),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(22),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _infoRow(t, label: 'Department', value: f.department),
                  Divider(height: 1, color: t.border),
                  _infoRow(t, label: 'Campus', value: f.campus),
                  Divider(height: 1, color: t.border),
                  _infoRow(
                    t,
                    label: 'Email',
                    value: f.email,
                    trailing: Icons.copy_rounded,
                    tooltip: 'Copy email',
                    onTap: f.email.isEmpty
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: f.email));
                            _toast('Email copied');
                          },
                  ),
                  if (hasExtension) ...[
                    Divider(height: 1, color: t.border),
                    _infoRow(t, label: 'Extension', value: f.extension),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 28),
            _reviewsSection(t),
          ],
        ),
      ),
    );
  }
}
