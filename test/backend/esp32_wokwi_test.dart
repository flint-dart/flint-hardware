import 'dart:convert';
import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../example/esp32_wokwi.dart';

void main() {
  late Directory output;
  setUp(() async {
    output = await Directory.systemTemp.createTemp('flint_wokwi_generate_');
  });
  tearDown(() => output.delete(recursive: true));

  List<Map<String, Object?>> parts(Map<String, Object?> diagram) =>
      (diagram['parts']! as List<Object?>).cast<Map<String, Object?>>();
  List<List<Object?>> wires(Map<String, Object?> diagram) =>
      (diagram['connections']! as List<Object?>).cast<List<Object?>>();
  void connected(Map<String, Object?> diagram, String from, String to) {
    expect(
        wires(diagram)
            .where((List<Object?> wire) => wire[0] == from && wire[1] == to),
        hasLength(1),
        reason: '$from -> $to');
  }

  test('native Wokwi paths use the normalized CMake project name', () async {
    final EspIdfProject project = await const EspIdfProjectGenerator().generate(
        const FirmwareProgram(
          name: 'My Wokwi IO-v1',
          operations: <FirmwareOperation>[ConfigureDigitalOutput(25)],
        ),
        output);
    final String toml = await project.wokwiConfiguration.readAsString();
    final String cmake =
        await File('${output.path}/CMakeLists.txt').readAsString();
    expect(toml, contains('[wokwi]\nversion = 1'));
    expect(toml, contains('firmware = "build/flasher_args.json"'));
    expect(toml, contains('elf = "build/my_wokwi_io_v1.elf"'));
    expect(toml, isNot(contains(r'\')));
    expect(cmake, contains('project(my_wokwi_io_v1)'));
    expect(project.applicationElf.path, endsWith('my_wokwi_io_v1.elf'));
    expect(project.flasherArguments.path, endsWith('build/flasher_args.json'));
    final Map<String, Object?> manifest = jsonDecode(
            await File('${output.path}/flint_program.json').readAsString())
        as Map<String, Object?>;
    expect(manifest['projectName'], project.projectName);
    expect(await project.applicationElf.exists(), isFalse);
    expect(await project.flasherArguments.exists(), isFalse);
  });

  test('LED button PWM UART and console wiring match the firmware', () async {
    final EspIdfProject project = await generateEsp32WokwiExample(output);
    final Map<String, Object?> diagram =
        jsonDecode(await project.wokwiDiagram.readAsString())
            as Map<String, Object?>;
    expect(parts(diagram).first['type'], 'board-esp32-devkit-c-v4');
    connected(diagram, 'mcu:25', 'resistor_led_25:1');
    connected(diagram, 'resistor_led_25:2', 'led_25:A');
    connected(diagram, 'led_25:C', 'mcu:GND.1');
    connected(diagram, 'mcu:32', 'button_32:1.l');
    connected(diagram, 'button_32:2.l', 'mcu:GND.1');
    for (int index = 0; index < 2; index++) {
      final int pin = 18 + index;
      connected(diagram, 'mcu:$pin', 'resistor_pwm_led_$pin:1');
      connected(diagram, 'mcu:$pin', 'pwm_analyzer:D$index');
    }
    connected(diagram, 'mcu:26', 'mcu:27');
    connected(diagram, 'mcu:22', 'mcu:23');
    connected(diagram, 'mcu:26', 'uart_1_analyzer:D0');
    connected(diagram, 'mcu:23', 'uart_2_analyzer:D1');
    connected(diagram, 'mcu:TX', r'$serialMonitor:RX');
    connected(diagram, 'mcu:RX', r'$serialMonitor:TX');
    final String c = await File('${output.path}/main/main.c').readAsString();
    for (final String driverCall in <String>[
      'gpio_set_level(GPIO_NUM_25',
      'gpio_get_level(GPIO_NUM_32)',
      '.gpio_num = GPIO_NUM_18',
      '.gpio_num = GPIO_NUM_19',
      'uart_set_pin(UART_NUM_1, 26, 27',
      'uart_set_pin(UART_NUM_2, 22, 23',
    ]) {
      expect(c, contains(driverCall));
    }
    expect(await File('${output.path}/wokwi-test.yaml').readAsString(),
        await File('example/esp32_wokwi/scenario.yaml').readAsString());
  });

  test('scenario uses current pin assertions and the generated button ID',
      () async {
    final EspIdfProject project = await generateEsp32WokwiExample(output);
    final YamlMap scenario =
        loadYaml(await File('${output.path}/wokwi-test.yaml').readAsString())
            as YamlMap;
    expect(scenario['version'], 1);
    final YamlList steps = scenario['steps'] as YamlList;
    final List<YamlMap> pinChecks = steps
        .cast<YamlMap>()
        .where((YamlMap step) => step.containsKey('expect-pin'))
        .map((YamlMap step) => step['expect-pin'] as YamlMap)
        .toList();
    expect(pinChecks, hasLength(2));
    expect(pinChecks.map((YamlMap check) => check['value']), <int>[1, 0]);
    for (final YamlMap check in pinChecks) {
      expect(check['part-id'], 'mcu');
      expect(check['name'], '25');
      expect(check.containsKey('expected'), isFalse);
      expect(check.containsKey('pin'), isFalse);
    }
    final List<YamlMap> controls = steps
        .cast<YamlMap>()
        .where((YamlMap step) => step.containsKey('set-control'))
        .map((YamlMap step) => step['set-control'] as YamlMap)
        .toList();
    expect(controls, hasLength(2));
    expect(controls.map((YamlMap control) => control['value']), <int>[1, 0]);
    final Map<String, Object?> diagram =
        jsonDecode(await project.wokwiDiagram.readAsString())
            as Map<String, Object?>;
    for (final YamlMap control in controls) {
      expect(control['control'], 'pressed');
      expect(control['part-id'], 'button_32');
      expect(parts(diagram).map((Map<String, Object?> part) => part['id']),
          contains(control['part-id']));
    }
  });

  test('diagram schema and component pin endpoints match the board reference',
      () {
    final Map<String, Object?> diagram =
        const WokwiDiagramGenerator().generate(createEsp32WokwiProgram());
    const Map<String, Set<String>> componentPins = <String, Set<String>>{
      'board-esp32-devkit-c-v4': <String>{
        '3V3',
        'EN',
        'VP',
        'VN',
        '34',
        '35',
        '32',
        '33',
        '25',
        '26',
        '27',
        '14',
        '12',
        'GND.1',
        '13',
        'D2',
        'D3',
        'CMD',
        '5V',
        'GND.2',
        '23',
        '22',
        'TX',
        'RX',
        '21',
        'GND.3',
        '19',
        '18',
        '5',
        '17',
        '16',
        '4',
        '0',
        '2',
        '15',
        'D1',
        'D0',
        'CLK',
      },
      'wokwi-led': <String>{'A', 'C'},
      'wokwi-resistor': <String>{'1', '2'},
      'wokwi-pushbutton': <String>{'1.l', '1.r', '2.l', '2.r'},
      'wokwi-logic-analyzer': <String>{
        'GND',
        'D0',
        'D1',
        'D2',
        'D3',
        'D4',
        'D5',
        'D6',
        'D7'
      },
    };
    final Map<String, Set<String>> endpoints = <String, Set<String>>{
      r'$serialMonitor': <String>{'TX', 'RX'},
    };
    for (final Map<String, Object?> part in parts(diagram)) {
      expect(componentPins, contains(part['type']));
      final String id = part['id']! as String;
      expect(endpoints, isNot(contains(id)));
      endpoints[id] = componentPins[part['type']]!;
      expect(part['attrs'], isA<Map<String, String>>());
    }
    expect(diagram['version'], 1);
    for (final List<Object?> wire in wires(diagram)) {
      expect(wire, hasLength(4));
      expect(wire[2], isA<String>());
      expect(wire[3], isA<List<String>>());
      for (final Object? endpoint in wire.take(2)) {
        final List<String> name = (endpoint! as String).split(':');
        expect(name, hasLength(2));
        expect(endpoints[name.first], contains(name.last), reason: '$endpoint');
      }
    }
    expect(
        jsonEncode(diagram),
        jsonEncode(
            const WokwiDiagramGenerator().generate(createEsp32WokwiProgram())));
  });

  test('input buttons honor up/down/none and VP/VN aliases', () async {
    final EspIdfProject project = await const EspIdfProjectGenerator().generate(
        const FirmwareProgram(name: 'inputs', operations: <FirmwareOperation>[
          ConfigureDigitalInput(32, pull: PinPull.up),
          ConfigureDigitalInput(33, pull: PinPull.down),
          ConfigureDigitalInput(34),
          ConfigureDigitalInput(36),
          ConfigureDigitalInput(39),
        ]),
        output);
    final Map<String, Object?> diagram =
        jsonDecode(await project.wokwiDiagram.readAsString())
            as Map<String, Object?>;
    connected(diagram, 'button_32:2.l', 'mcu:GND.1');
    connected(diagram, 'button_33:2.l', 'mcu:3V3');
    connected(diagram, 'mcu:3V3', 'pull_34:1');
    connected(diagram, 'pull_34:2', 'mcu:34');
    connected(diagram, 'mcu:VP', 'button_36:1.l');
    connected(diagram, 'mcu:VN', 'button_39:1.l');
    expect(parts(diagram).map((Map<String, Object?> p) => p['id']),
        isNot(contains('pull_32')));
    expect(parts(diagram).map((Map<String, Object?> p) => p['type']),
        isNot(contains('wokwi-hc-sr04')));
  });

  test('all eight PWM pins have distinct probe channels and LEDs', () async {
    final List<int> pins = <int>[2, 4, 5, 12, 13, 14, 15, 18];
    final EspIdfProject project = await const EspIdfProjectGenerator().generate(
        FirmwareProgram(name: 'eight_pwm', operations: <FirmwareOperation>[
          for (final int pin in pins) ConfigurePwmOutput(pin),
        ]),
        output);
    final Map<String, Object?> diagram =
        jsonDecode(await project.wokwiDiagram.readAsString())
            as Map<String, Object?>;
    for (int index = 0; index < pins.length; index++) {
      connected(diagram, 'mcu:${pins[index]}', 'pwm_analyzer:D$index');
      expect(parts(diagram).map((Map<String, Object?> p) => p['id']),
          contains('pwm_led_${pins[index]}'));
    }
  });

  test('Wokwi opt-out leaves native C and CMake unchanged', () async {
    final Directory without = Directory('${output.path}/without');
    final Directory withWokwi = Directory('${output.path}/with');
    await const EspIdfProjectGenerator()
        .generate(FirmwareProgram.blink(), without, includeWokwi: false);
    await const EspIdfProjectGenerator()
        .generate(FirmwareProgram.blink(), withWokwi);
    for (final String path in <String>[
      'CMakeLists.txt',
      'main/CMakeLists.txt',
      'main/main.c',
      'sdkconfig.defaults',
      'flint_program.json',
    ]) {
      expect(await File('${without.path}/$path').readAsString(),
          await File('${withWokwi.path}/$path').readAsString());
    }
    expect(await File('${without.path}/wokwi.toml').exists(), isFalse);
    expect(await File('${without.path}/diagram.json').exists(), isFalse);
  });

  for (final String path in <String>['diagram.json', 'wokwi.toml']) {
    test('preserves existing $path before any project writes', () async {
      await File('${output.path}/$path').writeAsString('user circuit');
      await expectLater(
          const EspIdfProjectGenerator()
              .generate(FirmwareProgram.blink(), output),
          throwsA(isA<HardwareException>()));
      expect(await File('${output.path}/$path').readAsString(), 'user circuit');
      expect(await File('${output.path}/main/main.c').exists(), isFalse);
    });
  }

  test('CAM basic I/O keeps chip target but uses a generic virtual DevKit',
      () async {
    final EspIdfProject project = await const EspIdfProjectGenerator().generate(
        FirmwareProgram.blink(pin: 33, target: BoardTarget.esp32Cam), output);
    expect(project.target, 'esp32_cam');
    expect(project.idfTarget, 'esp32');
    final Map<String, Object?> diagram =
        jsonDecode(await project.wokwiDiagram.readAsString())
            as Map<String, Object?>;
    expect(parts(diagram).first['type'], 'board-esp32-devkit-c-v4');
    connected(diagram, 'mcu:33', 'resistor_led_33:1');
  });

  test('legacy bundle still exports its languages and corrected ESP32 diagram',
      () async {
    await const FirmwareBundleExporter()
        .exportToDirectory(FirmwareProgram.blink(), output);
    for (final String name in <String>[
      'main.py',
      'sketch.cpp',
      'main.c',
      'ros2_node.py',
      'diagram.json',
    ]) {
      expect(await File('${output.path}/$name').length(), greaterThan(0));
    }
    expect(await File('${output.path}/wokwi.toml').exists(), isFalse);
  });
}
