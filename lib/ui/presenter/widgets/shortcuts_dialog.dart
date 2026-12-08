import 'package:flutter/material.dart';

import '../../../domain/entities/laser.dart';
import 'go_to_slide_dialog.dart';
import 'laser_settings_dialog.dart' show laserShortcutLabel;

class ShortcutsDialog extends StatelessWidget {
  const ShortcutsDialog({super.key, required this.laserShortcut});

  final LaserShortcut laserShortcut;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Atalhos'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _ShortcutRow('Próximo', '→ · Page Down · Espaço'),
            const _ShortcutRow('Anterior', '← · Page Up'),
            const _ShortcutRow(
              GoToSlideDialog.actionLabel,
              GoToSlideDialog.shortcutLabel,
            ),
            const _ShortcutRow('Tela preta', 'B'),
            const _ShortcutRow('Abrir ou fechar quadro branco', 'W'),
            const _ShortcutRow('Voltar ao cursor', 'V · Esc'),
            const _ShortcutRow(
              'Excluir marca selecionada',
              'Delete · Backspace',
            ),
            const _ShortcutRow('Mover marca com o cursor', 'Arrastar'),
            const _ShortcutRow('Editar texto com o cursor', 'Duplo clique'),
            const _ShortcutRow('Confirmar edição de texto', 'Enter'),
            const _ShortcutRow('Cancelar edição de texto', 'Esc'),
            const _ShortcutRow('Mostrar QR no painel', 'Q'),
            const _ShortcutRow('QR no canto do telão', 'Shift+Q'),
            _ShortcutRow('Laser', laserShortcutLabel(laserShortcut)),
            const _ShortcutRow('Holofote', 'S'),
            const _ShortcutRow('Cursor · Retângulo · Elipse', 'V · R · O'),
            const _ShortcutRow('Seta · Linha · Caneta', 'A · L · P'),
            const _ShortcutRow('Marca-texto', 'H'),
            const _ShortcutRow('Texto · Borracha', 'T · E'),
            const _ShortcutRow('Desfazer', 'Ctrl+Z'),
            const _ShortcutRow('Refazer', 'Ctrl+Shift+Z · Ctrl+Y'),
            const _ShortcutRow(
              'Colar imagem da área de transferência',
              'Ctrl+V',
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Fechar'),
      ),
    ],
  );
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow(this.label, this.keys);
  final String label, keys;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(label),
        Text(keys, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
