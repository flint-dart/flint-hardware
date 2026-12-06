import '../compiler/firmware_program.dart';
import '../gpio/gpio.dart';

/// Test circuit for classic ESP32 GPIO, LEDC and UART declarations.
/// Native callers validate the program before generating its circuit.
Map<String, Object?> generateEsp32WokwiDiagram(FirmwareProgram program) {
  final List<Map<String, Object?>> parts = <Map<String, Object?>>[
    <String, Object?>{
      'type': 'board-esp32-devkit-c-v4',
      'id': 'mcu',
      'top': 0,
      'left': 0,
      'attrs': <String, String>{},
    },
  ];
  final List<List<Object>> connections = <List<Object>>[];
  void connect(String from, String to, String color) {
    connections.add(<Object>[from, to, color, <String>[]]);
  }

  void part(String type, String id, int top, int left,
      [Map<String, String> attrs = const <String, String>{}]) {
    parts.add(<String, Object?>{
      'type': type,
      'id': id,
      'top': top,
      'left': left,
      'attrs': attrs,
    });
  }

  // DevKitC header names differ from GPIO numbers for these four pins.
  String gpio(int pin) => 'mcu:${switch (pin) {
        1 => 'TX',
        3 => 'RX',
        36 => 'VP',
        39 => 'VN',
        _ => '$pin',
      }}';
  connect('mcu:TX', r'$serialMonitor:RX', 'green');
  connect('mcu:RX', r'$serialMonitor:TX', 'green');

  int row = 0;
  int pwmChannel = 0;
  final Set<String> configured = <String>{};
  void led(int pin, {required bool pwm}) {
    final String id = '${pwm ? 'pwm_led' : 'led'}_$pin';
    final String resistor = 'resistor_$id';
    part('wokwi-led', id, row * 90, 340,
        <String, String>{'color': pwm ? 'blue' : 'green'});
    part('wokwi-resistor', resistor, row * 90 + 35, 240,
        <String, String>{'value': '1000'});
    connect(gpio(pin), '$resistor:1', pwm ? 'blue' : 'green');
    connect('$resistor:2', '$id:A', pwm ? 'blue' : 'green');
    connect('$id:C', 'mcu:GND.1', 'black');
    row++;
  }

  for (final FirmwareOperation operation in program.operations) {
    switch (operation) {
      case ConfigureDigitalOutput(:final int pin):
        if (configured.add('output:$pin')) led(pin, pwm: false);
      case ConfigureDigitalInput(:final int pin, :final PinPull pull):
        if (!configured.add('input:$pin')) continue;
        final String id = 'button_$pin';
        part('wokwi-pushbutton', id, row * 90, 340,
            <String, String>{'color': 'green', 'bounce': '0'});
        connect(gpio(pin), '$id:1.l', 'green');
        connect('$id:2.l', pull == PinPull.down ? 'mcu:3V3' : 'mcu:GND.1',
            pull == PinPull.down ? 'red' : 'black');
        if (pull == PinPull.none) {
          final String resistor = 'pull_$pin';
          part('wokwi-resistor', resistor, row * 90 + 35, 240,
              <String, String>{'value': '10000'});
          connect('mcu:3V3', '$resistor:1', 'red');
          connect('$resistor:2', gpio(pin), 'green');
        }
        row++;
      case ConfigurePwmOutput(:final int pin):
        if (!configured.add('pwm:$pin')) continue;
        led(pin, pwm: true);
        if (pwmChannel == 0) {
          part('wokwi-logic-analyzer', 'pwm_analyzer', 0, 650);
          connect('pwm_analyzer:GND', 'mcu:GND.1', 'black');
        }
        if (pwmChannel < 8) {
          connect(gpio(pin), 'pwm_analyzer:D$pwmChannel', 'blue');
        }
        pwmChannel++;
      case ConfigureUart(:final int port, :final int txPin, :final int rxPin):
        if (!configured.add('uart:$port')) continue;
        final String id = 'uart_${port}_analyzer';
        part('wokwi-logic-analyzer', id, port * 150, 650,
            <String, String>{'channelNames': 'TX,RX,D2,D3,D4,D5,D6,D7'});
        connect(gpio(txPin), gpio(rxPin), 'orange');
        connect(gpio(txPin), '$id:D0', 'orange');
        connect(gpio(rxPin), '$id:D1', 'yellow');
        connect('$id:GND', 'mcu:GND.1', 'black');
      default:
        break;
    }
  }
  return <String, Object?>{
    'version': 1,
    'author': 'Flint Hardware',
    'editor': 'wokwi',
    'parts': parts,
    'connections': connections,
  };
}
