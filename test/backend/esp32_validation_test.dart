import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:test/test.dart';

void main() {
  late Directory output;
  setUp(() async {
    output = await Directory.systemTemp.createTemp('flint_esp32_validation_');
  });
  tearDown(() async => output.delete(recursive: true));

  Future<void> rejects(
      List<FirmwareOperation> operations, HardwareErrorCode code,
      {BoardTarget target = BoardTarget.esp32}) async {
    await expectLater(
      const EspIdfProjectGenerator().generate(
        FirmwareProgram(
            name: 'invalid', target: target, operations: operations),
        output,
      ),
      throwsA(isA<HardwareException>().having((e) => e.code, 'code', code)),
    );
    expect(await output.list().toList(), isEmpty,
        reason: 'Validation must finish before any project files are written.');
  }

  test('rejects unimplemented targets instead of using ESP32 pins', () async {
    for (final BoardTarget target in <BoardTarget>[
      BoardTarget.esp32s3,
      BoardTarget.rp2040,
      BoardTarget.stm32f4,
      BoardTarget.nrf52840,
    ]) {
      await rejects(<FirmwareOperation>[
        const ConfigureDigitalOutput(2)
      ], HardwareErrorCode.unsupportedCapability, target: target);
    }
  });

  test('rejects every previously logged placeholder', () async {
    final FirmwareBuilder builder = FirmwareBuilder('placeholders');
    builder.camera();
    builder.tfliteModel(
        name: 'model',
        assetPath: 'model.tflite',
        inputShape: <int>[1],
        outputShape: <int>[1]);
    builder.bluetooth(deviceName: 'device', services: <BleService>[]);
    builder.meshSwarm();
    for (final FirmwareOperation operation in builder.build().operations) {
      await rejects(<FirmwareOperation>[operation],
          HardwareErrorCode.unsupportedCapability);
      await rejects(<FirmwareOperation>[
        RepeatForever(<FirmwareOperation>[operation])
      ], HardwareErrorCode.unsupportedCapability);
    }
  });

  test('checks pin ownership across GPIO PWM and UART', () async {
    for (final List<FirmwareOperation> operations in <List<FirmwareOperation>>[
      <FirmwareOperation>[
        const ConfigureDigitalInput(4),
        const ConfigureDigitalInput(4)
      ],
      <FirmwareOperation>[
        const ConfigureDigitalOutput(4),
        const ConfigureDigitalInput(4)
      ],
      <FirmwareOperation>[
        const ConfigurePwmOutput(4),
        const ConfigureDigitalOutput(4)
      ],
      <FirmwareOperation>[
        const ConfigurePwmOutput(4),
        const ConfigurePwmOutput(4)
      ],
      <FirmwareOperation>[
        const ConfigureUart(1, txPin: 17, rxPin: 16),
        const ConfigureDigitalOutput(17)
      ],
      <FirmwareOperation>[
        const ConfigureDigitalInput(16),
        const ConfigureUart(1, txPin: 17, rxPin: 16)
      ],
      <FirmwareOperation>[
        const ConfigureUart(1, txPin: 17, rxPin: 16),
        const ConfigureUart(1, txPin: 22, rxPin: 23)
      ],
      <FirmwareOperation>[const ConfigureUart(1, txPin: 17, rxPin: 17)],
    ]) {
      await rejects(operations, HardwareErrorCode.resourceConflict);
    }
  });

  test('checks input pull availability and CAM PSRAM reservation', () async {
    for (final int pin in <int>[1, 3]) {
      for (final FirmwareOperation operation in <FirmwareOperation>[
        ConfigureDigitalOutput(pin),
        ConfigureDigitalInput(pin),
        ConfigurePwmOutput(pin),
      ]) {
        await rejects(
            <FirmwareOperation>[operation], HardwareErrorCode.invalidArgument);
      }
    }
    for (final int pin in <int>[34, 35, 36, 39]) {
      for (final PinPull pull in <PinPull>[PinPull.up, PinPull.down]) {
        await rejects(
            <FirmwareOperation>[ConfigureDigitalInput(pin, pull: pull)],
            HardwareErrorCode.invalidArgument);
      }
    }
    for (final FirmwareOperation operation in <FirmwareOperation>[
      const ConfigureDigitalOutput(16),
      const ConfigureDigitalInput(16),
      const ConfigurePwmOutput(16),
      const ConfigureUart(1, txPin: 16, rxPin: 13),
    ]) {
      await rejects(
          <FirmwareOperation>[operation], HardwareErrorCode.invalidArgument,
          target: BoardTarget.esp32Cam);
    }
  });

  test('requires configuration before all I/O operations', () async {
    for (final FirmwareOperation operation in <FirmwareOperation>[
      const WriteDigitalOutput(2, DigitalLevel.high),
      const ReadDigitalInput(4),
      const SetPwmDutyFraction(18, 0.5),
      const WriteUart(1, <int>[1]),
      const ReadUart(1),
    ]) {
      await rejects(
          <FirmwareOperation>[operation], HardwareErrorCode.generationFailure);
    }
  });

  test('validates PWM ranges and rejects unachievable settings', () async {
    for (final ConfigurePwmOutput operation in <ConfigurePwmOutput>[
      const ConfigurePwmOutput(18, frequencyHz: 0),
      const ConfigurePwmOutput(18, frequencyHz: -1),
      const ConfigurePwmOutput(18, frequencyHz: 0x7fffffffffffffff),
      const ConfigurePwmOutput(18, resolutionBits: 0),
      const ConfigurePwmOutput(18, resolutionBits: 21),
      const ConfigurePwmOutput(18, frequencyHz: 40000000, resolutionBits: 2),
      const ConfigurePwmOutput(18, frequencyHz: 1, resolutionBits: 1),
    ]) {
      await rejects(
          <FirmwareOperation>[operation], HardwareErrorCode.invalidArgument);
    }
    for (final double duty in <double>[
      -0.1,
      1.1,
      double.nan,
      double.infinity
    ]) {
      await rejects(<FirmwareOperation>[
        const ConfigurePwmOutput(18),
        SetPwmDutyFraction(18, duty),
      ], HardwareErrorCode.invalidArgument);
    }
  });

  test('rejects LEDC channel and timer exhaustion', () async {
    await rejects(<FirmwareOperation>[
      for (final int pin in <int>[2, 4, 5, 12, 13, 14, 15, 18, 19])
        ConfigurePwmOutput(pin),
    ], HardwareErrorCode.unsupportedCapability);
    await rejects(<FirmwareOperation>[
      for (int index = 0; index < 5; index++)
        ConfigurePwmOutput(<int>[2, 4, 5, 12, 13][index],
            frequencyHz: 1000 + index),
    ], HardwareErrorCode.unsupportedCapability);
  });

  test('all eight channels can share one timer with independent duty',
      () async {
    final List<int> pins = <int>[2, 4, 5, 12, 13, 14, 15, 18];
    await const EspIdfProjectGenerator().generate(
        FirmwareProgram(
          name: 'eight_channels',
          operations: <FirmwareOperation>[
            for (final int pin in pins)
              ConfigurePwmOutput(pin, resolutionBits: 8),
            for (int i = 0; i < pins.length; i++)
              SetPwmDutyFraction(pins[i], i / 7),
          ],
        ),
        output);
    final String source =
        await File('${output.path}/main/main.c').readAsString();
    expect('ledc_timer_config_t'.allMatches(source), hasLength(1));
    for (int i = 0; i < pins.length; i++) {
      expect(
          source,
          contains(i == 7
              ? 'ledc_stop(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_7, 1)'
              : 'ledc_set_duty(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_$i, ${(i / 7 * 256).round()})'));
    }
  });

  test('full PWM duty avoids overflow and later updates resume the channel',
      () async {
    await const EspIdfProjectGenerator().generate(
        const FirmwareProgram(
          name: 'pwm_endpoints',
          operations: <FirmwareOperation>[
            ConfigurePwmOutput(18, frequencyHz: 1, resolutionBits: 20),
            SetPwmDutyFraction(18, 1),
            SetPwmDutyFraction(18, 0.5),
            SetPwmDutyFraction(18, 0),
          ],
        ),
        output);
    final String source =
        await File('${output.path}/main/main.c').readAsString();
    expect(
        source, contains('ledc_stop(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_0, 1)'));
    expect(source,
        contains('ledc_set_duty(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_0, 524288)'));
    expect(source,
        contains('ledc_set_duty(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_0, 0)'));
    expect('ledc_update_duty('.allMatches(source), hasLength(2));
    expect(source, isNot(contains('LEDC_CHANNEL_0, 1048576)')));
  });

  test('invalid overwrite leaves every existing generated file untouched',
      () async {
    const EspIdfProjectGenerator generator = EspIdfProjectGenerator();
    await generator.generate(FirmwareProgram.blink(), output);
    final Map<String, List<int>> before = <String, List<int>>{
      for (final String path in <String>[
        'CMakeLists.txt',
        'sdkconfig.defaults',
        'flint_program.json',
        'main/CMakeLists.txt',
        'main/main.c',
      ])
        path: await File('${output.path}/$path').readAsBytes(),
    };
    await expectLater(
        generator.generate(
            const FirmwareProgram(
              name: 'bad_overwrite',
              operations: <FirmwareOperation>[ReadDigitalInput(34)],
            ),
            output,
            overwrite: true),
        throwsA(isA<HardwareException>()));
    for (final MapEntry<String, List<int>> entry in before.entries) {
      expect(
          await File('${output.path}/${entry.key}').readAsBytes(), entry.value);
    }
  });

  test('validates UART ports pins framing and buffer limits', () async {
    for (final int port in <int>[-1, 0, 3]) {
      await rejects(
          <FirmwareOperation>[ConfigureUart(port, txPin: 17, rxPin: 16)],
          HardwareErrorCode.unsupportedCapability);
    }
    for (final ConfigureUart operation in <ConfigureUart>[
      const ConfigureUart(1, txPin: 34, rxPin: 16),
      const ConfigureUart(1, txPin: 17, rxPin: 6),
      const ConfigureUart(1, txPin: 1, rxPin: 16),
      const ConfigureUart(1, txPin: 17, rxPin: 3),
      const ConfigureUart(1,
          txPin: 17, rxPin: 16, config: SerialConfig(baudRate: 0)),
      const ConfigureUart(1,
          txPin: 17, rxPin: 16, config: SerialConfig(baudRate: 2000001)),
      const ConfigureUart(1,
          txPin: 17, rxPin: 16, config: SerialConfig(dataBits: 9)),
      const ConfigureUart(1,
          txPin: 17, rxPin: 16, config: SerialConfig(stopBits: 3)),
      const ConfigureUart(1, txPin: 17, rxPin: 16, rxBufferSize: 128),
      const ConfigureUart(1, txPin: 17, rxPin: 16, rxBufferSize: 16385),
    ]) {
      await rejects(
          <FirmwareOperation>[operation], HardwareErrorCode.invalidArgument);
    }
  });

  test('validates UART payload read sizes and timeouts', () async {
    for (final FirmwareOperation operation in <FirmwareOperation>[
      const WriteUart(1, <int>[]),
      const WriteUart(1, <int>[-1]),
      const WriteUart(1, <int>[256]),
      WriteUart(1, List<int>.filled(4097, 0)),
      const ReadUart(1, maxBytes: 0),
      const ReadUart(1, maxBytes: 1025),
      const ReadUart(1, timeout: Duration(microseconds: 1)),
      const ReadUart(1, timeout: Duration(milliseconds: -1)),
      const ReadUart(1, timeout: Duration(milliseconds: 60001)),
    ]) {
      await rejects(<FirmwareOperation>[
        const ConfigureUart(1, txPin: 17, rxPin: 16),
        operation,
      ], HardwareErrorCode.invalidArgument);
    }
  });

  test('rejects empty nested unreachable and repeating setup', () async {
    for (final List<FirmwareOperation> operations in <List<FirmwareOperation>>[
      <FirmwareOperation>[],
      <FirmwareOperation>[const RepeatForever(<FirmwareOperation>[])],
      <FirmwareOperation>[
        const RepeatForever(<FirmwareOperation>[
          RepeatForever(<FirmwareOperation>[FirmwareLog('nested')])
        ])
      ],
      <FirmwareOperation>[
        const RepeatForever(<FirmwareOperation>[FirmwareLog('loop')]),
        const FirmwareLog('unreachable')
      ],
      <FirmwareOperation>[
        const RepeatForever(<FirmwareOperation>[ConfigureDigitalInput(4)])
      ],
      <FirmwareOperation>[
        const RepeatForever(<FirmwareOperation>[ConfigurePwmOutput(18)])
      ],
      <FirmwareOperation>[
        const RepeatForever(
            <FirmwareOperation>[ConfigureUart(1, txPin: 17, rxPin: 16)])
      ],
    ]) {
      await rejects(operations, HardwareErrorCode.generationFailure);
    }
  });

  test('checks delay bounds and NUL log messages', () async {
    for (final FirmwareOperation operation in <FirmwareOperation>[
      const FirmwareDelay(Duration.zero),
      const FirmwareDelay(Duration(microseconds: 1)),
      const FirmwareDelay(Duration(days: 2)),
      const FirmwareLog('bad\u0000log'),
    ]) {
      await rejects(
          <FirmwareOperation>[operation], HardwareErrorCode.invalidArgument);
    }
  });

  test('escapes log literals as UTF-8 bytes without format interpolation',
      () async {
    await const EspIdfProjectGenerator().generate(
        const FirmwareProgram(
          name: 'escaping',
          operations: <FirmwareOperation>[
            FirmwareLog('quote " slash \\ line\n tab\t \u00e9 100%'),
          ],
        ),
        output);
    final String source =
        await File('${output.path}/main/main.c').readAsString();
    expect(
        source,
        contains(
            r'ESP_LOGI(TAG, "%s", "quote \" slash \\ line\012 tab\011 \303\251 100%");'));
  });

  test('legacy exporters and generators reject new I/O instead of dropping it',
      () async {
    for (final FirmwareOperation operation in <FirmwareOperation>[
      const ReadDigitalInput(4),
      const ConfigureUart(1, txPin: 17, rxPin: 16),
      const WriteUart(1, <int>[1]),
      const ReadUart(1),
    ]) {
      final FirmwareProgram program =
          FirmwareProgram(name: 'unsupported', operations: <FirmwareOperation>[
        RepeatForever(<FirmwareOperation>[operation])
      ]);
      for (final CodeEmitter emitter in <CodeEmitter>[
        const CEmitter(),
        const CppEmitter(),
        const MicroPythonEmitter(),
        const Ros2PythonEmitter(),
      ]) {
        expect(() => emitter.emit(program),
            throwsA(isA<UnsupportedCapabilityException>()));
      }
      await expectLater(
          const PicoSdkProjectGenerator().generate(program, output),
          throwsA(isA<UnsupportedCapabilityException>()));
      await expectLater(
          const ZephyrProjectGenerator().generate(program, output),
          throwsA(isA<UnsupportedCapabilityException>()));
      expect(await output.list().toList(), isEmpty);
    }
  });
}
