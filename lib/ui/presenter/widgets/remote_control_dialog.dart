import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/ui/app_theme.dart';

/// Diálogo modal com o QR Code e instruções de segurança para
/// controle remoto da apresentação pelo smartphone do professor.
class RemoteControlDialog extends StatelessWidget {
  const RemoteControlDialog({
    super.key,
    required this.remoteUrl,
    this.onRegenerateToken,
    this.onDisableRemote,
  });

  /// URL completa de acesso com token seguro (?token=...).
  final String? remoteUrl;

  /// Callback acionado quando o usuário solicita um novo código seguro.
  final VoidCallback? onRegenerateToken;

  /// Callback acionado quando o usuário desativa o controle remoto.
  final VoidCallback? onDisableRemote;

  Future<void> _copyLink(BuildContext context, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Link copiado.'),
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warningColor = isDark ? AppColors.warningDark : AppColors.warning;
    final warningBg =
        isDark ? AppColors.warningDarkSurface : AppColors.warningSurface;
    final url = remoteUrl;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.smartphone_outlined, size: 24),
          SizedBox(width: 10),
          Text('Controle pelo celular'),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: url == null
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_off_outlined,
                        color: AppColors.warning,
                        size: 40,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Não foi possível iniciar o controle. Confira a rede.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Aviso discreto de privacidade
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: warningBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: warningColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.security_outlined,
                            size: 18,
                            color: warningColor,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Acesso exclusivo do professor. Evite exibir este QR no telão.',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.35,
                                fontWeight: FontWeight.w500,
                                color: warningColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // QR Code em card branco com borderRadius: 16 e padding: 16px
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: palette.border),
                        ),
                        child: QrImageView(
                          data: url,
                          size: 200,
                          backgroundColor: Colors.white,
                          semanticsLabel:
                              'QR Code para controle remoto da apresentação',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Link copiável
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? palette.darkSurface : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              url,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                                color: isDark ? palette.darkText : palette.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.copy_outlined, size: 18),
                            tooltip: 'Copiar link',
                            onPressed: () => _copyLink(context, url),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: () => _copyLink(context, url),
                        icon: const Icon(Icons.copy_outlined, size: 16),
                        label: const Text('Copiar link'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    const SizedBox(height: 14),
                    // Botão 'Gerar novo código'
                    OutlinedButton.icon(
                      onPressed: onRegenerateToken,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Gerar novo código'),
                    ),
                    const SizedBox(height: 8),
                    // Botão 'Desativar controle'
                    TextButton.icon(
                      onPressed: onDisableRemote != null
                          ? () {
                              onDisableRemote!();
                              Navigator.of(context).pop();
                            }
                          : null,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      icon: const Icon(Icons.phonelink_erase, size: 18),
                      label: const Text('Desativar controle'),
                    ),
                  ],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
