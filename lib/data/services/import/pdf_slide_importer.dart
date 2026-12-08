import 'dart:io';

import 'package:pdfrx/pdfrx.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/presentation.dart';
import 'pdf_page_renderer.dart';

/// Owns progressive PDF renderers until their documents have been disposed.
class PdfSlideImporter {
  final _renderers =
      <String, ({PdfPageRenderer renderer, Future<void> done})>{};

  Future<List<Slide>> import(
    String path,
    Directory directory,
    void Function(ImportProgress) progress,
    void Function() check,
  ) async {
    PdfDocument? document = await PdfDocument.openFile(path);
    try {
      if (document.pages.isEmpty) {
        throw const AppException('O PDF não contém páginas.');
      }
      progress(const ImportProgress(0, 0, stage: 'Abrindo a primeira página'));
      check();
      final renderer = PdfPageRenderer(document, directory, sourcePath: path);
      document = null;
      final done = renderer.run().whenComplete(
        () => _renderers.remove(directory.path),
      );
      _renderers[directory.path] = (renderer: renderer, done: done);
      final firstReady = await renderer.slides.first.preparation!.ready;
      check();
      if (!firstReady) {
        throw const AppException(
          'Não foi possível abrir a primeira página do PDF.',
        );
      }
      return renderer.slides;
    } finally {
      await document?.dispose();
    }
  }

  Future<List<Slide>> renderStates(
    String path,
    Directory directory,
    int expectedCount,
    void Function(ImportProgress) progress,
    void Function() check, {
    Future<void> Function(List<Slide> rendered, bool Function() isCancelled)?
    onCompleted,
    Future<void> Function()? onDispose,
  }) async {
    PdfDocument? document = await PdfDocument.openFile(path);
    var ownsCleanup = true;
    try {
      if (document.pages.isEmpty) {
        throw const AppException('O PDF não contém páginas.');
      }
      if (document.pages.length != expectedCount) {
        throw const AppException(
          'A conversão não preservou todas as etapas da apresentação.',
        );
      }
      progress(
        ImportProgress(0, document.pages.length, stage: 'Preparando imagens'),
      );
      check();
      // Ephemeral PPTX conversion PDFs are removed once rendering finishes, so
      // keep sourcePath null when onDispose owns cleanup.
      final renderer = PdfPageRenderer(
        document,
        directory,
        sourcePath: onDispose == null ? path : null,
      );
      document = null;
      ownsCleanup = false;
      final done = () async {
        try {
          await renderer.run();
          final allReady =
              !renderer.isCancelled &&
              renderer.slides.every((s) => s.preparation!.result == true);
          if (allReady && onCompleted != null) {
            try {
              await onCompleted(renderer.slides, () => renderer.isCancelled);
            } on ImportCancelled {
              // Deck was cancelled or replaced during background caching.
            } catch (_) {
              // Background caching is best-effort.
            }
          }
        } finally {
          _renderers.remove(directory.path);
          await onDispose?.call();
        }
      }();
      _renderers[directory.path] = (renderer: renderer, done: done);
      final firstReady = await renderer.slides.first.preparation!.ready;
      check();
      if (!firstReady) {
        throw const AppException(
          'Não foi possível abrir a primeira página da apresentação.',
        );
      }
      progress(
        ImportProgress(
          1,
          renderer.slides.length,
          stage: 'Preparando imagens',
        ),
      );
      return renderer.slides;
    } finally {
      await document?.dispose();
      if (ownsCleanup) await onDispose?.call();
    }
  }

  Future<void> whenIdle([String? directory]) async {
    if (directory != null) {
      await _renderers[directory]?.done;
      return;
    }
    await Future.wait(_renderers.values.map((job) => job.done).toList());
  }

  void cancelExcept(String directory) {
    for (final entry in _renderers.entries) {
      if (entry.key != directory) entry.value.renderer.cancel();
    }
  }

  Future<void> discard(String directory) async {
    final job = _renderers[directory];
    job?.renderer.cancel();
    await job?.done;
  }

  Future<void> close() async {
    final jobs = _renderers.values.toList();
    for (final job in jobs) {
      job.renderer.cancel();
    }
    await Future.wait(jobs.map((job) => job.done));
  }
}
