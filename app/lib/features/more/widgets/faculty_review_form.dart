import 'package:flutter/material.dart';
import '../../../models/faculty.dart';
import '../../../models/faculty_review.dart';
import 'package:app/theme/tones.dart';

class FacultyReviewFormDialog extends StatefulWidget {
  const FacultyReviewFormDialog({
    super.key,
    required this.faculty,
    required this.onSubmitReview,
  });

  final Faculty faculty;
  final Future<void> Function(FacultyReview review) onSubmitReview;

  @override
  State<FacultyReviewFormDialog> createState() => _FacultyReviewFormDialogState();
}

class _FacultyReviewFormDialogState extends State<FacultyReviewFormDialog> {
  double selectedRating = 5.0;
  final nameController = TextEditingController();
  final commentController = TextEditingController();
  bool isSubmitting = false;
  String? _commentError;

  static const _ratingWords = ['Poor', 'Below average', 'Okay', 'Good', 'Excellent'];

  @override
  void dispose() {
    nameController.dispose();
    commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final comment = commentController.text.trim();
    if (comment.isEmpty) {
      setState(() => _commentError = 'Write a few words about this teacher.');
      return;
    }

    final name = nameController.text.trim().isNotEmpty ? nameController.text.trim() : 'Anonymous student';
    final review = FacultyReview(
      rating: selectedRating,
      comment: comment,
      userName: name,
      timestamp: DateTime.now(),
    );

    setState(() => isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      await widget.onSubmitReview(review);
      if (mounted) navigator.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => isSubmitting = false);
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't post your review. Check your connection and try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);

    return AlertDialog(
      title: Text('Review ${widget.faculty.name}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: t.ink)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: '$i of 5, ${_ratingWords[i - 1].toLowerCase()}',
                    onPressed: () => setState(() => selectedRating = i.toDouble()),
                    icon: Icon(
                      i <= selectedRating ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: i <= selectedRating ? t.warning : t.faint,
                      size: 34,
                    ),
                  ),
              ],
            ),
            Text(
              _ratingWords[selectedRating.round() - 1],
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: commentController,
              style: TextStyle(color: t.ink),
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_commentError != null) setState(() => _commentError = null);
              },
              decoration: InputDecoration(
                labelText: 'Your review',
                fillColor: t.well,
                hintText: 'How do they teach, mark and help outside class?',
                errorText: _commentError,
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameController,
              style: TextStyle(color: t.ink),
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Your name (optional)',
                fillColor: t.well,
                hintText: 'Leave blank to post anonymously',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: isSubmitting ? null : () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: t.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: isSubmitting ? null : _submit,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12)),
          child: isSubmitting
              ? SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: t.onAccent))
              : const Text('Post review'),
        ),
      ],
    );
  }
}
