import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:test/test.dart';

import '../../example/esp32_devkit_validation.dart';
import '../../example/esp32_wokwi.dart';
import '../support/esp32_programs.dart';

void main() {
  final bool enabled = Platform.environment['FLINT_ESP_IDF_BUILD'] == '1';
  for (final MapEntry<String, FirmwareProgram> entry
      in <String, FirmwareProgram>{
    'blink': FirmwareProgram.blink(),
    'peripherals': esp32PeripheralProgram(),
    'cam': esp32CamProgram(),
    'devkit_validation': createEsp32DevkitValidationProgram(),
    'devkit_nonblocking': createEsp32DevkitValidationProgram(nonblocking: true),
    'wokwi_io': createEsp32WokwiProgram(),
  }.entries) {
    test('ESP-IDF compiles ${entry.key} native firmware', () async {
      const EspIdfToolchain toolchain = EspIdfToolchain();
      final EspIdfCommandResult version;
      try {
        version = await toolchain.version();
      } on ToolchainUnavailableException catch (error) {
        markTestSkipped('${error.message} See doc/esp32_devkit_runbook.md. '
            'No native compilation executed.');
        return;
      }
      expect(version.succeeded, isTrue, reason: version.standardError);
      final Directory output = await Directory.systemTemp
          .createTemp('flint_esp32_build_${entry.key}_');
      addTearDown(() => output.delete(recursive: true));
      final EspIdfProject project =
          await const EspIdfProjectGenerator().generate(entry.value, output);
      final EspIdfCommandResult result =
          await toolchain.build(output, target: project.idfTarget);
      expect(result.exitCode, 0,
          reason:
              '${result.command.join(' ')}\n${result.standardOutput}\n${result.standardError}');
      for (final File artifact in <File>[
        project.applicationBinary,
        project.applicationElf,
        project.flasherArguments,
        File('${output.path}/build/bootloader/bootloader.bin'),
        File('${output.path}/build/partition_table/partition-table.bin'),
      ]) {
        expect(await artifact.exists(), isTrue, reason: artifact.path);
        expect(await artifact.length(), greaterThan(0), reason: artifact.path);
      }
    },
        skip: enabled
            ? false
            : 'Set FLINT_ESP_IDF_BUILD=1 in an activated ESP-IDF 5.4/5.5 terminal.',
        timeout: const Timeout(Duration(minutes: 20)));
  }
}
