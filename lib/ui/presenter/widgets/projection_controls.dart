import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/projection.dart';

class ProjectionControls extends StatelessWidget {
  const ProjectionControls({
    super.key,
    required this.monitors,
    required this.selectedId,
    required this.open,
    required this.busy,
    required this.warning,
    required this.onSelect,
    required this.onOpen,
    required this.onClose,
    required this.onRefresh,
  });

  final List<ProjectionMonitor> monitors;
  final String? selectedId, warning;
  final bool open, busy;
  final ValueChanged<String> onSelect;
  final VoidCallback onOpen, onClose, onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final destinations = monitors.where((monitor) => !monitor.isManager);
    final hasSelection = destinations.any(
      (monitor) => monitor.id == selectedId,
    );
    return AlertDialog(
      semanticLabel: 'Projeção',
      scrollable: true,
      title: Row(
        children: [
          const Expanded(child: Text('Projeção')),
          IconButton(
            onPressed: busy ? null : onRefresh,
            tooltip: 'Atualizar monitores',
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            tooltip: 'Fechar seletor',
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      content: SizedBox(
        width: 336,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (destinations.isEmpty)
              const Text(
                'Conecte outro monitor e escolha Estender no Windows (Win + P).',
              )
            else
              RadioGroup<String>(
                groupValue: selectedId,
                onChanged: (id) {
                  if (!busy && id != null && id != selectedId) onSelect(id);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final monitor in destinations)
                      _ProjectionMonitorTile(
                        monitor: monitor,
                        selected: monitor.id == selectedId,
                        enabled: !busy,
                      ),
                  ],
                ),
              ),
            if (warning case final message?) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(
                    color: theme.brightness == Brightness.dark
                        ? AppColors.warningDark
                        : AppColors.warning,
                  ),
                ),
              ),
            ],
            if (busy) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(
                semanticsLabel: 'Atualizando projeção',
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (open)
          OutlinedButton(
            onPressed: busy ? null : onClose,
            child: const Text('Desativar projeção'),
          )
        else
          FilledButton(
            onPressed: busy || !hasSelection ? null : onOpen,
            child: const Text('Ativar projeção'),
          ),
      ],
    );
  }
}

class _ProjectionMonitorTile extends StatelessWidget {
  const _ProjectionMonitorTile({
    required this.monitor,
    required this.selected,
    required this.enabled,
  });

  final ProjectionMonitor monitor;
  final bool selected, enabled;
  static const _windowsDisplayPrefix = r'\\.\DISPLAY';

  @override
  Widget build(BuildContext context) {
    final name = monitor.name;
    final displayName = name.startsWith(_windowsDisplayPrefix)
        ? 'Monitor ${name.substring(_windowsDisplayPrefix.length)}'
        : name;
    final resolution = monitor.resolution ?? monitor.bounds.size;
    return RadioListTile<String>(
      value: monitor.id,
      enabled: enabled,
      selected: selected,
      selectedTileColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(displayName),
      subtitle: Text(
        '${resolution.width.round()} × ${resolution.height.round()}',
      ),
    );
  }
}
