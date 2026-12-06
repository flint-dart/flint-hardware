# ESP32 backend milestone results

Date: 2026-10-10. Host: Windows, Dart 3.11.0.

This is the earlier native-backend milestone snapshot. The subsequent
[Wokwi integration report](esp32_wokwi.md) records the current 95-test result,
seven integration skips, new simulation workflow and remaining verification
gates. Native/virtual/physical execution remain unverified.

## Native build and DevKit continuation

The [DevKit runbook](esp32_devkit_runbook.md) records the expanded toolchain
search, exact Windows install/activation and build/flash procedures, a safer
bench pin plan, phase expectations, and the entirely unperformed hardware
checklist. No usable ESP-IDF installation was found; a fresh CLI build failed
before compilation. COM3/COM4 were identified as Bluetooth ports, not board
evidence. No CMake/driver fix is claimed without compiler diagnostics.

This continuation adds the generation-only
[DevKit example](../example/esp32_devkit_validation.dart), three
[fixture tests](../test/backend/esp32_devkit_validation_test.dart), and two
cases in the native compile matrix. No library/CLI API changed. Pre-Wokwi
status is 68 Dart tests passed, five native builds skipped, analyzer clean;
generated C compilation blocked, flashing and physical execution unperformed.

## Delivered behavior

The existing Dart authoring API and `FirmwareProgram` IR remain the entry
points. The ESP-IDF backend now validates resource/capability constraints and
generates C for digital output, sampled/logged digital input, independent PWM
channels, and UART 1/2. No Rust, Dart FFI, or compiler frontend was introduced.
Existing public constructors and method signatures are preserved; stricter
validation intentionally rejects previously accepted invalid or placeholder
programs. The generic target profile metadata remains unchanged.

```mermaid
flowchart LR
    D["Dart host: FirmwareBuilder / IR constructors"] --> I["FirmwareProgram IR"]
    I --> V["ESP32 target, operation and resource validation"]
    V --> C["ESP-IDF project and native C"]
    C --> B["Installed idf.py + native compiler"]
    B --> F["Bootloader, partition table and application binaries"]
    F --> H["Flash and execute on physical ESP32"]
```

Only the Dart, validation, and code-generation stages were exercised here.
The native build stage could not run because `idf.py` was unavailable. The
physical stages were not exercised. A restricted Dart compiler frontend is
still long-term work and is not represented as an existing stage above.

### Functional lowering versus placeholders

Before this milestone, GPIO writes and input setup used real driver calls.
PWM also called LEDC, but all outputs collided on channel/timer 0, ignored
resolution, and clamped invalid duties. Input reads and UART firmware
operations were absent. Camera, model loading, BLE, and mesh emitted only logs.

The current generator assigns PWM channels and shares compatible timers,
honors resolution, validates clock/divider feasibility, and handles full duty
with `ledc_stop(..., 1)` to avoid the 20-bit counter overflow. Later duty updates
re-enable PWM. Input and UART read operations invoke drivers and log samples;
they do not return application values. UART writes support literal byte arrays,
with framing/pins/buffer sizes validated. ESP-IDF call failures are checked.

Camera, AI, BLE, mesh, and ESP32-S3 now fail explicitly. Classic ESP32 and
ESP32-CAM basic I/O are accepted, and both build against chip target `esp32`.
UART 0/GPIO 1/3 are reserved for logs; CAM GPIO 16 is reserved for PSRAM.

The CLI adds `--example=io`, catches asynchronous validation/toolchain errors,
and uses the project's chip target for ESP-IDF. Other generators/exporters
reject the new input-read/UART operations instead of silently dropping them.

## Changed files

### Implementation

| File | Change |
| --- | --- |
| [esp32_firmware.dart](../lib/src/backends/esp32/esp32_firmware.dart) | Existing project/toolchain adapter retained; delegates validation/lowering, declares driver dependencies/version bounds, adds `idfTarget`, narrows missing-executable detection |
| [esp32_program.dart](../lib/src/backends/esp32/esp32_program.dart) | Internal ESP32 validation, resource allocation and C lowering extracted and improved |
| [firmware_program.dart](../lib/src/compiler/firmware_program.dart) | Additive `ReadDigitalInput`, `ConfigureUart`, `WriteUart`, `ReadUart` IR and JSON serialization |
| [firmware_builder.dart](../lib/src/compiler/firmware_builder.dart) | Additive `uart`, `readDigital`, `writeUart`, `readUart`; copied builder TX payloads |
| [firmware_validation.dart](../lib/src/compiler/firmware_validation.dart) | Recursive unsupported-I/O guard for existing exporters/backends |
| [flint_hardware_cli.dart](../lib/src/cli/flint_hardware_cli.dart) | I/O template/options, target routing, caught async/parser errors, accurate availability messages |
| [pico_sdk_generator.dart](../lib/src/backends/pico_sdk/pico_sdk_generator.dart) | Guard only; no new Pico lowering |
| [zephyr_generator.dart](../lib/src/backends/zephyr/zephyr_generator.dart) | Guard only; no new Zephyr lowering |
| [c_emitter.dart](../lib/src/emitters/c_emitter.dart) | Guard only |
| [cpp_emitter.dart](../lib/src/emitters/cpp_emitter.dart) | Guard only |
| [micropython_emitter.dart](../lib/src/emitters/micropython_emitter.dart) | Guard only |
| [ros2_python_emitter.dart](../lib/src/emitters/ros2_python_emitter.dart) | Guard only |

