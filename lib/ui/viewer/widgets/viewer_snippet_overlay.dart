import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/entities/classroom_tools.dart';

/// Compact button that opens the lesson snippet mural and shows an unread badge.
class ViewerMuralButton extends StatelessWidget {
  const ViewerMuralButton({
    super.key,
    required this.unreadCount,
    required this.onPressed,
    this.compact = false,
  });

  final int unreadCount;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.94),
      elevation: compact ? 3 : 0,
      shape: StadiumBorder(
        side: BorderSide(
          color: unreadCount > 0
              ? scheme.primary.withValues(alpha: 0.7)
              : scheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 7 : 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.campaign_outlined,
                size: 18,
                color: unreadCount > 0 ? scheme.primary : scheme.onSurface,
              ),
              const SizedBox(width: 6),
              Text(
                'Mural',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              if (unreadCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Discrete floating notification card for a newly shared snippet or link.
class ViewerSnippetToast extends StatefulWidget {
  const ViewerSnippetToast({
    super.key,
    required this.snippet,
    required this.onDismiss,
    this.onOpenUrl,
  });

  final SharedSnippet snippet;
  final VoidCallback onDismiss;
  final ValueChanged<String>? onOpenUrl;

  @override
  State<ViewerSnippetToast> createState() => _ViewerSnippetToastState();
}

class _ViewerSnippetToastState extends State<ViewerSnippetToast> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void didUpdateWidget(ViewerSnippetToast oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snippet.id != widget.snippet.id) {
      _copiedTimer?.cancel();
      _copied = false;
    }
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyContent() async {
    await Clipboard.setData(ClipboardData(text: widget.snippet.content));
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snippet = widget.snippet;
    final url = snippet.url;

    return TweenAnimationBuilder<double>(
      key: ValueKey(snippet.id),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, -10 * (1 - value)),
          child: child,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Material(
          color: scheme.surfaceContainerHigh,
          elevation: 8,
          shadowColor: Colors.black.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: scheme.primary.withValues(alpha: 0.45)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        snippet.isLink
                            ? Icons.link_rounded
                            : Icons.notes_rounded,
                        size: 20,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            snippet.isLink
                                ? 'Link enviado pelo professor'
                                : 'Trecho enviado pelo professor',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            snippet.content,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.35,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: widget.onDismiss,
                      tooltip: 'Dispensar',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: 30, right: 6),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _SnippetActionChip(
                        icon: _copied
                            ? Icons.check_rounded
                            : Icons.copy_rounded,
                        label: _copied ? 'Copiado!' : 'Copiar',
                        highlighted: _copied,
                        onPressed: _copyContent,
                      ),
                      if (snippet.isLink &&
                          url != null &&
                          widget.onOpenUrl != null)
                        _SnippetActionChip(
                          icon: Icons.open_in_new_rounded,
                          label: 'Abrir link',
                          primary: true,
                          onPressed: () => widget.onOpenUrl!(url),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dialog showing all links and text snippets shared during the current lesson.
class ViewerSnippetHistoryDialog extends StatefulWidget {
  const ViewerSnippetHistoryDialog({
    super.key,
    required this.snippets,
    this.onOpenUrl,
  });

  final List<SharedSnippet> snippets;
  final ValueChanged<String>? onOpenUrl;

  @override
  State<ViewerSnippetHistoryDialog> createState() =>
      _ViewerSnippetHistoryDialogState();
}

class _ViewerSnippetHistoryDialogState
    extends State<ViewerSnippetHistoryDialog> {
  String? _copiedId;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyItem(SharedSnippet snippet) async {
    await Clipboard.setData(ClipboardData(text: snippet.content));
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copiedId = snippet.id);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snippets = widget.snippets;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.campaign_outlined,
                    size: 22,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Mural da aula',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: snippets.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.inbox_outlined,
                                size: 36,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Nenhum link ou trecho enviado ainda.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: snippets.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final snippet = snippets[index];
                            final isCopied = _copiedId == snippet.id;
                            final url = snippet.url;
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Icon(
                                          snippet.isLink
                                              ? Icons.link_rounded
                                              : Icons.notes_rounded,
                                          size: 18,
                                          color: scheme.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: SelectableText(
                                          snippet.content,
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.4,
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _SnippetActionChip(
                                        icon: isCopied
                                            ? Icons.check_rounded
                                            : Icons.copy_rounded,
                                        label: isCopied ? 'Copiado!' : 'Copiar',
                                        highlighted: isCopied,
                                        onPressed: () => _copyItem(snippet),
                                      ),
                                      if (snippet.isLink &&
                                          url != null &&
                                          widget.onOpenUrl != null)
                                        _SnippetActionChip(
                                          icon: Icons.open_in_new_rounded,
                                          label: 'Abrir link',
                                          primary: true,
                                          onPressed: () =>
                                              widget.onOpenUrl!(url),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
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

class _SnippetActionChip extends StatelessWidget {
  const _SnippetActionChip({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = primary
        ? scheme.primary
        : highlighted
        ? scheme.primaryContainer
        : scheme.surface;
    final foreground = primary
        ? scheme.onPrimary
        : highlighted
        ? scheme.onPrimaryContainer
        : scheme.onSurface;

    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: primary
            ? BorderSide.none
            : BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: foreground),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
