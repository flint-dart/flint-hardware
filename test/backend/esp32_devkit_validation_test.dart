import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:test/test.dart';

import '../../example/esp32_devkit_validation.dart';

void main() {
  test('DevKit bench fixture uses exclusive pins and 8N1 binary UARTs', () {
    final FirmwareProgram program = createEsp32DevkitValidationProgram();
    final List<int> pins = <int>[];
    final List<ConfigureUart> uarts = <ConfigureUart>[];
    for (final FirmwareOperation operation in program.operations) {
      switch (operation) {
        case ConfigureDigitalOutput(:final int pin):
        case ConfigureDigitalInput(:final int pin):
        case ConfigurePwmOutput(:final int pin):
          pins.add(pin);
        case ConfigureUart():
          uarts.add(operation);
          pins.addAll(<int>[operation.txPin, operation.rxPin]);
        default:
          break;
      }
    }
    expect(pins, <int>[25, 34, 32, 33, 18, 19, 21, 26, 27, 22, 23]);
    expect(pins.toSet(), hasLength(pins.length));
    expect(
        pins.toSet().intersection(
            <int>{0, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 15, 16, 17}),
        isEmpty);
    expect(uarts.map((ConfigureUart uart) => uart.port), <int>[1, 2]);
    for (final ConfigureUart uart in uarts) {
      expect(uart.config.baudRate, 115200);
      expect(uart.config.dataBits, 8);
      expect(uart.config.parity, SerialParity.none);
      expect(uart.config.stopBits, 1);
    }
  });

  for (final bool nonblocking in <bool>[false, true]) {
    test('DevKit ${nonblocking ? 'nonblocking' : 'timed'} firmware generates',
        () async {
      final Directory output =
          await Directory.systemTemp.createTemp('flint_devkit_generate_');
      addTearDown(() => output.delete(recursive: true));
      final EspIdfProject project =
          await const EspIdfProjectGenerator().generate(
        createEsp32DevkitValidationProgram(nonblocking: nonblocking),
        output,
      );
      expect(project.idfTarget, 'esp32');
      final String c = await File('${output.path}/main/main.c').readAsString();
      expect(c, contains('gpio_set_pull_mode(GPIO_NUM_32, GPIO_PULLUP_ONLY)'));
      expect(
          c, contains('gpio_set_pull_mode(GPIO_NUM_33, GPIO_PULLDOWN_ONLY)'));
      expect(c, isNot(contains('gpio_set_pull_mode(GPIO_NUM_34')));
      expect(c, contains('.channel = LEDC_CHANNEL_2,'));
      expect(c, contains('.timer_sel = LEDC_TIMER_1,'));
      expect(c, contains('data[] = {0, 1, 85, 170, 254, 255}'));
      expect(c, contains('data[] = {16, 32, 128, 255}'));
      final String ticks = nonblocking
          ? '0'
          : '(pdMS_TO_TICKS(100) > 0 ? pdMS_TO_TICKS(100) : 1)';
      for (final int port in <int>[1, 2]) {
        expect(
            c,
            contains('uart_read_bytes(UART_NUM_$port, '
                'data, sizeof(data), $ticks)'));
      }
      final List<int> phaseOffsets = <String>['zero', 'half', 'full', 'resume']
          .map((String phase) => c.indexOf('"phase=$phase"'))
          .toList();
      expect(phaseOffsets, everyElement(greaterThanOrEqualTo(0)));
      expect(phaseOffsets, orderedEquals(<int>[...phaseOffsets]..sort()));
      final int stop =
          c.indexOf('ledc_stop(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_0, 1)');
      final int resume = c.indexOf(
          'ledc_set_duty(LEDC_LOW_SPEED_MODE, '
          'LEDC_CHANNEL_0, 256)',
          phaseOffsets.last);
      expect(stop, greaterThan(phaseOffsets[2]));
      expect(resume, greaterThan(stop));
    });
  }
}
