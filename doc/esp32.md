# ESP32 native firmware backend

## Current support

Flint generates ESP-IDF C projects from the existing `FirmwareProgram` IR.
Developers construct that IR in Dart with `FirmwareBuilder` or operation
constructors. The host executes the builder; ESP-IDF compiles the generated C.
Dart does not execute on the ESP32. This milestone adds no Rust, FFI, or Dart
source compiler frontend.

Classic ESP32 DevKit and AI-Thinker ESP32-CAM basic I/O are accepted. Both use
ESP-IDF chip target `esp32`; the manifest retains the distinct board identifier.
ESP32-S3 and non-ESP32 targets are rejected by this backend rather than using
classic ESP32 pin assumptions.

| Operation | Previous generation | Current generation |
| --- | --- | --- |
| `ConfigureDigitalOutput`, `WriteDigitalOutput` | Real GPIO driver calls | Checked driver calls; initial latch loaded before output enable |
| `ConfigureDigitalInput` | Real setup, no read operation; incomplete pull handling | Explicit pull mode; input-only pins reject internal pulls |
| `ReadDigitalInput` | Absent | `gpio_get_level` sample logged on-device |
| `ConfigurePwmOutput`, `SetPwmDutyFraction` | Real LEDC calls, but every pin used channel/timer 0 and fixed 10-bit resolution | Distinct channels; compatible settings share timers; requested resolution honored |
| `ConfigureUart`, `WriteUart`, `ReadUart` | Absent | Driver install, framing, routing, binary writes, bounded reads logged as hex |
| `FirmwareDelay`, `RepeatForever` | FreeRTOS delay/loop; sub-tick delays could become zero | Positive waits use at least one tick; every forever iteration ends with one extra tick |
| `FirmwareLog` | Unescaped C string insertion | Escaped UTF-8 literal passed through a fixed `%s` format |
| Camera, TFLite, BLE, mesh operations | Only success-sounding logs, no implementation | `unsupportedCapability` error; no generated project |

Input/UART reads are diagnostic operations: they consume/sample on the device
and log the result. The IR does not yet represent read values, conditional
branches, callbacks, or a receive-to-transmit pipeline. UART writes use literal
bytes, not the result of a previous read.

This is code generation support, not evidence of execution on a board.

## Host setup

For exact Windows installation/activation, fresh-project build/flash commands,
the controlled DevKit pin plan and an unchecked measurement checklist, use the
[DevKit runbook](esp32_devkit_runbook.md). It also records the toolchain search
and separates Dart, native compilation, flashing and physical verification.

The generated component requires ESP-IDF 5.x >= 5.4 (intended releases: 5.4/5.5)
and CMake >= 3.22. Older releases and 6.x are explicitly rejected pending a
compatibility build matrix. GPIO, LEDC, UART, logging, and FreeRTOS component
dependencies are declared explicitly.

