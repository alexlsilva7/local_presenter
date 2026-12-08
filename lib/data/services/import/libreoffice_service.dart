import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/exceptions/app_exception.dart';

const libreOfficeProfileNamespace = 'libreoffice-profile-26.8.2.2';

class _ConversionTimeout implements Exception {
  const _ConversionTimeout();
}

class LibreOfficeService {
  LibreOfficeService({
    this.executable,
    this.timeout = const Duration(minutes: 5),
    this.argumentsPrefix = const [],
    this.profileDirectoryProvider,
  });
  final String? executable;
  final Duration timeout;
  final List<String> argumentsPrefix;
  final Future<Directory> Function()? profileDirectoryProvider;
  Process? _process;
  Future<void>? _stopping;

  String get executablePath {
    if (executable != null) return executable!;
    final candidates = [
      p.join(
        p.dirname(Platform.resolvedExecutable),
        'runtime',
        'libreoffice',
        'program',
        'soffice.com',
      ),
      // Source builds use the runtime prepared by scripts/prepare_runtime.ps1.
      p.join(
        Directory.current.path,
        'build',
        'runtime',
        'libreoffice',
        'program',
        'soffice.com',
      ),
    ];
    return candidates.firstWhere(
      (path) => File(path).existsSync(),
      orElse: () => candidates.first,
    );
  }

  Future<File> convert(
    File input,
    Directory work, {
    required bool Function() isCancelled,
  }) async {
    if (_process != null) {
      throw const AppException('Uma conversão já está em andamento.');
    }
    final binary = executablePath;
    if (!await File(binary).exists()) {
      throw const AppException(
        'O conversor PPTX não acompanha esta instalação. Extraia novamente todo o pacote do Apresentaqui.',
      );
    }
    final persistent = profileDirectoryProvider != null;
    final profile = persistent
        ? await profileDirectoryProvider!()
        : Directory(p.join(work.path, 'profile'));
    await profile.create(recursive: true);
    final emptyExtensions = await Directory(
      p.join(work.path, 'empty-extensions'),
    ).create(recursive: true);
    final output = await Directory(
      p.join(work.path, 'pdf'),
    ).create(recursive: true);
    if (isCancelled()) throw const ImportCancelled();
    final hadProfile = persistent && await _isProfileInitialized(profile);
    if (persistent) await _removeStaleLock(profile);
    try {
      return await _runAttempt(
        binary,
        input,
        work,
        profile,
        emptyExtensions,
        output,
        isCancelled: isCancelled,
      );
    } on ImportCancelled {
      if (persistent) {
        await _cleanupProfileAfterInterrupt(profile, hadProfile: hadProfile);
      }
      rethrow;
    } on _ConversionTimeout {
      if (persistent) {
        await _cleanupProfileAfterInterrupt(profile, hadProfile: hadProfile);
      }
      throw const AppException(
        'A conversão PPTX excedeu o tempo limite de cinco minutos.',
      );
    } on AppException {
      if (!persistent || !hadProfile || isCancelled()) rethrow;
      // Retry once with a fresh persistent profile if the cached one became corrupt.
      await _resetProfile(profile);
      try {
        return await _runAttempt(
          binary,
          input,
          work,
          profile,
          emptyExtensions,
          output,
          isCancelled: isCancelled,
        );
      } on ImportCancelled {
        await _cleanupProfileAfterInterrupt(profile, hadProfile: false);
        rethrow;
      } on _ConversionTimeout {
        await _cleanupProfileAfterInterrupt(profile, hadProfile: false);
        throw const AppException(
          'A conversão PPTX excedeu o tempo limite de cinco minutos.',
        );
      }
    }
  }

