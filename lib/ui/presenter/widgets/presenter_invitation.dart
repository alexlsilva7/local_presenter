import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../domain/entities/projection.dart';

Future<void> copySharingAddress(BuildContext context, String address) async {
  await Clipboard.setData(ClipboardData(text: address));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Endereço copiado.')));
}

class PresenterInvitation extends StatefulWidget {
  const PresenterInvitation({
    super.key,
    required this.url,
    required this.menu,
    this.onOpenWindow,
    this.onProjectionInvitation,
    this.projectionInvitationVisible = false,
    this.projectionInvitationMode = ProjectionInvitationMode.off,
    this.onProjectionInvitationMode,
    this.projectionOpen = false,
  });

  final String? url;
  final MenuController menu;
  final VoidCallback? onOpenWindow;
  final VoidCallback? onProjectionInvitation;
  final bool projectionInvitationVisible;
  final ProjectionInvitationMode projectionInvitationMode;
  final ValueChanged<ProjectionInvitationMode>? onProjectionInvitationMode;
  final bool projectionOpen;

  @override
  State<PresenterInvitation> createState() => _PresenterInvitationState();
}

class _PresenterInvitationState extends State<PresenterInvitation> {
  final _qrFocus = FocusNode();

  @override
  void dispose() {
    _qrFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.url;
    if (url == null) return const Text('Endereço indisponível');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Tooltip(
            message: 'Copiar endereço ($url)',
            child: OutlinedButton.icon(
              onPressed: () => copySharingAddress(context, url),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: Text(
                Uri.parse(url).authority,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        MenuAnchor(
          controller: widget.menu,
          childFocusNode: _qrFocus,
          onOpen: _qrFocus.requestFocus,
          menuChildren: [
            Center(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox.square(
                  dimension: 176,
                  child: QrImageView(
                    data: url,
                    padding: const EdgeInsets.all(16),
                    backgroundColor: Colors.white,
                    semanticsLabel: 'QR Code para abrir $url',
                  ),
                ),
              ),
            ),
            if (widget.onOpenWindow != null && !widget.projectionOpen)
              MenuItemButton(
                onPressed: widget.onOpenWindow,
                leadingIcon: const Icon(Icons.open_in_new),
                child: const Text('Abrir QR em outra janela'),
              ),
            if (widget.onProjectionInvitationMode != null) ...[
              MenuItemButton(
                onPressed: () => widget.onProjectionInvitationMode!(
                  widget.projectionInvitationMode ==
                          ProjectionInvitationMode.fullscreen
                      ? ProjectionInvitationMode.off
                      : ProjectionInvitationMode.fullscreen,
                ),
                leadingIcon: Icon(
                  widget.projectionInvitationMode ==
                          ProjectionInvitationMode.fullscreen
                      ? Icons.fullscreen_exit
                      : Icons.fullscreen,
                ),
                child: Text(
                  widget.projectionInvitationMode ==
                          ProjectionInvitationMode.fullscreen
                      ? 'Ocultar QR em tela cheia'
                      : 'QR em tela cheia no telão',
                ),
              ),
              MenuItemButton(
                onPressed: () => widget.onProjectionInvitationMode!(
                  widget.projectionInvitationMode ==
                          ProjectionInvitationMode.corner
                      ? ProjectionInvitationMode.off
                      : ProjectionInvitationMode.corner,
                ),
                leadingIcon: const Icon(Icons.cast),
                child: Text(
                  widget.projectionInvitationMode ==
                          ProjectionInvitationMode.corner
                      ? 'Ocultar QR do canto'
                      : 'QR no canto do telão (Shift+Q)',
                ),
              ),
            ] else if (widget.onProjectionInvitation != null)
              MenuItemButton(
                onPressed: widget.onProjectionInvitation,
                leadingIcon: const Icon(Icons.cast),
                child: Text(
                  widget.projectionInvitationVisible
                      ? 'Ocultar QR do telão'
                      : 'Mostrar QR no telão',
                ),
              ),
            if (widget.onOpenWindow != null && widget.projectionOpen) ...[
              const Divider(height: 1),
              MenuItemButton(
                onPressed: widget.onOpenWindow,
                leadingIcon: const Icon(Icons.open_in_new),
                child: const Text('Abrir em janela separada'),
              ),
            ],
          ],
          builder: (context, controller, child) => Semantics(
            expanded: controller.isOpen,
            child: IconButton.outlined(
              focusNode: _qrFocus,
              tooltip: 'Mostrar QR no painel (Q)',
              style: IconButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.qr_code_2),
              onPressed: () {
                if (controller.isOpen) {
                  controller.close();
                } else {
                  controller.open();
                }
              },
            ),
          ),
        ),
      ],
    );
  }
}