Install ESP-IDF using Espressif's
[Get Started guide](https://docs.espressif.com/projects/esp-idf/en/v5.4/esp32/get-started/index.html).
Activate its environment so `idf.py` is on `PATH`, then run:

```text
dart run flint_hardware:flint_hardware doctor
dart run flint_hardware:flint_hardware build --target=esp32 --example=blink --pin=2
dart run flint_hardware:flint_hardware build --target=esp32 --example=io
dart run flint_hardware:flint_hardware flash --project=build/esp32_blink --port=COM7
dart run flint_hardware:flint_hardware monitor --project=build/esp32_blink --port=COM7
```

`--generate-only` writes a project without invoking ESP-IDF. The CLI still uses
built-in examples, not an arbitrary Dart source file. The `io` example defaults
to output GPIO 2, input GPIO 34, PWM GPIO 18 (5000 Hz, 10 bits), and UART 1 on
TX 17/RX 16 (115200 8N1). Input 34 needs an external pull if its source can float.
DevKit modules with PSRAM may reserve GPIO 16/17; select pins for the actual
module. Overrides: `--input-pin`, `--pwm-pin`, `--frequency-hz`,
`--resolution-bits`, `--uart-port`, `--tx-pin`, `--rx-pin`.

The built-in `io` pin layout is rejected on ESP32-CAM. Construct its program
using the Dart API and the board's basic I/O pins instead.

On Linux a port is commonly `/dev/ttyUSB0`; on macOS it commonly starts with
`/dev/cu.`. The CLI lists candidate serial ports but does not yet prove that a
candidate is an ESP32.

## Dart authoring

Generated ESP-IDF projects also include `diagram.json` and `wokwi.toml` by
default. Wokwi consumes real ESP-IDF outputs; it does not compile Dart or C.
Use `includeWokwi: false` for native-only output. The
[Wokwi integration report and first simulation guide](esp32_wokwi.md) covers
the LED/button, independent PWM and UART example, optional CLI execution,
installation and verification boundaries. Neither native compilation nor
virtual execution has been verified on this machine.

```dart
final firmware = FirmwareBuilder('input_uart');
final input = firmware.digitalInput(34);
final pwm = firmware.pwmOutput(18, frequencyHz: 5000, resolutionBits: 12);
final uart = firmware.uart(1, txPin: 17, rxPin: 16);
firmware.loop((loop) {
  loop.readDigital(input); // Device log, not a Dart value.
  loop.setPwm(pwm, 0.5);
  loop.writeUart(uart, [70, 108, 105, 110, 116, 10]);
  loop.readUart(uart, maxBytes: 64, timeout: Duration(milliseconds: 100));
  loop.delay(Duration(milliseconds: 500));
});
await EspIdfProjectGenerator().generate(firmware.build(), Directory('build/input_uart'));
```

The snippet assumes `dart:io` and `package:flint_hardware/flint_hardware.dart`
imports. New read/UART operations are currently supported only by the ESP-IDF
backend; other generators/exporters explicitly reject them.

## Validation and resource limits

Validation runs before filesystem writes, including when overwriting existing
projects. Invalid programs leave generated files untouched. It checks the
selected target/profile, profile capabilities, implemented operations, pin
ownership, setup order, loop structure, and argument ranges.

- GPIO/PWM/UART pin claims are exclusive. Duplicate configuration is rejected.
- Configuration belongs outside loops. Forever blocks must be nonempty,
  unnested, and last; operations after them are rejected as unreachable.
- PWM uses only eight low-speed channels and four timers. Matching
  `(frequencyHz, resolutionBits)` pairs share a timer. High-speed LEDC is unused.
- PWM accepts 1-20 bits and 1-40000000 Hz only when an APB/REF_TICK divider is
  achievable; ESP-IDF still checks clock configuration on-device.
- Duty must be finite and in `[0, 1]`. Fractions below one are rounded to
  `fraction * (1 << resolutionBits)` and bounded to the largest safe count.
  `1.0` uses `ledc_stop(..., 1)` for constant high without maximum-resolution
  counter overflow; the next `ledc_update_duty` resumes PWM on that channel.
  Fractional duty and frequency remain quantized by hardware.
- UART ports 1/2 support 300-2000000 baud, 5-8 data bits, odd/even/no parity, and
  1/2 stop bits. Hardware flow control and event queues are not generated.
- UART RX ring buffers: 256-16384 bytes. Literal writes: 1-4096 bytes. Read
  chunks: 1-1024 bytes. TX uses no ring buffer and can block until queued to FIFO.
- Delays: 1-60000 whole milliseconds. UART read timeouts: 0-60000 whole
  milliseconds; zero is nonblocking. Positive waits are rounded down to native
  ticks with a minimum of one tick. These are not precise realtime deadlines.
- Checked ESP-IDF driver failures abort through `ESP_ERROR_CHECK`; there is no
  generated recovery policy. Logs can affect throughput and timing.

## Pin policy

The classic ESP32 profile permits output on GPIO 0-5, 12-19,
21-23, 25-27, and 32-33. GPIO 6-11 are normally connected to SPI flash and are
rejected. GPIO 34-39 are input-only. Board variants differ, so future board
manifests must replace broad chip assumptions. The generator further reserves
GPIO 1/3 for the UART 0 log console. Input-only 34/35/36/39 may be read but do
not have internal pull resistors. ESP32-CAM GPIO 16 is additionally rejected as
PSRAM-connected. The ESP32-CAM profile assumes camera and SD-card drivers are
inactive; its exposed GPIOs may overlap SD wiring and boot straps.

GPIO 2 is convenient for the first external LED experiment but is also a
strapping pin on many modules. Keep the LED load weak through the documented
series resistor, disconnect experimental circuits if boot fails, and confirm
your exact DevKit schematic.

## Verification

On 2026-10-10, this milestone was checked with Dart 3.11.0 on Windows.
Dart verification finished with 95 tests passed, seven opt-in integration tests
skipped, and no static analysis issues. Tests cover generation and validation,
including all 38 pre-existing tests. `doctor` found no `idf.py` on PATH; common ESP-IDF install locations
and repository paths were checked, and WSL is not installed. No native ESP-IDF
compilation, Wokwi execution, flashing, monitoring, or physical hardware validation was performed.
An actual fresh `build --example=io --output=build/esp32_cli_verification_20261010` invocation
generated the project and then returned `toolchainUnavailable`.

Compile-only integration tests generate blink, combined peripherals,
ESP32-CAM basic I/O, timed/nonblocking DevKit bench firmware, and the Wokwi I/O
example, invoke the real
`idf.py build`, and require nonempty
application, bootloader, and partition-table binaries. They are opt-in so a
machine without ESP-IDF reports six compile skips instead of claiming successful builds:

```powershell
$env:FLINT_ESP_IDF_BUILD = '1'
dart test test/integration/esp32_build_test.dart --concurrency=1
```

On a POSIX shell:

```sh
FLINT_ESP_IDF_BUILD=1 dart test test/integration/esp32_build_test.dart --concurrency=1
```

CLI tests use a stub executable to verify argument routing and failure handling.
That stub does not compile firmware and is not build-validation evidence.
The seventh integration case performs a real native build and Wokwi smoke
scenario when `FLINT_WOKWI_RUN=1`, Wokwi CLI and its token are available.
Explicitly enabling both integration suites here still produced seven skips,
not any successful compilation or simulation.

## Required physical tests

Record the exact board/module, chip revision, ESP-IDF version, wiring, power
supply, build artifact hashes, instrument captures, and observed results.
The following tests remain unperformed:

1. Boot and flash blink plus I/O firmware on a classic DevKit and ESP32-CAM;
   confirm serial logs, no boot/strap failures, and no watchdog resets.
2. Digital output: measure initial low/high and transitions, including startup
   glitches. Verify electrical levels with the actual LED/load and resistor.
3. Digital input: drive known low/high signals, exercise none/up/down pulls on
   output-capable GPIOs, and external pulls on 34/35/36/39. Confirm logged values.
4. PWM: use an oscilloscope or logic analyzer on concurrent channels with shared
   and distinct timers. Measure 50 Hz, 1 kHz, 5 kHz, requested resolutions, duties
   0/0.5/1 (including constant high and subsequent PWM resume), and independence
   of duty updates. Verify the 20-bit boundary and clock quantization.
5. UART: use TX/RX loopback or a 3.3 V peer on UART 1 and UART 2. Check 8N1 and
   nondefault framing, multiple baud rates, zero/255 payload bytes in 8-bit mode, blocking and
   nonblocking reads, timeout timing, sustained traffic, FIFO/ring-buffer
   overflow, and continued UART 0 log/monitor access.
6. Run no-delay loops and mixed I/O under load. Verify scheduler progress,
   stack/heap margin, UART data loss, and the extra tick's effect on period.
7. On ESP32-CAM, confirm GPIO 16 remains unused, PSRAM/boot stability, GPIO 33
   LED polarity, GPIO 4 flashlight behavior, and routing with SD-card inactive.

Passing compile tests will establish toolchain compatibility only. It will not
close any of these physical tests.

## Source map and references

- [ESP-IDF project/toolchain](../lib/src/backends/esp32/esp32_firmware.dart):
  `EspIdfProjectGenerator.generate`, `EspIdfProject.idfTarget`,
  `EspIdfToolchain.build/flash/monitor`.
- [ESP32 validation/lowering](../lib/src/backends/esp32/esp32_program.dart):
  `Esp32Program`, `_validateOperations`, `_claimPin`, `_emitOperations`.
- [Firmware IR](../lib/src/compiler/firmware_program.dart) and
  [builder](../lib/src/compiler/firmware_builder.dart): new input/UART operations
  and `uart`, `readDigital`, `writeUart`, `readUart` methods.
- [CLI](../lib/src/cli/flint_hardware_cli.dart): `_build`, `_doctor`, async error handling.
- Espressif [GPIO guide](https://docs.espressif.com/projects/esp-idf/en/v5.4/esp32/api-reference/peripherals/gpio.html),
  [LEDC guide](https://docs.espressif.com/projects/esp-idf/en/v5.4/esp32/api-reference/peripherals/ledc.html),
  [UART guide](https://docs.espressif.com/projects/esp-idf/en/v5.4/esp32/api-reference/peripherals/uart.html),
  and [LEDC implementation](https://github.com/espressif/esp-idf/blob/v5.4/components/esp_driver_ledc/src/ledc.c)
  support the driver calls, component dependencies, and divider rules used here.

## Remaining scope

There is no arbitrary Dart compiler, Dart VM on-device, Rust backend, FFI,
value/branching IR, interrupt lowering, I2C/SPI/ADC firmware lowering, camera,
AI, BLE/mesh implementation, OTA, or verified sensor timing. Existing Dart
descriptors and simulator APIs remain available; they do not imply firmware
support. ESP32-S3 needs a real chip-specific profile and generator validation.

Next: run the compile matrix on pinned ESP-IDF releases, perform the physical
tests above, then add IR values/branches and board-specific manifests. A
restricted Dart frontend remains a later stage after the IR is ready.
