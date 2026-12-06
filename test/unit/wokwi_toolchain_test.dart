import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:test/test.dart';

import '../support/wokwi_fakes.dart';

void main() {
  late Directory directory;
  late EspIdfProject project;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('flint_wokwi_adapter_');
    project = await const EspIdfProjectGenerator().generate(
        FirmwareProgram.blink(pin: 25), Directory('${directory.path}/project'));
  });
  tearDown(() => directory.delete(recursive: true));

  test('routes bounded run, scenario and evidence file arguments', () async {
    await writeFakeEspIdfBuild(project);
    await File('${project.directory.path}/scenario.yaml')
        .writeAsString('steps: []');
    final WokwiToolchain toolchain = await stubWokwi(directory);
    final WokwiCommandResult result = await toolchain.run(project,
        timeout: const Duration(seconds: 8),
        expectText: 'GPIO 25 HIGH',
        failText: 'Guru Meditation Error',
        scenario: 'scenario.yaml',
        serialLogFile: 'serial.log',
        vcdFile: 'signals.vcd');
    expect(result.succeeded, isTrue);
    expect(result.command.skip(1), <String>[
      '.',
      '--timeout',
      '8000',
      '--expect-text',
      'GPIO 25 HIGH',
      '--fail-text',
      'Guru Meditation Error',
      '--scenario',
      'scenario.yaml',
      '--serial-log-file',
      'serial.log',
      '--vcd-file',
      'signals.vcd',
    ]);
    expect(result.command.join(' '), isNot(contains('stub-token')));
    expect(result.standardOutput, isNot(contains('stub-token')));
  });

  test('lint needs neither firmware nor a token', () async {
    final WokwiCommandResult result =
        await (await stubWokwi(directory, token: false))
            .lint(project.directory);
    expect(result.succeeded, isTrue);
    expect(result.command.skip(1), <String>['lint', '.']);
    expect(await project.applicationElf.exists(), isFalse);
  });

  test('timeout exit code is preserved, not turned into a passing simulation',
      () async {
    await writeFakeEspIdfBuild(project);
    final WokwiCommandResult result =
        await (await stubWokwi(directory, exitCode: 42)).run(project);
    expect(result.exitCode, 42);
    expect(result.succeeded, isFalse);
    expect(result.command, isNot(contains('--timeout-exit-code')));
  });

  test('missing CLI produces setup instructions', () async {
    await expectLater(
        const WokwiToolchain(executable: 'flint_missing_wokwi_test_command')
            .version(),
        throwsA(isA<ToolchainUnavailableException>().having(
            (ToolchainUnavailableException e) => e.message,
            'message',
            contains('Install Wokwi CLI'))));
  });

  test('missing token is rejected without disclosing any credential', () async {
    await expectLater(
        (await stubWokwi(directory, token: false)).run(project),
        throwsA(isA<ToolchainUnavailableException>().having(
            (ToolchainUnavailableException e) => e.message,
            'message',
            contains('WOKWI_CLI_TOKEN'))));
  });

  test('missing ELF or referenced flash image blocks simulation', () async {
    final WokwiToolchain toolchain = await stubWokwi(directory);
    await expectLater(
        toolchain.run(project), throwsA(isA<HardwareException>()));
    await writeFakeEspIdfBuild(project);
    await File('${project.directory.path}/build/bootloader/bootloader.bin')
        .delete();
    await expectLater(
        toolchain.run(project),
        throwsA(isA<HardwareException>().having(
            (HardwareException e) => e.resource,
            'resource',
            endsWith('bootloader.bin'))));
  });

  test('empty flash map and missing scenario block simulation', () async {
    await writeFakeEspIdfBuild(project);
    final WokwiToolchain toolchain = await stubWokwi(directory);
    await expectLater(toolchain.run(project, scenario: 'missing.yaml'),
        throwsA(isA<HardwareException>()));
    await project.flasherArguments.writeAsString('{"flash_files": {}}');
    await expectLater(
        toolchain.run(project),
        throwsA(isA<HardwareException>().having(
            (HardwareException e) => e.message,
            'message',
            contains('flash_files'))));
  });

  test('invalid simulation timeouts are rejected before launching', () async {
    for (final Duration timeout in <Duration>[
      Duration.zero,
      const Duration(milliseconds: -1),
      const Duration(microseconds: 1),
    ]) {
      await expectLater(const WokwiToolchain().run(project, timeout: timeout),
          throwsA(isA<InvalidHardwareArgumentException>()));
    }
  });

  test('invalid flash metadata is a handled build-artifact failure', () async {
    await writeFakeEspIdfBuild(project);
    await project.flasherArguments.writeAsString('not JSON');
    await expectLater(
        (await stubWokwi(directory)).run(project),
        throwsA(isA<HardwareException>().having((HardwareException e) => e.code,
            'code', HardwareErrorCode.generationFailure)));
  });

  test('nonclassic chip targets are rejected before launching', () async {
    await expectLater(
        const WokwiToolchain().run(EspIdfProject(
            directory: project.directory,
            projectName: project.projectName,
            target: 'esp32s3')),
        throwsA(isA<UnsupportedCapabilityException>()));
  });

  test('host deadline terminates a stalled CLI process', () async {
    final WokwiToolchain stub = await stubWokwi(directory, hang: true);
    final WokwiToolchain toolchain = WokwiToolchain(
        executable: stub.executable,
        processTimeout: const Duration(milliseconds: 300));
    await expectLater(
        toolchain.lint(project.directory),
        throwsA(isA<HardwareException>().having((HardwareException e) => e.code,
            'code', HardwareErrorCode.backendFailure)));
  });
}
