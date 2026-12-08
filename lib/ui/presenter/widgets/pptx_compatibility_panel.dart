import 'package:flutter/material.dart';

import '../../../domain/entities/pptx_import.dart';

class PptxCompatibilityPanel extends StatelessWidget {
  const PptxCompatibilityPanel({
    super.key,
    required this.issues,
    required this.onStatic,
    required this.onCancel,
  });
  final List<PptxCompatibilityIssue> issues;
  final VoidCallback onStatic, onCancel;
  @override
  Widget build(BuildContext context) => MaterialBanner(
    leading: const Icon(Icons.info_outline),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 160),
      child: SingleChildScrollView(
        child: Text(
          'Alguns efeitos ainda não são suportados. Você pode abrir uma versão estática, sem etapas de animação.\n'
          '${issues.map((issue) => issue.toString()).toSet().join('\n')}',
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: onCancel, child: const Text('Cancelar')),
      FilledButton(
        onPressed: onStatic,
        child: const Text('Abrir versão estática'),
      ),
    ],
  );
}
