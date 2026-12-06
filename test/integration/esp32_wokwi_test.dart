import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:test/test.dart';

import '../../example/esp32_wokwi.dart';

void main() {
  final bool enabled = Platform.environment['FLINT_WOKWI_RUN'] == '1';
  test('ESP-IDF firmware executes the Wokwi GPIO and UART scenario', () async {
    const EspIdfToolchain idf = EspIdfToolchain();
    const WokwiToolchain wokwi = WokwiToolchain();
    try {
      final EspIdfCommandResult idfVersion = await idf.version();
      final WokwiCommandResult wokwiVersion = await wokwi.version();
      if (!idfVersion.succeeded || !wokwiVersion.succeeded || !wokwi.hasToken) {
        markTestSkipped('ESP-IDF, Wokwi CLI and WOKWI_CLI_TOKEN are required. '
            'See doc/esp32_wokwi.md. No simulation executed.');
        return;
      }
    } on ToolchainUnavailableException catch (error) {
      markTestSkipped('${error.message} No simulation executed.');
      return;
    }
    final Directory directory =
        await Directory.systemTemp.createTemp('flint_wokwi_real_');
    addTearDown(() => directory.delete(recursive: true));
    final EspIdfProject project = await generateEsp32WokwiExample(directory);
    final WokwiCommandResult lint = await wokwi.lint(directory);
    expect(lint.succeeded, isTrue,
        reason: '${lint.standardOutput}\n${lint.standardError}');
    final EspIdfCommandResult build =
        await idf.build(directory, target: project.idfTarget);
    expect(build.succeeded, isTrue,
        reason: '${build.standardOutput}\n${build.standardError}');
    final WokwiCommandResult simulation = await wokwi.run(project,
        timeout: const Duration(seconds: 20),
        scenario: 'wokwi-test.yaml',
        failText: 'Guru Meditation Error',
        serialLogFile: 'serial.log',
        vcdFile: 'signals.vcd');
    expect(simulation.exitCode, 0,
        reason: '${simulation.standardOutput}\n${simulation.standardError}');
    final String log =
        await File('${directory.path}/serial.log').readAsString();
    for (final String sample in <String>[
      'GPIO 25 HIGH',
      'GPIO 25 LOW',
      'GPIO 32 input=0',
      'GPIO 32 input=1',
      'UART 1 received 6 bytes',
      '00 01 55 aa fe ff',
      'UART 2 received 4 bytes',
      '10 20 80 ff',
    ]) {
      expect(log, contains(sample));
    }
    expect(log, isNot(contains('ESP_ERROR_CHECK failed')));
    expect(
        await File('${directory.path}/signals.vcd').length(), greaterThan(0));
    // VCD presence is capture evidence, not frequency/duty qualification.
  },
      skip: enabled
          ? false
          : 'Set FLINT_WOKWI_RUN=1 after installing ESP-IDF and '
              'Wokwi CLI and setting WOKWI_CLI_TOKEN. No simulation executed.',
      timeout: const Timeout(Duration(minutes: 20)));
}
