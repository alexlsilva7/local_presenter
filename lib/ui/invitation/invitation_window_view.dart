import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/ui/app_palette.dart';
import '../widgets/brand.dart';

class InvitationWindowView extends StatelessWidget {
  const InvitationWindowView({
    super.key,
    required this.address,
    required this.onNextMonitor,
    required this.onClose,
  });

  final ValueListenable<String?> address;
  final AsyncCallback onNextMonitor;
  final VoidCallback onClose;

  Future<void> _nextMonitor(BuildContext context) async {
    try {
      await onNextMonitor();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível trocar ou salvar o monitor.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(
        LogicalKeyboardKey.space,
        includeRepeats: false,
      ): () => _nextMonitor(context),
      const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false):
          onClose,
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: address,
          builder: (context, url, _) {
            if (url == null) return const SizedBox.expand();
            return SafeArea(child: _ProjectedInvitation(url: url));
          },
        ),
      ),
    ),
  );
}

class _ProjectedInvitation extends StatelessWidget {
  const _ProjectedInvitation({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide =
          bounds.maxWidth >= 760 &&
          bounds.maxHeight >= 420 &&
          bounds.maxWidth / bounds.maxHeight >= 1.2;
      final scale = (bounds.biggest.shortestSide / 720).clamp(0.85, 2.0);
      final theme = Theme.of(context);
      final palette = AppPalette.of(context);

      final help = Opacity(
        opacity: 0.65,
        child: Text(
          'Espaço troca de monitor · Esc fecha',
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: (13 * scale).clamp(11.0, 15.0),
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: wide ? TextAlign.left : TextAlign.center,
        ),
      );

      final addressBox = Container(
        decoration: BoxDecoration(
          color: palette.darkSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: palette.darkBorder,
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
              color: palette.accent,
            ),
          ),
        ),
      );

      final qr = LayoutBuilder(
        builder: (context, bounds) {
          final size = bounds.biggest.shortestSide;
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
              Expanded(child: qr),
              const SizedBox(height: 12),
              addressBox,
              const SizedBox(height: 12),
              help,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, space) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: space.maxHeight),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Brand(size: (34 * scale).clamp(28.0, 56.0)),
                              SizedBox(height: (28 * scale).clamp(20.0, 48.0)),
                              Text(
                                'Acompanhe a apresentação',
                                style: theme.textTheme.displaySmall?.copyWith(
                                  fontSize: (46 * scale).clamp(34.0, 72.0),
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              SizedBox(height: (18 * scale).clamp(14.0, 32.0)),
                              Text(
                                'Entre na mesma rede do apresentador.\nEscaneie o QR Code com a câmera.',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontSize: (21 * scale).clamp(16.0, 32.0),
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.9,
                                  ),
                                  height: 1.35,
                                ),
                              ),
                              SizedBox(height: (26 * scale).clamp(18.0, 38.0)),
                              Text(
                                'Ou digite no navegador',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: (16 * scale).clamp(13.0, 24.0),
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              SizedBox(height: (12 * scale).clamp(8.0, 18.0)),
                              addressBox,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: (16 * scale).clamp(12.0, 24.0)),
                  help,
                ],
              ),
            ),
            SizedBox(width: gutter),
            Expanded(child: qr),
          ],
        ),
      );
    },
  );
}
