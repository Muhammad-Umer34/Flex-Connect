import 'package:flutter/material.dart';
import '../../../models/faculty.dart';
import 'package:app/theme/tones.dart';

class FacultyAvatar extends StatelessWidget {
  const FacultyAvatar({
    super.key,
    required this.faculty,
    this.size = 48,
  });

  final Faculty faculty;
  final double size;

  static String _initials(String name) {
    const titles = {'dr.', 'dr', 'mr.', 'ms.', 'mrs.', 'prof.'};
    final initials = name
        .split(' ')
        .where((s) => s.isNotEmpty && !titles.contains(s.toLowerCase()))
        .map((s) => s[0])
        .take(2)
        .join()
        .toUpperCase();
    if (initials.isNotEmpty) return initials;
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  Widget _buildInitialsAvatar(Tones t) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: t.fill, shape: BoxShape.circle),
      child: Text(
        _initials(faculty.name),
        style: TextStyle(color: t.muted, fontWeight: FontWeight.w500, fontSize: size * 0.36),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    final imgUrl = faculty.imgUrl.trim();
    final hasImage = imgUrl.startsWith('http://') || imgUrl.startsWith('https://');
    if (!hasImage) return _buildInitialsAvatar(t);

    return ClipOval(
      child: Image.network(
        imgUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: faculty.name,
        // Initials stand in while the photo loads or if it fails.
        loadingBuilder: (context, child, progress) => progress == null ? child : _buildInitialsAvatar(t),
        errorBuilder: (context, error, stackTrace) => _buildInitialsAvatar(t),
      ),
    );
  }
}
