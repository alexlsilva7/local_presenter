import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/appearance_theme.dart';
import '../../widgets/brand.dart';

class AppearanceSettingsPanel extends StatefulWidget {
  const AppearanceSettingsPanel({
    super.key,
    required this.current,
    required this.onApply,
  });

  final AppearanceTheme current;
  final Future<void> Function(AppearanceTheme theme)? onApply;

  @override
  State<AppearanceSettingsPanel> createState() =>
      _AppearanceSettingsPanelState();
}

class _AppearanceSettingsPanelState extends State<AppearanceSettingsPanel>
    with AutomaticKeepAliveClientMixin {
  late AppearanceTheme _picked = widget.current;
  late AppearanceTheme _saved = widget.current;
  bool _saving = false;
  bool _failed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(AppearanceSettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current != oldWidget.current && !_saving) {
      _picked = widget.current;
      _saved = widget.current;
      _failed = false;
    }
  }

  Future<void> _apply(AppearanceTheme theme) async {
    if (_saving || widget.onApply == null) return;
    setState(() {
      _picked = theme;
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onApply!(theme);
      if (mounted) setState(() => _saved = theme);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildThemeCard({
    required BuildContext context,
    required AppearanceTheme theme,
    required bool isSelected,
    required ThemeData themeData,
  }) {
    final isApplyingThis = _saving && _picked == theme;
    return Material(
      color: isSelected
          ? themeData.colorScheme.primaryContainer.withAlpha(50)
          : themeData.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected
              ? themeData.colorScheme.primary
              : themeData.dividerColor,
          width: isSelected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap:
            _saving || widget.onApply == null || (_saved == theme && !_failed)
            ? null
            : () => _apply(theme),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              _ThemeSwatch(theme: theme),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  theme.label,
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 13,
                    color: isSelected
                        ? themeData.colorScheme.primary
                        : themeData.colorScheme.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 6),
                if (isApplyingThis)
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    Icons.check_circle,
                    size: 18,
                    color: themeData.colorScheme.primary,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final themeData = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'O tema vale para o painel, o telão e o navegador da turma.',
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final isTwoColumns = constraints.maxWidth >= 360;
            if (!isTwoColumns) {
              return Column(
                children: [
                  for (final theme in AppearanceTheme.values) ...[
                    _buildThemeCard(
                      context: context,
                      theme: theme,
                      isSelected: _picked == theme,
                      themeData: themeData,
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            }
            return Column(
              children: [
                for (var i = 0; i < AppearanceTheme.values.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildThemeCard(
                          context: context,
                          theme: AppearanceTheme.values[i],
                          isSelected: _picked == AppearanceTheme.values[i],
                          themeData: themeData,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: (i + 1 < AppearanceTheme.values.length)
                            ? _buildThemeCard(
                                context: context,
                                theme: AppearanceTheme.values[i + 1],
                                isSelected:
                                    _picked == AppearanceTheme.values[i + 1],
                                themeData: themeData,
                              )
                            : const SizedBox(),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
        if (_failed) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: themeData.colorScheme.errorContainer.withAlpha(80),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: themeData.colorScheme.error.withAlpha(120),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 18,
                    color: themeData.colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Não foi possível salvar o tema. Tente novamente.',
                      style: TextStyle(
                        color: themeData.colorScheme.error,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _saving || widget.onApply == null
                        ? null
                        : () => _apply(_picked),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: themeData.colorScheme.error,
                    ),
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text('Prévia do tema', style: themeData.textTheme.labelLarge),
        const SizedBox(height: 8),
        _ThemePreview(theme: _picked),
      ],
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.theme});

  final AppearanceTheme theme;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.forTheme(theme);
    final panelDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        for (final (label, dark) in [
          ('Painel', panelDark),
          ('Telão', true),
        ]) ...[
          if (label == 'Telão') const SizedBox(width: 8),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: dark ? palette.dark : palette.canvas,
                border: Border.all(
                  color: dark ? palette.darkBorder : palette.border,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Theme(
                data: appTheme(appearance: theme, dark: dark),
                child: Row(
                  children: [
                    const BrandSymbol(size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: dark ? Colors.white : palette.ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: dark ? palette.accent : palette.action,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Primário',
                        style: TextStyle(
                          color: dark ? palette.dark : Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.theme});

  final AppearanceTheme theme;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.forTheme(theme);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.dark,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final color in [
              palette.canvas,
              palette.action,
              palette.accent,
            ])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
