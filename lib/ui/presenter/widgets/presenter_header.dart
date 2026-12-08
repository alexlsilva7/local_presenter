import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../widgets/brand.dart';

class PresenterHeader extends StatelessWidget {
  const PresenterHeader({
    super.key,
    required this.projectionOpen,
    required this.projectionWarning,
    required this.onProjection,
    required this.onSettings,
    this.onLaserSettings,
    this.title,
    this.onEnd,
    this.onShortcuts,
    this.onRemote,
    this.showChoose = false,
    this.localActions = false,
    this.showReorder = true,
    this.starting = false,
    this.onChoose,
    this.onReorder,
    this.onShare,
  });

  final bool projectionOpen;
  final bool showChoose, localActions, showReorder, starting;
  final VoidCallback? onChoose, onReorder, onShare;
  final String? projectionWarning;
  final VoidCallback onProjection, onSettings;
  final VoidCallback? onLaserSettings;
  final String? title;
  final VoidCallback? onEnd, onShortcuts, onRemote;

  @override
  Widget build(BuildContext context) {
    final projectionLabel = projectionWarning != null
        ? 'Atenção na projeção'
        : projectionOpen
        ? 'Projeção ativa'
        : 'Projeção';
    final projectionIcon = projectionWarning != null
        ? Icons.warning_amber_rounded
        : projectionOpen
        ? Icons.cast_connected
        : Icons.cast;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dangerColor = AppColors.danger;
    final dangerBackground = dangerColor.withValues(alpha: .08);
    final dangerHover = dangerColor.withValues(alpha: .12);

    return Material(
      color: colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: theme.dividerColor, width: 1),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final compact =
                bounds.maxWidth < 650 ||
                MediaQuery.textScalerOf(context).scale(14) > 19;
            final showWordmark = !compact && bounds.maxWidth >= 900;

            final group1 = <Widget>[
              if (showChoose)
                IconButton(
                  tooltip: 'Trocar arquivo',
                  onPressed: onChoose,
                  icon: const Icon(Icons.swap_horiz),
                ),
              if (localActions) ...[
                if (showReorder)
                  IconButton(
                    tooltip: 'Reorganizar slides',
                    onPressed: onReorder,
                    icon: const Icon(Icons.format_line_spacing_outlined),
                  ),
                if (!compact && bounds.maxWidth >= 820)
                  Tooltip(
                    message: starting
                        ? 'Preparando o site…'
                        : 'Iniciar compartilhamento',
                    child: FilledButton.icon(
                      onPressed: onShare,
                      icon: starting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.wifi_tethering, size: 18),
                      label: Text(starting ? 'Preparando…' : 'Compartilhar'),
                    ),
                  )
                else
                  IconButton(
                    tooltip: starting
                        ? 'Preparando o site…'
                        : 'Iniciar compartilhamento',
                    onPressed: onShare,
                    icon: starting
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering),
                  ),
              ],
            ];

            final group2 = <Widget>[
              if (onRemote != null)
                IconButton(
                  tooltip: 'Controle pelo celular',
                  onPressed: onRemote,
                  icon: const Icon(Icons.phone_android),
                ),
              IconButton(
                onPressed: onProjection,
                tooltip: projectionLabel,
                color: projectionOpen && projectionWarning == null
                    ? colors.primary
                    : null,
                icon: Icon(projectionIcon),
              ),
            ];

            final group3 = <Widget>[
              if (onShortcuts != null)
                IconButton(
                  tooltip: 'Atalhos',
                  onPressed: onShortcuts,
                  icon: const Icon(Icons.help_outline),
                ),
              IconButton(
                onPressed: onSettings,
                tooltip: 'Configurações',
                icon: const Icon(Icons.settings_outlined),
              ),
            ];

            final group4 = <Widget>[
              if (onEnd != null)
                if (compact)
                  IconButton(
                    tooltip: 'Encerrar apresentação',
                    onPressed: onEnd,
                    style: IconButton.styleFrom(
                      foregroundColor: dangerColor,
                      backgroundColor: dangerBackground,
                      hoverColor: dangerHover,
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.stop_circle_outlined),
                  )
                else
                  Tooltip(
                    message: 'Encerrar apresentação',
                    child: TextButton.icon(
                      onPressed: onEnd,
                      style: TextButton.styleFrom(
                        foregroundColor: dangerColor,
                        backgroundColor: dangerBackground,
                        overlayColor: dangerHover,
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(
                        Icons.stop_circle_outlined,
                        size: 20,
                      ),
                      label: const Text('Encerrar'),
                    ),
                  ),
            ];

            final groups = [group1, group2, group3, group4]
                .where((g) => g.isNotEmpty)
                .toList();

            final actionWidgets = <Widget>[];
            for (var i = 0; i < groups.length; i++) {
              if (i > 0) {
                actionWidgets.add(const _HeaderDivider());
              }
              actionWidgets.addAll(groups[i]);
            }

            final actionsRow = Row(
              mainAxisSize: MainAxisSize.min,
              children: actionWidgets,
            );

            final actionsBlock = compact
                ? ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (bounds.maxWidth - 24 - 100).clamp(
                        0.0,
                        bounds.maxWidth,
                      ),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: actionsRow,
                    ),
                  )
                : actionsRow;

            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 12 : 20,
                vertical: 8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: title == null
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: Brand(),
                          )
                        : Row(
                            children: [
                              if (showWordmark) ...[
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 220,
                                  ),
                                  child: const Brand(),
                                ),
                                const _HeaderDivider(),
                              ] else ...[
                                const BrandSymbol(),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Tooltip(
                                  message: title!,
                                  excludeFromSemantics: true,
                                  child: Text(
                                    title!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 8),
                  actionsBlock,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HeaderDivider extends StatelessWidget {
  const _HeaderDivider();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 24,
    child: VerticalDivider(width: 16, thickness: 1),
  );
}
