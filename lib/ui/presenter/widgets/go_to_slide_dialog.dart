import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class GoToSlideDialog extends StatefulWidget {
  const GoToSlideDialog({super.key, required this.slideCount});

  static const shortcut = SingleActivator(
    LogicalKeyboardKey.keyG,
    control: true,
    includeRepeats: false,
  );
  static const shortcutLabel = 'Ctrl+G';
  static const actionLabel = 'Ir para um slide';

  final int slideCount;

  @override
  State<GoToSlideDialog> createState() => _GoToSlideDialogState();
}

class _GoToSlideDialogState extends State<GoToSlideDialog> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _focus = FocusNode();

  int? _parse(String? value) => int.tryParse(value?.trim() ?? '', radix: 10);

  String? _validate(String? value) {
    final number = _parse(value);
    if (number == null || number < 1 || number > widget.slideCount) {
      return 'Informe um número de 1 a ${widget.slideCount}.';
    }
    return null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) {
      _focus.requestFocus();
      return;
    }
    Navigator.pop(context, _parse(_number.text)! - 1);
  }

  @override
  void dispose() {
    _focus.dispose();
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(GoToSlideDialog.actionLabel),
    scrollable: true,
    content: SizedBox(
      width: 280,
      child: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: TextFormField(
          controller: _number,
          focusNode: _focus,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.go,
          decoration: InputDecoration(
            labelText: 'Número do slide',
            helperText: 'De 1 a ${widget.slideCount}',
            errorMaxLines: 2,
          ),
          validator: _validate,
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Ir para o slide')),
    ],
  );
}
