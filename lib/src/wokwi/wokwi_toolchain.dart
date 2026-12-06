import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../backends/esp32/esp32_firmware.dart';
import '../exceptions/hardware_exception.dart';

final class WokwiCommandResult {
  const WokwiCommandResult({
    required this.command,
    required this.exitCode,
    required this.standardOutput,
    required this.standardError,
  });

  final List<String> command;
  final int exitCode;
  final String standardOutput;
  final String standardError;

  bool get succeeded => exitCode == 0;
}

/// Optional host adapter. Wokwi consumes ESP-IDF artifacts; it does not build them.
final class WokwiToolchain {
  const WokwiToolchain({
    this.executable = 'wokwi-cli',
    this.environment,
    this.processTimeout = const Duration(minutes: 2),
  });

  final String executable;
  final Map<String, String>? environment;
  final Duration processTimeout;

  bool get hasToken => (environment?['WOKWI_CLI_TOKEN'] ??
          Platform.environment['WOKWI_CLI_TOKEN'] ??
          '')
      .trim()
      .isNotEmpty;

  Future<WokwiCommandResult> version() => _run(const <String>['--version']);

  Future<WokwiCommandResult> lint(Directory project) async {
    await _requireFile(File('${project.path}/diagram.json'));
    return _run(const <String>['lint', '.'], directory: project);
  }

  Future<WokwiCommandResult> run(
    EspIdfProject project, {
    Duration timeout = const Duration(seconds: 10),
    String? expectText,
    String? failText,
    String? scenario,
    String? serialLogFile,
    String? vcdFile,
  }) async {
    if (project.idfTarget != 'esp32') {
      throw UnsupportedCapabilityException(
          capability: 'target ${project.target}',
          backend: 'Flint native ESP32 Wokwi');
    }
    if (timeout <= Duration.zero || timeout.inMicroseconds % 1000 != 0) {
      throw InvalidHardwareArgumentException(
        argument: 'timeout',
        value: timeout,
        message:
            'Wokwi timeout must be a positive whole number of milliseconds.',
      );
    }
    final WokwiCommandResult available = await version();
    if (!available.succeeded) return available;
    if (!hasToken) {
      throw ToolchainUnavailableException(
        'Set WOKWI_CLI_TOKEN from the Wokwi CI dashboard before simulation. '
        'See doc/esp32_wokwi.md.',
      );
    }
    await _requireFile(project.wokwiConfiguration);
    await _requireFile(project.wokwiDiagram);
    await _requireFile(project.applicationElf);
    await _requireFile(project.applicationBinary);
    await _requireFile(project.flasherArguments);
    final Object? metadata;
    try {
      metadata = jsonDecode(await project.flasherArguments.readAsString());
    } on FormatException catch (error) {
      throw HardwareException(
        code: HardwareErrorCode.generationFailure,
        message: 'Invalid ESP-IDF flasher_args.json. Run idf.py build again.',
        operation: 'prepare Wokwi',
        cause: error,
      );
    }
    if (metadata is! Map<String, Object?> ||
        metadata['flash_files'] is! Map<String, Object?> ||
        (metadata['flash_files']! as Map<String, Object?>).isEmpty) {
      throw const HardwareException(
        code: HardwareErrorCode.generationFailure,
        message:
            'ESP-IDF flasher_args.json has no flash_files. Run idf.py build.',
        operation: 'prepare Wokwi',
      );
    }
    for (final Object? path
        in (metadata['flash_files']! as Map<String, Object?>).values) {
      if (path is! String || path.isEmpty) {
        throw const HardwareException(
          code: HardwareErrorCode.generationFailure,
          message: 'Invalid file path in ESP-IDF flash_files.',
          operation: 'prepare Wokwi',
        );
      }
      await _requireFile(
          File.fromUri(project.flasherArguments.parent.uri.resolve(path)));
    }
    if (scenario != null) {
      await _requireFile(File.fromUri(project.directory.uri.resolve(scenario)));
    }
    return _run(<String>[
      '.',
      '--timeout',
      '${timeout.inMilliseconds}',
      if (expectText != null) ...<String>['--expect-text', expectText],
      if (failText != null) ...<String>['--fail-text', failText],
      if (scenario != null) ...<String>['--scenario', scenario],
      if (serialLogFile != null) ...<String>[
        '--serial-log-file',
        serialLogFile
      ],
      if (vcdFile != null) ...<String>['--vcd-file', vcdFile],
    ], directory: project.directory);
  }

  Future<void> _requireFile(File file) async {
    if (!await file.exists() || await file.length() == 0) {
      throw HardwareException(
        code: HardwareErrorCode.generationFailure,
        message: 'Required simulation file is missing or empty. Generate the '
            'project and run idf.py build first. See doc/esp32_wokwi.md.',
        operation: 'prepare Wokwi',
        resource: file.path,
      );
    }
  }

  Future<WokwiCommandResult> _run(List<String> arguments,
      {Directory? directory}) async {
    if (processTimeout <= Duration.zero) {
      throw InvalidHardwareArgumentException(
        argument: 'processTimeout',
        value: processTimeout,
        message: 'Wokwi host process timeout must be positive.',
      );
    }
    try {
      final Process process = await Process.start(executable, arguments,
          workingDirectory: directory?.path,
          environment: environment,
          runInShell: Platform.isWindows &&
              (executable.toLowerCase().endsWith('.cmd') ||
                  executable.toLowerCase().endsWith('.bat')));
      final Future<String> output =
          process.stdout.transform(utf8.decoder).join();
      final Future<String> errors =
          process.stderr.transform(utf8.decoder).join();
      int exitCode;
      try {
        exitCode = await process.exitCode.timeout(processTimeout);
      } on TimeoutException {
        process.kill();
        await process.exitCode;
        await output;
        await errors;
        throw const HardwareException(
          code: HardwareErrorCode.backendFailure,
          message: 'Wokwi CLI exceeded the host wall-clock deadline. '
              'No successful simulation result is available.',
          operation: 'run Wokwi',
        );
      }
      return WokwiCommandResult(
        command: <String>[executable, ...arguments],
        exitCode: exitCode,
        standardOutput: (await output).trim(),
        standardError: (await errors).trim(),
      );
    } on ProcessException catch (error) {
      throw ToolchainUnavailableException(
        'Could not execute $executable. Install Wokwi CLI and add it to PATH. '
        'See doc/esp32_wokwi.md.',
        cause: error,
      );
    }
  }
}
