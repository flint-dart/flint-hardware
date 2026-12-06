import 'package:flint_hardware/flint_hardware.dart';

FirmwareProgram esp32PeripheralProgram() => const FirmwareProgram(
      name: 'flint_peripherals',
      operations: <FirmwareOperation>[
        ConfigureDigitalOutput(2, initialLevel: DigitalLevel.high),
        ConfigureDigitalInput(4, pull: PinPull.up),
        ConfigureDigitalInput(34),
        ConfigurePwmOutput(18, resolutionBits: 8),
        ConfigurePwmOutput(19, resolutionBits: 8),
        ConfigurePwmOutput(21, frequencyHz: 50, resolutionBits: 12),
        ConfigureUart(
          1,
          txPin: 17,
          rxPin: 16,
          config: SerialConfig(
            baudRate: 9600,
            dataBits: 7,
            stopBits: 2,
            parity: SerialParity.even,
          ),
          rxBufferSize: 256,
        ),
        ConfigureUart(2, txPin: 22, rxPin: 23),
        FirmwareLog('ready "quoted" \\ path\n100%'),
        RepeatForever(<FirmwareOperation>[
          ReadDigitalInput(4),
          ReadDigitalInput(34),
          WriteDigitalOutput(2, DigitalLevel.low),
          SetPwmDutyFraction(18, 0),
          SetPwmDutyFraction(19, 1),
          SetPwmDutyFraction(21, 0.5),
          WriteUart(1, <int>[0, 34, 92, 255]),
          ReadUart(1, maxBytes: 32),
          WriteUart(2, <int>[70, 10]),
          ReadUart(2, maxBytes: 16, timeout: Duration.zero),
          FirmwareDelay(Duration(milliseconds: 1)),
          FirmwareLog('loop 100%'),
        ]),
      ],
    );

FirmwareProgram esp32CamProgram() => const FirmwareProgram(
      name: 'flint_cam_io',
      target: BoardTarget.esp32Cam,
      operations: <FirmwareOperation>[
        ConfigureDigitalOutput(33),
        ConfigureDigitalInput(13, pull: PinPull.down),
        ConfigurePwmOutput(4, frequencyHz: 1000, resolutionBits: 12),
        ConfigureUart(1, txPin: 14, rxPin: 15),
        RepeatForever(<FirmwareOperation>[
          WriteDigitalOutput(33, DigitalLevel.high),
          ReadDigitalInput(13),
          SetPwmDutyFraction(4, 0.25),
          WriteUart(1, <int>[70]),
          ReadUart(1, maxBytes: 16),
          FirmwareDelay(Duration(milliseconds: 250)),
        ]),
      ],
    );
