import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/projection.dart';
import 'presenter_invitation.dart';

class SharingPanel extends StatelessWidget {
  const SharingPanel({
    super.key,
    required this.url,
    required this.title,
    required this.connections,
    required this.onBack,
    required this.onNetwork,
    this.onOpenWindow,
    this.onProjectionInvitation,
    this.projectionInvitationVisible = false,
    this.projectionInvitationMode = ProjectionInvitationMode.off,
    this.onProjectionInvitationMode,
    this.projectionOpen = false,
  });

  final String? url;
  final String title;
  final int connections;
  final VoidCallback onBack, onNetwork;
  final VoidCallback? onOpenWindow;
  final VoidCallback? onProjectionInvitation;
  final bool projectionInvitationVisible;
  final ProjectionInvitationMode projectionInvitationMode;
  final ValueChanged<ProjectionInvitationMode>? onProjectionInvitationMode;
  final bool projectionOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= 860;
      final introduction = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty) ...[
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppPalette.of(context).muted),
            ),
            const SizedBox(height: 8),
          ],
          Semantics(
            header: true,
            child: Text(
              'Acompanhe a apresentação',
              style: TextStyle(
                fontSize: wide ? 44 : 30,
                height: 1.15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Na mesma rede local, aponte a câmera do celular para o QR Code.',
            style: TextStyle(
              fontSize: 18,
              height: 1.45,
              color: AppPalette.of(context).muted,
            ),
          ),
        ],
      );
      final code = _SharingCode(url: url, onNetwork: onNetwork);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(wide ? 32 : 16, 16, wide ? 32 : 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    TextButton.icon(
                      autofocus: true,
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Voltar à apresentação'),
                    ),
                    Text(
                      connections == 1
                          ? '1 conexão ativa'
                          : '$connections conexões ativas',
                    ),
                    if (onOpenWindow != null && !projectionOpen)
                      OutlinedButton.icon(
                        onPressed: onOpenWindow,
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Abrir QR em outra janela'),
                      ),
                    if (onProjectionInvitationMode != null) ...[
                      OutlinedButton.icon(
                        onPressed: () => onProjectionInvitationMode!(
                          projectionInvitationMode ==
                                  ProjectionInvitationMode.fullscreen
                              ? ProjectionInvitationMode.off
                              : ProjectionInvitationMode.fullscreen,
                        ),
                        icon: Icon(
                          projectionInvitationMode ==
                                  ProjectionInvitationMode.fullscreen
                              ? Icons.fullscreen_exit
                              : Icons.fullscreen,
                        ),
                        label: Text(
                          projectionInvitationMode ==
                                  ProjectionInvitationMode.fullscreen
                              ? 'Ocultar QR em tela cheia'
                              : 'QR em tela cheia no telão',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => onProjectionInvitationMode!(
                          projectionInvitationMode ==
                                  ProjectionInvitationMode.corner
                              ? ProjectionInvitationMode.off
                              : ProjectionInvitationMode.corner,
                        ),
                        icon: const Icon(Icons.cast),
                        label: Text(
                          projectionInvitationMode ==
                                  ProjectionInvitationMode.corner
                              ? 'Ocultar QR do canto'
                              : 'QR no canto do telão',
                        ),
                      ),
                    ] else if (onProjectionInvitation != null)
                      OutlinedButton.icon(
                        onPressed: onProjectionInvitation,
                        icon: const Icon(Icons.cast),
                        label: Text(
                          projectionInvitationVisible
                              ? 'Ocultar QR do telão'
                              : 'Mostrar QR no telão',
                        ),
                      ),
                    if (onOpenWindow != null && projectionOpen)
                      TextButton.icon(
                        onPressed: onOpenWindow,
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('Abrir em janela separada'),
                      ),
                  ],
                ),
                SizedBox(height: wide ? 32 : 12),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: introduction),
                      const SizedBox(width: 36),
                      Expanded(child: code),
                    ],
                  )
                else ...[
                  introduction,
                  const SizedBox(height: 16),
                  Align(alignment: Alignment.center, child: code),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _SharingCode extends StatelessWidget {
  const _SharingCode({required this.url, required this.onNetwork});

  final String? url;
  final VoidCallback onNetwork;

  @override
  Widget build(BuildContext context) {
    final address = url;
    return Container(
      constraints: const BoxConstraints(maxWidth: 500),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: AppPalette.of(context).border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (address != null) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 332),
              child: QrImageView(
                data: address,
                size: 332,
                padding: const EdgeInsets.all(44),
                backgroundColor: Colors.white,
                semanticsLabel: 'QR Code para abrir $address',
              ),
            ),
            const Text('Ou abra este endereço no navegador'),
            const SizedBox(height: 8),
            SelectableText(
              address,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                color: AppPalette.of(context).action,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => copySharingAddress(context, address),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copiar endereço'),
            ),
          ] else ...[
            Icon(
              Icons.wifi_off,
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.warningDark
                  : AppColors.warning,
              size: 32,
            ),
            const SizedBox(height: 16),
            const Text(
              'Conecte este computador à rede para gerar o QR Code.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onNetwork,
              icon: const Icon(Icons.wifi),
              label: const Text('Ver redes'),
            ),
          ],
        ],
      ),
    );
  }
}
