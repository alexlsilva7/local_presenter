import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/laser.dart';
import '../../widgets/laser_overlay.dart';

class LaserAppearancePicker extends StatelessWidget {
  const LaserAppearancePicker({
    super.key,
    required this.appearance,
    required this.onChanged,
  });

  final LaserAppearance appearance;
  final ValueChanged<LaserAppearance>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Prévia do laser em fundo claro e escuro',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 64,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final background in [
                    AppPalette.of(context).selection,
                    AppPalette.of(context).dark,
                  ])
                    Expanded(
                      child: ColoredBox(
                        color: background,
                        child: Center(
                          child: LaserMarker(appearance: appearance),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _LaserOption<LaserShape>(
          label: 'Formato',
          value: appearance.shape,
          onChanged: change == null
              ? null
              : (value) => change((
                  shape: value!,
                  color: appearance.color,
                  size: appearance.size,
                )),
          items: [
            for (final shape in LaserShape.values)
              DropdownMenuItem(
                value: shape,
                child: Row(
                  children: [
                    LaserShapeIcon(shape: shape, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _shapeLabel(shape),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _LaserOption<LaserColor>(
          label: 'Cor',
          value: appearance.color,
          onChanged: change == null
              ? null
              : (value) => change((
                  shape: appearance.shape,
                  color: value!,
                  size: appearance.size,
                )),
          items: [
            for (final color in LaserColor.values)
              DropdownMenuItem(
                value: color,
                child: Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(color.argb),
                        border: Border.all(color: AppPalette.of(context).muted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _colorLabel(color),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _LaserOption<LaserSize>(
          label: 'Tamanho',
          value: appearance.size,
          onChanged: change == null
              ? null
              : (value) => change((
                  shape: appearance.shape,
                  color: appearance.color,
                  size: value!,
                )),
          items: [
            for (final size in LaserSize.values)
              DropdownMenuItem(
                value: size,
                child: Text(switch (size) {
                  LaserSize.small => 'Pequeno',
                  LaserSize.normal => 'Médio',
                  LaserSize.large => 'Grande',
                }),
              ),
          ],
        ),
      ],
    );
  }
}

class _LaserOption<T> extends StatelessWidget {
  const _LaserOption({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.items,
  });

  final String label;
  final T value;
  final ValueChanged<T?>? onChanged;
  final List<DropdownMenuItem<T>> items;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(
      labelText: label,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      enabled: onChanged != null,
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton(
        value: value,
        isExpanded: true,
        items: items,
        onChanged: onChanged,
      ),
    ),
  );
}

String _shapeLabel(LaserShape shape) => switch (shape) {
  LaserShape.dot => 'Ponto',
  LaserShape.arrow => 'Seta',
  LaserShape.mouse => 'Mouse',
  LaserShape.hand => 'Mão',
  LaserShape.crosshair => 'Mira',
  LaserShape.pin => 'Marcador',
  LaserShape.spotlight => 'Holofote',
};

String _colorLabel(LaserColor color) => switch (color) {
  LaserColor.red => 'Vermelho',
  LaserColor.lime => 'Verde-lima',
  LaserColor.blue => 'Azul',
  LaserColor.yellow => 'Amarelo',
  LaserColor.pink => 'Rosa',
  LaserColor.white => 'Branco',
};
