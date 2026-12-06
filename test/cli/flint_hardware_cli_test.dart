import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:flint_hardware/src/cli/flint_hardware_cli.dart';
import 'package:test/test.dart';

void main() {
  late Directory temporary;
  late List<String> output;
  late List<String> errors;
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('flint_cli_');
    output = <String>[];
    errors = <String>[];
  });
  tearDown(() async => temporary.delete(recursive: true));

  Future<int> run(List<String> arguments, {EspIdfToolchain? toolchain}) =>
      runFlintHardwareCli(arguments,
          output: output.add,
          errorOutput: errors.add,
          toolchain: toolchain ??
              const EspIdfToolchain(
                  executable: 'flint_missing_idf_test_command'));

  Future<EspIdfToolchain> stubToolchain({int exitCode = 0}) async {
    final File script =
        File('${temporary.path}/idf_stub.${Platform.isWindows ? 'cmd' : 'sh'}');
    await script.writeAsString(Platform.isWindows
        ? '@echo off\r\necho %*\r\necho component not found\r\nexit /b $exitCode\r\n'
        : '#!/bin/sh\n${r'echo "$*"'}\necho "component not found"\nexit $exitCode\n');
    if (!Platform.isWindows) {
      final ProcessResult result =
          await Process.run('chmod', <String>['+x', script.path]);
      expect(result.exitCode, 0);
    }
    return EspIdfToolchain(executable: script.path);
  }

  test('generates I/O without invoking an installed toolchain', () async {
    expect(
        await run(<String>[
          'build',
          '--example=io',
          '--generate-only',
          '--output=${temporary.path}/project'
        ]),
        0);
    final String source =
        await File('${temporary.path}/project/main/main.c').readAsString();
    expect(source, contains('gpio_get_level(GPIO_NUM_34)'));
    expect(source,
        contains('ledc_set_duty(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_0, 512)'));
    expect(source, contains('uart_read_bytes(UART_NUM_1'));
    expect(output.join('\n'), contains('ESP-IDF was not invoked'));
    expect(errors, isEmpty);
  });

  test('catches async capability errors and writes no files', () async {
    expect(
        await run(<String>[
          'build',
          '--target=esp32s3',
          '--generate-only',
          '--output=${temporary.path}/project'
        ]),
        1);
    expect(errors.join('\n'), contains('unsupportedCapability'));
    expect(await Directory('${temporary.path}/project').exists(), isFalse);
  });

  test('reports invalid I/O pins through the CLI', () async {
    expect(
        await run(<String>[
          'build',
          '--example=io',
          '--tx-pin=34',
          '--generate-only',
          '--output=${temporary.path}/project'
        ]),
        1);
    expect(errors.join('\n'), contains('invalidArgument'));
    expect(await Directory('${temporary.path}/project').exists(), isFalse);
  });

  test('reports parser and template argument errors', () async {
    expect(await run(<String>['build', 'unexpected']), 64);
    expect(await run(<String>['build', '--example=unknown']), 64);
    expect(
        await run(<String>['build', '--example=io', '--target=esp32_cam']), 1);
    expect(errors, hasLength(3));
  });

  test('maps ESP32-CAM board to the ESP32 chip in build command', () async {
    // The stub verifies process arguments only; it does not compile firmware.
    final EspIdfToolchain toolchain = await stubToolchain();
    expect(
        await run(<String>[
          'build',
          '--target=esp32_cam',
          '--output=${temporary.path}/project'
        ], toolchain: toolchain),
        0);
    expect(output.join('\n'), contains('-DIDF_TARGET=esp32 build'));
    expect(output.join('\n'), isNot(contains('-DIDF_TARGET=esp32_cam')));
  });

  test('does not classify ordinary build failures as a missing executable',
      () async {
    final EspIdfToolchain toolchain = await stubToolchain(exitCode: 2);
    expect(
        await run(<String>['build', '--output=${temporary.path}/project'],
            toolchain: toolchain),
        2);
    expect(output.join('\n'), contains('component not found'));
    expect(errors, isEmpty);
  });

  test('missing ESP-IDF is a handled unavailable-toolchain result', () async {
    expect(
        await run(<String>['build', '--output=${temporary.path}/project']), 69);
    expect(errors.join('\n'), contains('toolchainUnavailable'));
  });
}
