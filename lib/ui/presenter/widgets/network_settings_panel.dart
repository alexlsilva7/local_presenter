import 'package:flutter/material.dart';

import '../../../domain/entities/presentation.dart';
import 'presenter_invitation.dart';

class NetworkSettingsPanel extends StatefulWidget {
  const NetworkSettingsPanel({
    super.key,
    required this.addresses,
    required this.address,
    required this.url,
    required this.running,
    required this.refreshResult,
    required this.onSelect,
    required this.onRefresh,
    required this.onStop,
  });
  final List<NetworkAddress> addresses;
  final String? address, url;
  final String? Function() refreshResult;
  final bool running;
  final ValueChanged<String> onSelect;
  final Future<void> Function() onRefresh;
  final VoidCallback onStop;

  @override
  State<NetworkSettingsPanel> createState() => _NetworkSettingsPanelState();
}

class _NetworkSettingsPanelState extends State<NetworkSettingsPanel> {
  bool _refreshing = false;
  String? _feedback;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _feedback = null;
    });
    try {
      await widget.onRefresh();
      if (mounted) {
        setState(() {
          _feedback = widget.refreshResult() ?? 'Redes atualizadas.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _feedback =
              'Não foi possível atualizar as redes. Tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = widget.url;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rede e compartilhamento',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Selecione a mesma rede Wi-Fi ou Ethernet usada pela turma.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _refreshing ? null : _refresh,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: const Size(0, 36),
              ),
              icon: _refreshing
                  ? const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 16),
              label: Text(
                _refreshing ? 'Atualizando…' : 'Atualizar redes',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        if (_feedback != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _feedback!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: _feedback!.contains('Não foi possível')
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (widget.addresses.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Nenhuma rede local encontrada. Conecte-se e atualize a lista.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          RadioGroup<String>(
            groupValue: widget.address,
            onChanged: (value) {
              if (value != null) widget.onSelect(value);
            },
            child: Column(
              children: [
                for (final item in widget.addresses)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Material(
                      color: widget.address == item.address
                          ? theme.colorScheme.primaryContainer.withAlpha(50)
                          : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: widget.address == item.address
                              ? theme.colorScheme.primary.withAlpha(120)
                              : theme.dividerColor.withAlpha(80),
                          width: widget.address == item.address ? 1.5 : 1,
                        ),
                      ),
                      child: RadioListTile<String>(
                        value: item.address,
                        selected: widget.address == item.address,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 0,
                        ),
                        visualDensity: VisualDensity.compact,
                        title: Text(
                          item.name,
                          style: TextStyle(
                            fontWeight: widget.address == item.address
                                ? FontWeight.w600
                                : FontWeight.normal,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          item.address,
                          style: TextStyle(
                            fontSize: 12,
                            color: widget.address == item.address
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (url != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withAlpha(80),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.dividerColor.withAlpha(120)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Endereço para a turma',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        url,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => copySharingAddress(context, url),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.copy_outlined, size: 15),
                  label: const Text(
                    'Copiar endereço',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (widget.running) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
                side: BorderSide(
                  color: theme.colorScheme.error.withAlpha(120),
                ),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: widget.onStop,
              icon: const Icon(Icons.stop_circle_outlined, size: 18),
              label: const Text(
                'Parar compartilhamento',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 6),
          visualDensity: VisualDensity.compact,
          title: Text(
            'Problemas de conexão?',
            style: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
          ),
          children: [
            Text(
              'Permita o Apresentaqui no Firewall do Windows para redes privadas. Redes de convidados podem isolar os dispositivos.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
