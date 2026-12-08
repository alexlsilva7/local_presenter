import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:file_selector/file_selector.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/pptx_import.dart';
import 'libreoffice_service.dart';

import 'image_slide_importer.dart';
import 'pdf_slide_importer.dart';
import 'pptx_slide_importer.dart';

class SlideImportService {
  SlideImportService({
    this.directoryProvider,
    LibreOfficeService? converter,
    PdfSlideImporter? pdfImporter,
    ImageSlideImporter? imageImporter,
    PptxSlideImporter? pptxImporter,
  }) : _pdfImporter = pdfImporter ?? PdfSlideImporter(),
       _imageImporter = imageImporter ?? ImageSlideImporter() {
    _pptxImporter =
        pptxImporter ??
        PptxSlideImporter(
          converter:
              converter ??
              LibreOfficeService(
                profileDirectoryProvider: () async {
                  final base =
                      await (directoryProvider?.call() ??
                          getApplicationCacheDirectory());
                  return Directory(
                    p.join(base.path, libreOfficeProfileNamespace),
                  );
                },
              ),
          pdfImporter: _pdfImporter,
          directoryProvider: directoryProvider,
        );
  }
  final PdfSlideImporter _pdfImporter;
  final ImageSlideImporter _imageImporter;
  late final PptxSlideImporter _pptxImporter;
  final Future<Directory> Function()? directoryProvider;
  int _generation = 0;
  final Set<String> _directories = {};
  Directory? _adHocDirectory;
  Future<void>? _pending;
  bool _closed = false;

  Future<Presentation> _run(Future<Presentation> Function() action) async {
    if (_closed) throw const AppException('O importador foi encerrado.');
    if (_pending != null) {
      throw const AppException('Uma importação já está em andamento.');
    }
    final done = Completer<void>();
    _pending = done.future;
    try {
      final deck = await action();
      _pdfImporter.cancelExcept(deck.directory);
      return deck;
    } finally {
      _pending = null;
      done.complete();
    }
  }

