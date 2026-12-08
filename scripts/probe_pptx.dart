// Run with the project's Dart SDK. The rendering proof uses the same parser as
// the desktop importer; no separate conversion implementation is involved.
import 'dart:io';

import 'package:local_presenter/data/parsers/pptx_parser.dart';
import 'package:local_presenter/data/services/import/libreoffice_service.dart';

Future<void> main(List<String> args) async {
  final prepared = PptxParser().prepare(await File(args[0]).readAsBytes());
  await File(args[1]).writeAsBytes(prepared.bytes);
  stdout.writeln(
    '${prepared.slides.length} slides, ${prepared.frameCount} states',
  );
  stdout.writeln(prepared.slides.map((s) => s.frameCount).toList());
  if (args.length > 2) {
    final work = await Directory(args[2]).create(recursive: true);
    final pdf = await LibreOfficeService().convert(
      File(args[1]),
      work,
      isCancelled: () => false,
    );
    stdout.writeln(pdf.path);
  }
}
