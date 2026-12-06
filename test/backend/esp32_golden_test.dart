import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:test/test.dart';

import '../support/esp32_programs.dart';

void main() {
  late Directory output;
  setUp(() async {
    output = await Directory.systemTemp.createTemp('flint_esp32_golden_');
  });
  tearDown(() async => output.delete(recursive: true));

  Future<void> compare(
      FirmwareProgram program, String name, List<String> paths) async {
    await const EspIdfProjectGenerator().generate(program, output);
    for (final String path in paths) {
      final String actual = await File('${output.path}/$path').readAsString();
      final String expected =
          await File('test/goldens/esp32/$name/$path').readAsString();
      expect(actual.replaceAll('\r\n', '\n'), expected.replaceAll('\r\n', '\n'),
          reason: '$name/$path');
    }
  }

  test('blink native firmware matches golden', () async {
    await compare(FirmwareProgram.blink(), 'blink', <String>[
      'main/main.c',
      'diagram.json',
      'wokwi.toml',
    ]);
  });

  test('complete GPIO PWM UART project matches goldens', () async {
    await compare(esp32PeripheralProgram(), 'peripherals', <String>[
      'CMakeLists.txt',
      'sdkconfig.defaults',
      'flint_program.json',
      'main/CMakeLists.txt',
      'main/main.c',
    ]);
  });

  test('ESP32-CAM I/O firmware and chip target match goldens', () async {
    await compare(esp32CamProgram(), 'cam', <String>[
      'main/main.c',
      'flint_program.json',
    ]);
  });
}
