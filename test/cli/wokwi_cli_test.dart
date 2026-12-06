import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:flint_hardware/src/cli/flint_hardware_cli.dart';
import 'package:test/test.dart';

import '../../example/esp32_wokwi.dart';
import '../support/wokwi_fakes.dart';

void main() {
  late Directory directory;
  late EspIdfProject project;
  late List<String> output;
  late List<String> errors;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('flint_wokwi_cli_');
    project =
        await generateEsp32WokwiExample(Directory('${directory.path}/project'));
    output = <String>[];
    errors = <String>[];
  });
  tearDown(() => directory.delete(recursive: true));

  Future<int> run(List<String> options, WokwiToolchain toolchain) =>
      runFlintHardwareCli(<String>[
        'wokwi',
        '--project=${project.directory.path}',
        ...options,
      ],
          wokwiToolchain: toolchain,
          output: output.add,
          errorOutput: errors.add);

  test('optional native Wokwi command routes scenario and evidence arguments',
      () async {
    await writeFakeEspIdfBuild(project);
    expect(
        await run(<String>[
          '--timeout-ms=20000',
          '--scenario=wokwi-test.yaml',
          '--serial-log=serial.log',
          '--vcd=pwm.vcd',
        ], await stubWokwi(directory)),
        0);
    expect(output.join('\n'), contains('--scenario wokwi-test.yaml'));
    expect(output.join('\n'), contains('--timeout 20000'));
    expect(output.join('\n'), contains('not physical hardware validation'));
    expect(errors, isEmpty);
  });

  test('CLI reports missing Wokwi with unavailable-toolchain status', () async {
    expect(
        await run(
            <String>[],
            const WokwiToolchain(
                executable: 'flint_missing_wokwi_test_command')),
        69);
    expect(errors.join('\n'), contains('Install Wokwi CLI'));
  });

  test('lint command works before an ESP-IDF build', () async {
    expect(
        await run(<String>['--lint'], await stubWokwi(directory, token: false)),
        0);
    expect(output.join('\n'), contains('lint .'));
    expect(await project.applicationElf.exists(), isFalse);
  });

  test('native simulation failure codes are preserved', () async {
    await writeFakeEspIdfBuild(project);
    expect(await run(<String>[], await stubWokwi(directory, exitCode: 42)), 42);
    expect(output.join('\n'), contains('exit code: 42'));
  });

  test('unbuilt firmware and invalid timeout fail explicitly', () async {
    expect(await run(<String>[], await stubWokwi(directory)), 1);
    expect(errors.join('\n'), contains('idf.py build'));
    expect(
        await run(<String>['--timeout-ms=0'], await stubWokwi(directory)), 1);
    expect(await run(<String>['--timeout-ms=bad'], await stubWokwi(directory)),
        64);
  });
}
