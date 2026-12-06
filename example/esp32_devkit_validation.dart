import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';

/// Bench-test firmware for a classic ESP32 DevKit, not a hardware test result.
FirmwareProgram createEsp32DevkitValidationProgram({bool nonblocking = false}) {
  final FirmwareBuilder firmware = FirmwareBuilder(
    nonblocking ? 'flint_devkit_nonblocking' : 'flint_devkit_validation',
  );
  final int output = firmware.digitalOutput(25);
  final int externalPullInput = firmware.digitalInput(34);
  final int pullUpInput = firmware.digitalInput(32, pull: PinPull.up);
  final int pullDownInput = firmware.digitalInput(33, pull: PinPull.down);
  final int pwmA = firmware.pwmOutput(18);
  final int pwmB = firmware.pwmOutput(19);
  final int pwmC = firmware.pwmOutput(21, frequencyHz: 50, resolutionBits: 12);
  final int uart1 = firmware.uart(1, txPin: 26, rxPin: 27);
  final int uart2 = firmware.uart(2, txPin: 22, rxPin: 23);
  final Duration timeout =
      nonblocking ? Duration.zero : const Duration(milliseconds: 100);

  firmware.loop((FirmwareLoopContext loop) {
    void phase(String name, DigitalLevel level, double a, double b, double c) {
      loop.log('phase=$name');
      loop.setDigital(output, level);
      loop.setPwm(pwmA, a);
      loop.setPwm(pwmB, b);
      loop.setPwm(pwmC, c);
      loop.readDigital(externalPullInput);
      loop.readDigital(pullUpInput);
      loop.readDigital(pullDownInput);
      loop.writeUart(uart1, <int>[0, 1, 85, 170, 254, 255]);
      // Allow loopback bytes to arrive before a zero-timeout diagnostic read.
      loop.delay(const Duration(milliseconds: 10));
      loop.readUart(uart1, maxBytes: 32, timeout: timeout);
      loop.writeUart(uart2, <int>[16, 32, 128, 255]);
      loop.delay(const Duration(milliseconds: 10));
      loop.readUart(uart2, maxBytes: 32, timeout: timeout);
      loop.delay(const Duration(milliseconds: 500));
    }

    phase('zero', DigitalLevel.low, 0, 0.25, 0);
    phase('half', DigitalLevel.high, 0.5, 0.75, 0.5);
    phase('full', DigitalLevel.low, 1, 0.25, 1);
    phase('resume', DigitalLevel.high, 0.25, 0.75, 0.25);
  });
  return firmware.build();
}

Future<void> main(List<String> arguments) async {
  final List<String> paths =
      arguments.where((String value) => !value.startsWith('--')).toList();
  final int modeCount =
      arguments.where((String value) => value == '--nonblocking').length;
  if (paths.length > 1 ||
      modeCount > 1 ||
      arguments.length != paths.length + modeCount) {
    stderr.writeln('Usage: dart run example/esp32_devkit_validation.dart '
        '[output-directory] [--nonblocking]');
    exitCode = 64;
    return;
  }
  final bool nonblocking = modeCount == 1;
  final Directory output = Directory(paths.isEmpty
      ? 'build/esp32_devkit_${nonblocking ? 'nonblocking' : 'validation'}'
      : paths.single);
  try {
    final EspIdfProject project = await const EspIdfProjectGenerator().generate(
      createEsp32DevkitValidationProgram(nonblocking: nonblocking),
      output,
    );
    print('Generated ${project.directory.absolute.path}');
    print(
        'Generation only. No compilation, flashing, or hardware test performed.');
    print('Wiring and expected phases: doc/esp32_devkit_runbook.md');
  } on HardwareException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
