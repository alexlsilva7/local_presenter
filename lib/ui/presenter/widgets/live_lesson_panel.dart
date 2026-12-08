import 'package:flutter/material.dart';

import '../../widgets/brand.dart';

class LessonAudienceStatus extends StatelessWidget {
  const LessonAudienceStatus({
    super.key,
    required this.sharing,
    required this.connections,
  });

  final bool sharing;
  final int connections;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      liveRegion: sharing,
      child: StatusBadge(
        !sharing
            ? 'Local'
            : connections == 1
            ? 'Ao vivo · 1 conectado'
            : 'Ao vivo · $connections conectados',
        dark: dark,
      ),
    );
  }
}
