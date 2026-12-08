import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/ui/app_theme.dart';
import '../../widgets/brand.dart';

class ProjectionInvitation extends StatelessWidget {
  const ProjectionInvitation({
    super.key,
    required this.url,
    this.fullscreen = false,
  });

  final String url;
  final bool fullscreen;

  @override
  Widget build(BuildContext context) => fullscreen
      ? _FullscreenProjectionInvitation(url: url)
      : _CornerProjectionInvitation(url: url);
}

class _CornerProjectionInvitation extends StatelessWidget {
  const _CornerProjectionInvitation({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final size = (bounds.biggest.shortestSide * .24).clamp(0.0, 220.0);
      return SafeArea(
        minimum: EdgeInsets.all(size * .1),
        child: Align(
          alignment: Alignment.bottomRight,
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            child: ColoredBox(
              color: Colors.white,
              child: SizedBox(
                width: size,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (size >= 144)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                        child: const Brand(size: 20),
                      ),
                    QrImageView(
                      data: url,
                      size: size,
                      padding: EdgeInsets.all(size * .13),
                      backgroundColor: Colors.white,
                      semanticsLabel: 'QR Code para abrir $url',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _FullscreenProjectionInvitation extends StatelessWidget {
  const _FullscreenProjectionInvitation({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Theme(
      data: appTheme(dark: true, appearance: palette.appearance),
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final darkPalette = AppPalette.of(context);
          return ColoredBox(
            color: theme.scaffoldBackgroundColor,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final wide =
                      bounds.maxWidth >= 760 &&
                      bounds.maxHeight >= 420 &&
                      bounds.maxWidth / bounds.maxHeight >= 1.2;
                  final scale = (bounds.biggest.shortestSide / 720).clamp(
                    0.85,
                    2.0,
                  );
                  final addressBox = Container(
                    decoration: BoxDecoration(
                      color: darkPalette.darkSurface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: darkPalette.darkBorder,
                        width: 1.5,
                      ),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: (24 * scale).clamp(16.0, 36.0),
                      vertical: (14 * scale).clamp(10.0, 22.0),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: wide ? Alignment.centerLeft : Alignment.center,
                      child: Text(
                        Uri.parse(url).authority,
                        style: TextStyle(
                          fontSize: (38 * scale).clamp(26.0, 62.0),
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: darkPalette.accent,
                        ),
                      ),
                    ),
                  );
                  final qr = LayoutBuilder(
                    builder: (context, qrBounds) {
                      final size = qrBounds.biggest.shortestSide;
                      return Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            (16 * scale).clamp(12.0, 28.0),
                          ),
                          child: QrImageView(
                            data: url,
                            size: size,
                            padding: EdgeInsets.all(size * .13),
                            backgroundColor: Colors.white,
                            semanticsLabel: 'QR Code para abrir $url',
                          ),
                        ),
                      );
                    },
                  );
                  if (!wide) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Brand(size: (26 * scale).clamp(22.0, 32.0)),
                          const SizedBox(height: 12),
                          Text(
                            'Acompanhe a apresentação',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Na mesma rede local, aponte a câmera do celular para o QR Code.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.9,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Expanded(child: qr),
                          const SizedBox(height: 12),
                          addressBox,
                        ],
                      ),
                    );
                  }
                  final gutter = (bounds.maxWidth * .05).clamp(24.0, 56.0);
                  return Padding(
                    padding: EdgeInsets.all(gutter),
                    child: Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Brand(size: (34 * scale).clamp(28.0, 56.0)),
                                SizedBox(
                                  height: (28 * scale).clamp(20.0, 48.0),
                                ),
                                Text(
                                  'Acompanhe a apresentação',
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    fontSize: (46 * scale).clamp(34.0, 72.0),
                                    fontWeight: FontWeight.w700,
                                    height: 1.1,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                SizedBox(
                                  height: (18 * scale).clamp(14.0, 32.0),
                                ),
                                Text(
                                  'Na mesma rede local, aponte a câmera do celular para o QR Code.',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: (21 * scale).clamp(16.0, 32.0),
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.9),
                                    height: 1.35,
                                  ),
                                ),
                                SizedBox(
                                  height: (26 * scale).clamp(18.0, 38.0),
                                ),
                                Text(
                                  'Ou digite no navegador',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: (16 * scale).clamp(13.0, 24.0),
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                SizedBox(
                                  height: (12 * scale).clamp(8.0, 18.0),
                                ),
                                addressBox,
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: gutter),
                        Expanded(child: qr),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
