import 'package:flutter/material.dart';

import '../theme/tones.dart';

/// The title block at the top of every tab, so they all sit at the same height.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle = '', this.trailing});

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(color: t.ink, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.15),
                ),
                if (subtitle.isNotEmpty) Text(subtitle, style: TextStyle(color: t.muted, fontSize: 13)),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Round white icon button, the one style for header actions.
class CircleAction extends StatelessWidget {
  const CircleAction({super.key, required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: t.surface,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: 44,
            child: Icon(icon, size: 20, color: t.ink, semanticLabel: tooltip),
          ),
        ),
      ),
    );
  }
}