### Tests

- [esp32_validation_test.dart](../test/backend/esp32_validation_test.dart):
  pin/resource conflicts, target/placeholder rejection, operation ordering,
  loop structure, pulls, PWM ranges/timer/channel limits/endpoints, UART ranges,
  string escaping, unsupported exporter guards, invalid overwrite preservation.
- [esp32_golden_test.dart](../test/backend/esp32_golden_test.dart): exact generated
  artifact comparison, normalizing line endings only.
- [flint_hardware_cli_test.dart](../test/cli/flint_hardware_cli_test.dart):
  generation, argument/error handling, chip target routing, failure exit codes.
- [firmware_builder_test.dart](../test/unit/firmware_builder_test.dart):
  additive I/O API, serialization, and copying of TX data.
- [esp32_programs.dart](../test/support/esp32_programs.dart): shared combined I/O
  and CAM fixtures for golden and real-toolchain tests.
- [esp32_build_test.dart](../test/integration/esp32_build_test.dart): five opt-in
  real ESP-IDF build tests; require nonempty app/bootloader/partition artifacts.

Eight checked-in golden artifacts were added:

- `test/goldens/esp32/blink/main/main.c`
- `test/goldens/esp32/peripherals/CMakeLists.txt`
- `test/goldens/esp32/peripherals/sdkconfig.defaults`
- `test/goldens/esp32/peripherals/flint_program.json`
- `test/goldens/esp32/peripherals/main/CMakeLists.txt`
- `test/goldens/esp32/peripherals/main/main.c`
- `test/goldens/esp32/cam/flint_program.json`
- `test/goldens/esp32/cam/main/main.c`

### Documentation

- [README.md](../README.md): explicit ESP32 implementation/verification status.
- [esp32.md](esp32.md): operation matrix, limits, API/CLI use, source map,
  build-test instructions, and detailed unperformed physical tests.
- This milestone report. The original architecture review was left intact as
  the pre-milestone investigation.

## Verification results

| Check | Result |
| --- | --- |
| Baseline `dart test` | 38 passed |
| Final `dart test` | 68 passed, 5 skipped, 0 failed; all pre-existing tests still pass |
| `dart analyze` | No issues found |
| Golden tests | Blink, full peripheral project, and CAM firmware/manifest passed |
| `git diff --check` | Passed |
| `doctor` | ESP-IDF unavailable on PATH |
| Actual CLI I/O build attempt | Project generated; build returned `toolchainUnavailable` |
| Real ESP-IDF compile tests | Skipped; not a compilation success |
| Physical tests, flashing, monitor | Not performed |

The generated reviewable project is in `build/esp32_io_milestone/` (ignored
build output). No binaries were produced. CLI test stubs validate process
arguments/failure handling only; they are not evidence of native compilation.
The generated component requires ESP-IDF 5.x >= 5.4 (intended releases 5.4/5.5)
and CMake >= 3.22; those versions have not been build-verified in this session.

To run the real-toolchain tests in an activated ESP-IDF terminal:

```powershell
$env:FLINT_ESP_IDF_BUILD = '1'
dart test test/integration/esp32_build_test.dart --concurrency=1
```

## Limitations and next steps

The detailed [physical test plan](esp32.md#required-physical-tests) remains
unperformed. It covers boot/strapping, initial GPIO levels, pull behavior,
multi-channel PWM frequency/duty/independence/full-duty resume, both UARTs and
framing/traffic/timeouts, scheduler and memory behavior, and CAM/PSRAM wiring.
No hardware validation is claimed.

Read operations log data only; IR values, conditions, receive processing,
interrupts, I2C/SPI/ADC, camera/AI/radios and ESP32-S3 remain outside this
milestone. UART event queues/flow control and error recovery are absent.
Writes can block; reads/logging affect scheduling and throughput. Forever
iterations incur one additional tick and delays are not precise timing APIs.
Chip pin sets do not replace module/board schematics; DevKit PSRAM variants
may reserve additional pins. Public APIs are preserved, while rejection of
invalid/unsupported programs is an intentional behavior change.
Consumers with exhaustive switches over the sealed `FirmwareOperation` type
must handle the four new variants.

1. Run the five compile cases on pinned ESP-IDF 5.4 and 5.5 in CI, then
   investigate compatibility with 6.x separately.
2. Execute and record the physical test plan before calling the backend
   hardware-validated; use captures and firmware hashes as evidence.
3. Add board manifests and IR values/conditional operations so Dart-authored
   programs can use input/UART data in control logic rather than just logging.
4. Add remaining peripherals incrementally with capability checks, golden
   output, real toolchain builds, and explicit hardware evidence. Introduce
   the restricted Dart frontend only after these IR contracts are ready.
