import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';

enum _NotesExportFormat { markdown, text }

class ViewerNotesPanel extends StatefulWidget {
  const ViewerNotesPanel({
    super.key,
    required this.slideNumber,
    required this.slideTitle,
    required this.note,
    required this.onChanged,
    required this.onExportMarkdown,
    required this.onExportText,
    required this.onClose,
    this.hasAnyNotes = false,
  });

  final int slideNumber;
  final String slideTitle;
  final String note;
  final ValueChanged<String> onChanged;
  final VoidCallback onExportMarkdown;
  final VoidCallback onExportText;
  final VoidCallback onClose;
  final bool hasAnyNotes;

  @override
  State<ViewerNotesPanel> createState() => _ViewerNotesPanelState();
}

class _ViewerNotesPanelState extends State<ViewerNotesPanel> {
  late final TextEditingController _controller;
  late bool _hasLocalText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.note);
    _hasLocalText = widget.note.trim().isNotEmpty;
  }

  @override
  void didUpdateWidget(ViewerNotesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final slideChanged = widget.slideNumber != oldWidget.slideNumber;
    if (slideChanged) {
      _controller.value = TextEditingValue(
        text: widget.note,
        selection: TextSelection.collapsed(offset: widget.note.length),
      );
      _hasLocalText = widget.note.trim().isNotEmpty;
    } else if (widget.note != _controller.text) {
      final selection = _controller.selection;
      final offset = selection.isValid
          ? selection.extentOffset.clamp(0, widget.note.length)
          : widget.note.length;
      _controller.value = TextEditingValue(
        text: widget.note,
        selection: TextSelection.collapsed(offset: offset),
      );
      _hasLocalText = widget.note.trim().isNotEmpty;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? palette.darkBorder : palette.border;
    final canExport =
        widget.hasAnyNotes || widget.note.trim().isNotEmpty || _hasLocalText;
    final trimmedTitle = widget.slideTitle.trim();
    final fieldSemanticsLabel = trimmedTitle.isNotEmpty
        ? 'Anotações do slide ${widget.slideNumber}: $trimmedTitle'
        : 'Anotações do slide ${widget.slideNumber}';

    return Semantics(
      container: true,
      label: 'Painel de anotações do slide ${widget.slideNumber}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isDark ? palette.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
          boxShadow: isDark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 10,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.edit_note_outlined,
                    size: 20,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Tooltip(
                      message: trimmedTitle.isNotEmpty
                          ? '$trimmedTitle · Salvo neste navegador'
                          : 'Salvo neste navegador',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Minhas anotações · Slide ${widget.slideNumber}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                          Text(
                            'Salvo neste navegador',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    enabled: canExport,
                    label: 'Exportar anotações',
                    child: PopupMenuButton<_NotesExportFormat>(
                      enabled: canExport,
                      tooltip: canExport
                          ? 'Exportar anotações'
                          : 'Escreva alguma anotação para exportar',
                      icon: Icon(
                        Icons.download_outlined,
                        size: 20,
                        color: canExport
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant.withValues(alpha: 0.45),
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(38, 38),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onSelected: (format) {
                        switch (format) {
                          case _NotesExportFormat.markdown:
                            widget.onExportMarkdown();
                          case _NotesExportFormat.text:
                            widget.onExportText();
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: _NotesExportFormat.markdown,
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.description_outlined, size: 18),
                            title: Text('Exportar como Markdown (.md)'),
                          ),
                        ),
                        PopupMenuItem(
                          value: _NotesExportFormat.text,
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.notes_outlined, size: 18),
                            title: Text('Exportar como texto (.txt)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Recolher anotações',
                    child: IconButton(
                      onPressed: widget.onClose,
                      tooltip: 'Recolher anotações',
                      icon: const Icon(Icons.keyboard_arrow_down, size: 22),
                      style: IconButton.styleFrom(
                        minimumSize: const Size(38, 38),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Semantics(
                label: fieldSemanticsLabel,
                textField: true,
                child: TextField(
                  controller: _controller,
                  minLines: 2,
                  maxLines: 4,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
                  onChanged: (value) {
                    final hasText = value.trim().isNotEmpty;
                    if (hasText != _hasLocalText) {
                      setState(() => _hasLocalText = hasText);
                    }
                    widget.onChanged(value);
                  },
                  decoration: InputDecoration(
                    hintText: 'Escreva lembretes ou dúvidas sobre este slide…',
                    hintStyle: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                    filled: true,
                    fillColor: isDark
                        ? palette.dark.withValues(alpha: 0.72)
                        : palette.canvas,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: scheme.primary, width: 1.5),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
