import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/pptx_import.dart';
import '../../parsers/pptx_parser.dart';
import 'libreoffice_service.dart';
import 'pdf_slide_importer.dart';
import 'pptx_cache.dart';

class PptxSlideImporter {
  PptxSlideImporter({
    required this.converter,
    required this.pdfImporter,
    Future<Directory> Function()? directoryProvider,
  }) : _cache = PptxCache(directoryProvider);

  final LibreOfficeService converter;
  final PdfSlideImporter pdfImporter;
  final PptxCache _cache;

  void cancel() => converter.cancel();

  Future<List<Slide>> import(
    String path,
    Directory directory,
    PptxImportMode mode,
    void Function(ImportProgress) progress,
    void Function() check,
    bool Function() isCancelled,
  ) async {
    progress(const ImportProgress(0, 0, stage: 'Analisando apresentação'));
    final digest = await _sourceDigest(path);
    check();
    final cacheKey = '${mode.name}_$digest';
    final cached = await _cache.restore(cacheKey, directory, check);
    check();
    const transitionsIgnored = 'As transições entre slides foram ignoradas.';
    if (cached != null) {
      if (cached.transitionCount > 0) {
        progress(const ImportProgress(0, 0, notice: transitionsIgnored));
      }
      return cached.slides;
    }

    final preparedResult = await _preparePptx(path, mode);
    final prepared = preparedResult.prepared;
    final storeKey = '${mode.name}_${preparedResult.digest}';
    const firstOpenDetail =
        'Primeira abertura deste PPTX — nas próximas vezes abrirá em segundos.';
    final notice = prepared.transitionCount > 0 ? transitionsIgnored : null;
    check();
    final work = await Directory(p.join(directory.path, 'conversion')).create();
    var workHandedOff = false;
    Future<void> deleteWork() async {
      try {
        if (await work.exists()) await work.delete(recursive: true);
      } on FileSystemException {
        // The owned deck directory is removed on failure or close.
      }
    }

    try {
      final expanded = await File(p.join(work.path, 'states.pptx'))
          .writeAsBytes(prepared.bytes);
      check();
      progress(
        ImportProgress(
          0,
          0,
          stage: 'Convertendo apresentação',
          detail: firstOpenDetail,
          notice: notice,
          showElapsed: true,
        ),
      );
      final pdf = await converter.convert(
        expanded,
        work,
        isCancelled: isCancelled,
      );
      // Free the expanded PPTX immediately; only the converted PDF is needed now.
      try {
        if (await expanded.exists()) await expanded.delete();
      } on FileSystemException {
        // Removed with conversion/ on dispose.
      }
      check();
      workHandedOff = true;
      final rendered = await pdfImporter.renderStates(
        pdf.path,
        directory,
        prepared.pageCount,
        (update) => progress(
          ImportProgress(
            update.completed,
            update.total,
            stage: update.stage,
            detail: firstOpenDetail,
            showElapsed: true,
          ),
        ),
        check,
        onCompleted: (renderedPages, isBgCancelled) async {
          final completedSlides = _assembleSlides(
            prepared.slides,
            renderedPages,
          );
          await _cache.store(
            storeKey,
            completedSlides,
            () {
              if (isBgCancelled()) throw const ImportCancelled();
            },
            transitionCount: prepared.transitionCount,
          );
        },
        onDispose: deleteWork,
      );
      final slides = _assembleSlides(prepared.slides, rendered);
      if (slides.isNotEmpty && slides.first.frames.length > 1) {
        slides.first.frames.last.preparation?.prioritize();
      }
      return slides;
    } finally {
      if (!workHandedOff) await deleteWork();
    }
  }

  List<Slide> _assembleSlides(
    List<PreparedPptxSlide> logicalSlides,
    List<Slide> rendered,
  ) => [
    for (final logical in logicalSlides)
      Slide.withFrames(
        title: logical.title,
        notes: logical.notes,
        frames: [
          for (final pageIndex in logical.pageIndices)
            rendered[pageIndex].frames.single,
        ],
      ),
  ];
}

// Keep isolate closures outside the service's object/async-operation context.
Future<String> _sourceDigest(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);

Future<({PreparedPptx prepared, String digest})> _preparePptx(
  String path,
  PptxImportMode mode,
) => Isolate.run(() async {
  final bytes = await File(path).readAsBytes();
  final digest = sha256.convert(bytes).toString();
  return (prepared: PptxParser().prepare(bytes, mode: mode), digest: digest);
});