  Future<File> _runAttempt(
    String binary,
    File input,
    Directory work,
    Directory profile,
    Directory emptyExtensions,
    Directory output, {
    required bool Function() isCancelled,
  }) async {
    if (isCancelled()) throw const ImportCancelled();
    final process = await Process.start(
      binary,
      [
        ...argumentsPrefix,
        '-env:UserInstallation=${profile.uri}',
        '-env:BUNDLED_EXTENSIONS=${emptyExtensions.uri}',
        '--headless',
        '--nologo',
        '--nodefault',
        '--norestore',
        '--convert-to',
        'pdf:impress_pdf_Export',
        '--outdir',
        output.path,
        input.path,
      ],
      workingDirectory: work.path,
      // PDF export needs no Windows printer queues, default printer driver or OpenCL.
      environment: const {
        'SAL_DISABLE_PRINTERLIST': '1',
        'SAL_DISABLE_DEFAULTPRINTER': '1',
        'SAL_DISABLE_OPENCL': '1',
      },
      runInShell: false,
    );
    _process = process;
    _stopping = null;
    final stdout = _readOutput(process.stdout);
    final stderr = _readOutput(process.stderr);
    try {
      if (isCancelled()) await _stop();
      int exit;
      try {
        exit = await process.exitCode.timeout(timeout);
      } on TimeoutException {
        await _stop();
        throw const _ConversionTimeout();
      }
      final logs = '${await stdout}\n${await stderr}';
      if (isCancelled()) throw const ImportCancelled();
      final file = File(
        p.join(output.path, '${p.basenameWithoutExtension(input.path)}.pdf'),
      );
      if (exit != 0 || !await file.exists() || await file.length() == 0) {
        throw AppException(
          'Não foi possível converter o PPTX. Confira se o arquivo é válido e está sem senha.',
          StateError(logs),
        );
      }
      return file;
    } finally {
      if (_stopping != null) await _stopping;
      // Always consume pipe output and wait for owned children before cleanup.
      await stdout;
      await stderr;
      _process = null;
      _stopping = null;
    }
  }

  Future<bool> _isProfileInitialized(Directory profile) =>
      File(p.join(profile.path, 'user', 'registrymodifications.xcu')).exists();

  Future<void> _removeStaleLock(Directory profile) async {
    final lock = File(p.join(profile.path, '.lock'));
    try {
      if (await lock.exists()) await lock.delete();
    } on FileSystemException {
      // Best-effort cleanup of an abandoned lock file.
    }
  }

  Future<void> _resetProfile(Directory profile) async {
    try {
      if (await profile.exists()) await profile.delete(recursive: true);
    } on FileSystemException {
      // Fall through to ensure the directory exists.
    }
    await profile.create(recursive: true);
  }

  Future<void> _cleanupProfileAfterInterrupt(
    Directory profile, {
    required bool hadProfile,
  }) async {
    if (!hadProfile) {
      try {
        if (await profile.exists()) await profile.delete(recursive: true);
      } on FileSystemException {
        // Leave cleanup to the next attempt.
      }
      return;
    }
    await _removeStaleLock(profile);
  }

  Future<String> _readOutput(Stream<List<int>> stream) async {
    var result = '';
    await for (final text in stream.transform(
      const Utf8Decoder(allowMalformed: true),
    )) {
      if (result.length < 8192) {
        result += text.substring(
          0,
          (8192 - result.length).clamp(0, text.length),
        );
      }
    }
    return result;
  }

  void cancel() {
    if (_process != null) unawaited(_stop());
  }

  Future<void> _stop() => _stopping ??= _killTree();
  Future<void> _killTree() async {
    final process = _process;
    if (process == null) return;
    if (Platform.isWindows) {
      final taskkill = p.join(
        Platform.environment['SystemRoot'] ?? r'C:\Windows',
        'System32',
        'taskkill.exe',
      );
      await Process.run(taskkill, [
        '/PID',
        '${process.pid}',
        '/T',
        '/F',
      ], runInShell: false);
    } else {
      process.kill(ProcessSignal.sigkill);
    }
    await process.exitCode;
  }
}
