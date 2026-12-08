import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';

class ViewerConnectionNotice extends StatelessWidget {
  const ViewerConnectionNotice({
    required this.message,
    required this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.only(left: 12, right: 4),
    decoration: BoxDecoration(
      color: AppColors.warningDarkSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: const TextStyle(color: AppColors.warningDark),
            ),
          ),
        ),
        IconButton(
          onPressed: onRetry,
          tooltip: 'Tentar novamente',
          icon: const Icon(Icons.refresh, color: AppColors.warningDark),
        ),
      ],
    ),
  );
}
