// A subprocess fixture for lifecycle tests. It uses no Flutter APIs/packages.
import 'dart:io';

Future<void> main(List<String> args) async {
  final mode = args.first;
  if (mode == 'child') {
    await Future<void>.delayed(const Duration(minutes: 10));
    return;
  }
  final output = args[args.indexOf('--outdir') + 1];
  if (mode == 'inspect') {
    await File('$output/args.txt').writeAsString(args.join('\n'));
  }
  if (mode == 'fail_if_corrupt_profile') {
    final profileArg = args.firstWhere(
      (a) => a.startsWith('-env:UserInstallation='),
    );
    final profileDir = Directory.fromUri(
      Uri.parse(profileArg.substring('-env:UserInstallation='.length)),
    );
    if (await File('${profileDir.path}/corrupt.marker').exists()) {
      stderr.writeln('corrupt profile');
      exit(3);
    }
  }
  if (mode == 'fail') {
    stderr.writeln('conversion error');
    exit(2);
  }
  if (mode == 'empty') return;
  if (mode == 'wait') {
    final child = await Process.start(Platform.resolvedExecutable, [
      Platform.script.toFilePath(),
      'child',
    ]);
    await File('$output/child.pid').writeAsString('${child.pid}');
    await Future<void>.delayed(const Duration(minutes: 10));
    return;
  }
  final input = args.last.replaceAll('\\', '/').split('/').last;
  await File('$output/${input.substring(0, input.lastIndexOf('.'))}.pdf')
      .writeAsString('%PDF-converter-test');
}