  Future<List<String>> chooseFiles() async {
    final files = await openFiles(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Apresentações',
          extensions: ['pptx', 'pdf', 'png', 'jpg', 'jpeg'],
        ),
      ],
    );
    return files.map((f) => f.path).toList();
  }

  void cancel() {
    _generation++;
    _pptxImporter.cancel();
  }

  Future<Directory> _newDirectory() async {
    final base = await (directoryProvider?.call() ?? getTemporaryDirectory());
    final dir = await Directory(p.join(base.absolute.path, 'local_presenter'))
        .create(recursive: true);
    final session = await dir.createTemp('deck_');
    _directories.add(session.path);
    return session;
  }

  Future<Presentation> importFiles(
    List<String> paths,
    void Function(ImportProgress) progress, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
  }) => _run(() => _importFiles(paths, progress, mode: mode));

  Future<Presentation> _importFiles(
    List<String> paths,
    void Function(ImportProgress) progress, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
  }) async {
    if (paths.isEmpty) {
      throw const AppException('Escolha um PPTX, PDF ou imagens.');
    }
    final token = ++_generation;
    final dir = await _newDirectory();
    var completed = false;
    void check() => _check(token);
    try {
      final pptx =
          paths.length == 1 &&
          p.extension(paths.first).toLowerCase() == '.pptx';
      final pdf =
          paths.length == 1 && p.extension(paths.first).toLowerCase() == '.pdf';
      final List<Slide> slides;
      if (pptx) {
        slides = await _pptxImporter.import(
          paths.first,
          dir,
          mode,
          progress,
          check,
          () => token != _generation,
        );
      } else if (pdf) {
        slides = await _pdfImporter.import(paths.first, dir, progress, check);
      } else {
        slides = await _imageImporter.import(paths, dir, progress, check);
      }
      check();
      completed = true;
      return Presentation(
        version: p.basename(dir.path),
        title: paths.length == 1
            ? p.basenameWithoutExtension(paths.first)
            : 'Apresentação de imagens',
        directory: dir.path,
        slides: List.unmodifiable(slides),
        isStaticPptx: pptx && mode == PptxImportMode.staticSlides,
      );
    } catch (error, stack) {
      if (error is ImportCancelled || error is AppException) rethrow;
      throw AppException(
        'Não foi possível abrir o arquivo. Confira se ele é válido e está sem senha.',
        error,
        stack,
      );
    } finally {
      if (!completed || token != _generation) {
        await _pdfImporter.discard(dir.path);
        await discard(dir.path);
      }
      if (completed && token != _generation) throw const ImportCancelled();
    }
  }

  void _check(int token) {
    if (token != _generation) throw const ImportCancelled();
  }

  Future<Presentation> demo(void Function(ImportProgress) progress) async {
    return _run(() => _demo(progress));
  }

  Future<Presentation> _demo(void Function(ImportProgress) progress) async {
    final token = ++_generation;
    final dir = await _newDirectory();
    final slides = <Slide>[];
    const titles = [
      'Redes de\ncomputadores',
      'O que é uma rede?',
      'Como a informação\npercorre uma rede?',
      'Uma rede.\nMuitas possibilidades.',
    ];
    const captions = [
      'Conexões que aproximam pessoas.',
      'Dispositivos conectados para compartilhar\ninformações e recursos.',
      'Dispositivo  →  Roteador  →  Destino',
      'Agora é com vocês: quais dispositivos\nfazem parte da nossa rede?',
    ];
    try {
      for (var i = 0; i < titles.length; i++) {
        _check(token);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const ui.Color(0xFF245C43), ui.BlendMode.src);
        void write(
          String value,
          double x,
          double y,
          double size,
          ui.Color color, {
          bool bold = false,
        }) {
          final builder =
              ui.ParagraphBuilder(
                  ui.ParagraphStyle(
                    fontFamily: 'Inter',
                    fontSize: size,
                    fontWeight: bold ? ui.FontWeight.w600 : ui.FontWeight.w400,
                  ),
                )
                ..pushStyle(ui.TextStyle(color: color))
                ..addText(value);
          final paragraph = builder.build()
            ..layout(const ui.ParagraphConstraints(width: 1460));
          canvas.drawParagraph(paragraph, ui.Offset(x, y));
          paragraph.dispose();
        }

        write(
          'TECNOLOGIA  /  AULA 04',
          90,
          70,
          28,
          const ui.Color(0xFFD9EDAB),
          bold: true,
        );
        write(titles[i], 90, 230, 100, const ui.Color(0xFFFFFFFF), bold: true);
        write(captions[i], 94, 680, 44, const ui.Color(0xFFD9EDAB));
        canvas.drawRect(
          const ui.Rect.fromLTWH(90, 956, 1740, 2),
          ui.Paint()..color = const ui.Color(0xFF598168),
        );
        write('REDES DE COMPUTADORES', 90, 990, 24, const ui.Color(0xFFD9EDAB));
        write(
          '${i + 1}'.padLeft(2, '0'),
          1740,
          984,
          32,
          const ui.Color(0xFFD9EDAB),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(1920, 1080);
        picture.dispose();
        try {
          slides.add(
            await _imageImporter.saveImage(
              image,
              dir,
              i,
              titles[i].replaceAll('\n', ' '),
            ),
          );
        } finally {
          image.dispose();
        }
        progress(ImportProgress(i + 1, titles.length));
      }
      _check(token);
      return Presentation(
        version: p.basename(dir.path),
        title: 'Redes de computadores',
        directory: dir.path,
        slides: List.unmodifiable(slides),
      );
    } catch (_) {
      await discard(dir.path);
      rethrow;
    }
  }

  Future<Directory> _resolveDirectory(String directory) async {
    if (directory.trim().isNotEmpty) {
      return Directory(directory);
    }
    final existing = _adHocDirectory;
    if (existing != null && await existing.exists()) {
      return existing;
    }
    final created = await _newDirectory();
    _adHocDirectory = created;
    return created;
  }

  Future<Slide> createBlankSlide(
    String directory, {
    required String fileName,
    String title = 'Slide em branco',
  }) async {
    final target = await _resolveDirectory(directory);
    return _imageImporter.createBlankSlide(
      target,
      fileName: fileName,
      title: title,
    );
  }

  Future<Slide> saveImageBytes(
    String directory,
    Uint8List bytes, {
    required String fileName,
    String title = 'Recorte colado',
  }) async {
    final target = await _resolveDirectory(directory);
    return _imageImporter.saveImageBytes(
      bytes,
      target,
      fileName: fileName,
      title: title,
    );
  }

  Future<void> waitForBackgroundWork([String? directory]) =>
      _pdfImporter.whenIdle(directory);

  Future<void> discard(String path) async {
    if (!_directories.contains(path)) return;
    try {
      final directory = Directory(path);
      if (await directory.exists()) await directory.delete(recursive: true);
      _directories.remove(path);
      if (_adHocDirectory?.path == path) {
        _adHocDirectory = null;
      }
    } on FileSystemException {
      /* A future app close can retry. */
    }
  }

  Future<void> close() async {
    _closed = true;
    cancel();
    await _pending;
    await _pdfImporter.close();
    for (final path in _directories.toList()) {
      await discard(path);
    }
  }
}
