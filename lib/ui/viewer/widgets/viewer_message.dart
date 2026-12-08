import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';

class ViewerMessage extends StatelessWidget {
  const ViewerMessage({
    super.key,
    required this.ended,
    required this.connected,
    this.hasAnyNotes = false,
    this.onExportMarkdown,
    this.onExportText,
  });

  final bool ended, connected, hasAnyNotes;
  final VoidCallback? onExportMarkdown, onExportText;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ended
                ? Icons.check_circle_outline
                : connected
                ? Icons.slideshow_outlined
                : Icons.wifi_outlined,
            size: 44,
            color: AppPalette.of(context).accent,
          ),
          const SizedBox(height: 16),
          Text(
            ended
                ? 'Até a próxima aula.'
                : connected
                ? 'Aguardando a apresentação'
                : 'Aguardando a conexão',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            ended
                ? 'O apresentador encerrou a sessão. Você já pode fechar esta página.'
                : connected
                ? 'Os slides aparecerão aqui quando a apresentação começar.'
                : 'Verifique se você está na mesma rede Wi-Fi do apresentador.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppPalette.of(context).darkText,
              fontSize: 16,
              height: 1.5,
            ),
          ),
          if (ended &&
              hasAnyNotes &&
              (onExportMarkdown != null || onExportText != null)) ...[
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                if (onExportMarkdown != null)
                  FilledButton.icon(
                    onPressed: onExportMarkdown,
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('Exportar minhas anotações (.md)'),
                  ),
                if (onExportText != null)
                  OutlinedButton.icon(
                    onPressed: onExportText,
                    icon: const Icon(Icons.notes_outlined, size: 18),
                    label: const Text('Exportar (.txt)'),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}
