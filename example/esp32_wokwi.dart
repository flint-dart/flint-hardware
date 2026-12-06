import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';

FirmwareProgram createEsp32WokwiProgram() {
  final FirmwareBuilder firmware = FirmwareBuilder('flint_wokwi_io');
  final int led = firmware.digitalOutput(25);
  final int button = firmware.digitalInput(32, pull: PinPull.up);
  final int pwmA = firmware.pwmOutput(18, frequencyHz: 1000);
  final int pwmB = firmware.pwmOutput(19, frequencyHz: 1000);
  final int uart1 = firmware.uart(1, txPin: 26, rxPin: 27);
  final int uart2 = firmware.uart(2, txPin: 22, rxPin: 23);
  firmware.loop((FirmwareLoopContext loop) {
    void phase(String label, DigitalLevel level, double duty) {
      loop.log('phase=$label');
      loop.setPwm(pwmA, duty);
      loop.setPwm(pwmB, 0.75);
      loop.setDigital(led, level);
      loop.readDigital(button);
      loop.writeUart(uart1, <int>[0, 1, 85, 170, 254, 255]);
      loop.readUart(uart1, maxBytes: 6);
      loop.writeUart(uart2, <int>[16, 32, 128, 255]);
      loop.readUart(uart2, maxBytes: 4);
      loop.delay(const Duration(milliseconds: 500));
    }

    phase('zero', DigitalLevel.low, 0);
    phase('half', DigitalLevel.high, 0.5);
    phase('full', DigitalLevel.low, 1);
    phase('resume', DigitalLevel.high, 0.25);
  });
  return firmware.build();
}

Future<EspIdfProject> generateEsp32WokwiExample(Directory output) async {
  final String scenario =
      await File('example/esp32_wokwi/scenario.yaml').readAsString();
  final File scenarioOutput = File('${output.path}/wokwi-test.yaml');
  if (await scenarioOutput.exists()) {
    throw HardwareException(
      code: HardwareErrorCode.generationFailure,
      message: 'Refusing to overwrite ${scenarioOutput.path}.',
      operation: 'generate Wokwi example',
    );
  }
  final EspIdfProject project = await const EspIdfProjectGenerator()
      .generate(createEsp32WokwiProgram(), output);
  await scenarioOutput.writeAsString(scenario);
  return project;
}

Future<void> main(List<String> arguments) async {
  if (arguments.length > 1 ||
      arguments.any((String arg) => arg.startsWith('-'))) {
    stderr
        .writeln('Usage: dart run example/esp32_wokwi.dart [output-directory]');
    exitCode = 64;
    return;
  }
  final Directory output =
      Directory(arguments.isEmpty ? 'build/esp32_wokwi' : arguments.single);
  try {
    final EspIdfProject project = await generateEsp32WokwiExample(output);
    print('Generated ${project.directory.absolute.path}');
    print('Generation only. No native build or virtual simulation performed.');
    print('Build with ESP-IDF, then run Wokwi. See doc/esp32_wokwi.md.');
  } on HardwareException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
