# ESP32 Wokwi verification audit and typed IR recommendations

**Historical snapshot:** The discovery/launch results in this audit predate
tool installation. See the [latest execution verification](esp32_execution_verification.md)
for actual native builds and current blockers. The implementation audit and
proposed typed IR design below remain applicable; proposed APIs are not implemented.

Date: 2026-10-10. Repository: `flint/flint_hardware`. Host: Windows PowerShell,
Dart 3.11.0. This is a new verification attempt using the existing integration,
not another Wokwi implementation.

## Outcome

**The goal of proving that Flint firmware compiles and runs in Wokwi remains
blocked.** ESP-IDF, Wokwi CLI and a configured Wokwi token are unavailable in
the checked environment. Actual launch attempts failed before a compiler or
simulator could execute. No compiler compatibility or firmware behavior is
claimed from successful source generation, Dart tests, or skipped integration
tests.

| Stage | Result in this audit | Evidence |
| --- | --- | --- |
| Source/configuration generation | PASS | Existing `example/esp32_wokwi.dart` generated a fresh project; tests and independent TOML parse passed |
| Dart tests | PASS | 95 passed, 7 skipped, 0 failed |
| Static analysis | PASS | `dart analyze`: no issues |
| Native ESP-IDF compilation | BLOCKED; compiler did not run | Actual build command could not locate `idf.py`; no ELF or flash images exist |
| Wokwi registry lint | BLOCKED; linter did not run | Actual `wokwi --lint` command reported missing `wokwi-cli` |
| Simulator execution | BLOCKED; simulator did not run | Actual scenario command reported missing `wokwi-cli`; credentials and build artifacts are also absent |
| Firmware flashing | NOT PERFORMED | No flash command executed |
| Physical validation | NOT PERFORMED | No board execution or electrical/serial measurement evidence |

Only documentation was changed in this continuation. Existing exporters,
generators, public APIs, diagrams, scenarios and tests were preserved. A new
ignored project directory was produced by the existing example. No toolchain
installation, global environment change, Rust, FFI or Dart frontend was added.

## Existing integration audit

### Export-only versus native execution

| Existing entry point | Actual implementation | Verification boundary |
| --- | --- | --- |
| [FirmwareBundleExporter.exportToDirectory](../lib/src/emitters/wokwi_bundle_exporter.dart) | Calls language emitters and writes `main.py`, `sketch.cpp`, generic `main.c`, `ros2_node.py`, `diagram.json` | Does not compile or invoke Wokwi; generic C is not the ESP-IDF project backend |
| [FirmwareBuilder.exportBundle](../lib/src/compiler/firmware_builder.dart) | Builds IR and delegates to that exporter | Its comment says "compiles", but the implementation only exports source |
| [CLI `_simulate`](../lib/src/cli/flint_hardware_cli.dart) | Exports the legacy blink bundle and prints manual online instructions | Explicitly prints that no compilation/simulation started |
| [EspIdfProjectGenerator.generate](../lib/src/backends/esp32/esp32_firmware.dart) | Validates IR, writes native C/CMake/manifest and optional Wokwi configuration | Generates source/configuration only, not an executable |
| [EspIdfToolchain.build](../lib/src/backends/esp32/esp32_firmware.dart) | Runs `idf.py -DIDF_TARGET=esp32 build` in the generated project | A real external build path; successful execution requires the installed compiler/framework |
| [WokwiToolchain.run](../lib/src/wokwi/wokwi_toolchain.dart) and CLI `_wokwi` | Verify prerequisites, load generated manifest name, invoke Wokwi on the built project | Real compiled-artifact simulation path; no implicit compilation |
| [Native Wokwi integration test](../test/integration/esp32_wokwi_test.dart) | Checks tool/token availability, generates the example, runs real lint, real ESP-IDF build, then real Wokwi scenario and checks captures | Not a stub test, but skips before execution when prerequisites are absent |
| [SimulatedBoard](../lib/src/backends/simulator/simulated_board.dart) | Dart in-memory GPIO/PWM/UART and sensor simulation | Not a virtual ESP32, native firmware runner, or `FirmwareProgram` interpreter |

Thus the repository is not limited to exporting diagrams: a real native
execution adapter/test exists. However, **existence of that adapter is not
evidence that it has ever successfully executed this firmware**.

```mermaid
flowchart LR
    D["Dart host builder"] --> I["FirmwareProgram IR"]
    I --> V["Existing ESP32 validation/lowering"]
    V --> C["ESP-IDF C project"]
    V --> W["Wokwi diagram + TOML"]
    C --> B["idf.py + actual ESP-IDF compiler"]
    B --> F["ELF + flasher_args.json + flash images"]
    F --> S["Optional Wokwi execution"]
    W --> S
    F --> H["Separate physical flash/execution"]
```

The C-generation stages ran. The build and execution stages could not run.

### Diagram, examples and configuration

[generateEsp32WokwiDiagram](../lib/src/emitters/wokwi_esp32_diagram.dart) already
uses `board-esp32-devkit-c-v4`, deterministic component IDs, routing arrays,
resistors, pull-aware buttons, UART 0 serial-monitor wiring, up to eight PWM
probe channels and separate data-UART loopbacks/analyzers. GPIO 36/39 map to
`VP`/`VN`; the console uses `TX`/`RX`. These agree with the inspected
[published board definition](https://raw.githubusercontent.com/wokwi/wokwi-boards/main/boards/esp32-devkit-c-v4/board.json).
The native caller validates capabilities and pin ownership before writes.
Direct legacy diagram generation is not equivalent to native validation.

The existing [ESP32 Wokwi example](../example/esp32_wokwi.dart) is the correct
native smoke fixture. It uses:

| Function | Existing pins/settings | Circuit/test intent |
| --- | --- | --- |
| Digital output | GPIO 25 | Green LED through 1 kohm; low/high phases |
| Digital input | GPIO 32, internal pull-up | Ground-switching button `button_32`; released 1, pressed 0 |
| PWM A | GPIO 18, 1 kHz, 10 bits | Blue LED and `pwm_analyzer:D0`; duty 0, 0.5, constant high, 0.25 |
| PWM B | GPIO 19, 1 kHz, 10 bits | Blue LED and `pwm_analyzer:D1`; duty 0.75 throughout |
| UART 1 | TX 26 -> RX 27, 115200 8N1 | Binary loopback `00 01 55 aa fe ff` |
| UART 2 | TX 22 -> RX 23, 115200 8N1 | Binary loopback `10 20 80 ff` |
| Console | UART 0 TX/RX | Separate phase/input/UART logs |

The [scenario](../example/esp32_wokwi/scenario.yaml) uses `expect-pin` fields
`part-id`, `name`, `value`, matching the inspected
[CLI parser](https://raw.githubusercontent.com/wokwi/wokwi-cli/main/packages/cli/src/scenario/ExpectPinCommand.ts).
It presses/releases the button and waits for the input and UART payload logs.
The button currently does not control the LED; the firmware's LED sequence is
unconditional.

[wokwi_robot_demo.dart](../example/wokwi_robot_demo.dart) instead calls
`exportBundle`, includes BLE/mesh descriptors, and prints online instructions.
It is not the compiled ESP-IDF verification example. BLE/mesh are explicitly
rejected by the native ESP32 backend. Its exported descriptors/logs do not
establish working wireless firmware.

The generator already references the full flash metadata, not just the
application binary:

```toml
[wokwi]
version = 1
firmware = "build/flasher_args.json"
elf = "build/flint_wokwi_io.elf"
```

An independent `tomllib` parse succeeded. Generated CMake says
`project(flint_wokwi_io)`, the manifest says `projectName: flint_wokwi_io` and
`idfTarget: esp32`, and defaults set `CONFIG_IDF_TARGET="esp32"`. The ELF path
therefore agrees with the expected CMake application name. Wokwi documents
this layout and resolves flash image paths relative to `flasher_args.json`.
[ESP-IDF artifact configuration](https://docs.wokwi.com/vscode/esp-idf).
**The referenced build files do not exist yet; matching names is not build
verification.**

### Tests and uncovered behavior

[Generation tests](../test/backend/esp32_wokwi_test.dart) verify diagram schema,
component/pin endpoints, firmware/wire agreement, pull modes, all eight PWM
probes, scenario fields, normalized output names, no-overwrite protection and
native-only opt-out. [Golden tests](../test/backend/esp32_golden_test.dart)
compare generated C/CMake/manifest output and blink diagram/TOML.

[Adapter tests](../test/unit/wokwi_toolchain_test.dart) and
[CLI tests](../test/cli/wokwi_cli_test.dart) use explicitly labelled
[fake processes/artifacts](../test/support/wokwi_fakes.dart). They establish
argument routing, preflight checks and failure handling, not compiled C or
simulator behavior. Timeout exit 42 is not converted to success.

The six-case [native build suite](../test/integration/esp32_build_test.dart)
requires real nonempty ELF/flasher metadata, application, bootloader and
partition-table binaries. Its Wokwi example case already exists; none was added.

| Behavior | What the existing real scenario/test checks if run | Result now |
| --- | --- | --- |
| GPIO output | High/low serial messages and actual GPIO 25 pin assertions | NOT RUN |
| GPIO input | Button press/release and logged input 0/1 | NOT RUN |
| UART 1/2 | Receive counts and exact binary payload hex logs | NOT RUN |
| PWM | Configures two channels and requires a nonempty VCD file | NOT RUN; no frequency/duty assertion currently exists |

**Audit gap:** a nonempty VCD is not proof of PWM duty, frequency, pin selection,
channel independence or full-duty resume. Follow-up waveform checks should
resolve VCD hierarchy/channel IDs, ignore startup/phase boundaries, measure
several stable periods on GPIO 18 and 19, check constant low/high windows and
the resumed 25 percent waveform, and use a stated timing/quantization tolerance.
Log simulator phase timing alongside the capture. Wokwi's analyzer records
digital changes, but a capture must actually be examined.
[Analyzer reference](https://docs.wokwi.com/parts/wokwi-logic-analyzer).
No synthetic waveform would validate this firmware.

Other limits remain: default inner `build/` paths only; artifact presence checks
do not bind binaries to the current source or parse edited TOML; CAM uses a
generic DevKit circuit, not a physical CAM model; loopback is not external-peer
or sustained-throughput coverage. Physical pin safety, loading, startup
glitches, debounce and electrical timing are separate checks.

## Environment and actual command evidence

Discovery covered current PATH, Process/User/Machine environment, persisted
tool PATH entries, usual Espressif/framework locations, Windows uninstall
registrations, VS Code settings/extensions, and filename searches under
`C:\Users\Aim` (excluding AppData), `C:\src`, `D:\eulogia-tech` and `D:\hardware`.
No usable tools were found in this scope; a custom installation elsewhere is
not ruled out. No stored credentials were printed or searched in source files.

| Required prerequisite | Observed blocker |
| --- | --- |
| ESP-IDF 5.4/5.5 | `idf.py` and `idf.ps1` absent from PATH; no activation variables/configured tool paths; usual installation directories absent; no installer/settings match found |
| Native build tools | CMake, Ninja and `xtensa-esp32-elf-gcc` absent from PATH; existing `C:\Python314\python.exe` alone is not the framework/toolchain |
| Alternate build environment | Docker unavailable on PATH; `wsl --list --quiet` explicitly reports WSL not installed |
| Wokwi CLI | `wokwi-cli` absent from PATH; usual user binary absent; no filename match in searched roots |
| Wokwi credentials | `WOKWI_CLI_TOKEN` absent/empty in Process, User and Machine scopes; no authentication or account validity test was possible |
| VS Code simulator alternative | No matching installed Wokwi extension in the checked user extension directory; no extension execution was attempted |

Fresh, untouched output:

```text
build/esp32_wokwi_verification_20261010_53475397/
```

Actual commands and outcomes:

```text
dart run example/esp32_wokwi.dart build/esp32_wokwi_verification_20261010_53475397
  Generated source/configuration successfully; explicitly reports generation only.

# From that generated project directory:
cmd /d /c idf.py -DIDF_TARGET=esp32 build
  'idf.py' is not recognized as an internal or external command.

# From the package root, targeting that project:
dart run flint_hardware:flint_hardware wokwi --project=<project> --lint
  HardwareException(toolchainUnavailable): Could not execute wokwi-cli.

dart run flint_hardware:flint_hardware wokwi --project=<project> --timeout-ms=20000 --scenario=wokwi-test.yaml --fail-text="Guru Meditation Error" --serial-log=serial.log --vcd=signals.vcd
  HardwareException(toolchainUnavailable): Could not execute wokwi-cli.
```

No CMake/compiler/linker was reached. No `build/flasher_args.json`, application
ELF, flash image, `serial.log` or `signals.vcd` exists in that fresh project.
Both integration flags were explicitly enabled and the existing integration
suite was rerun: **0 passed, 7 skipped**, with missing-`idf.py` diagnostics.
That is not simulation or compilation success.

Source/configuration SHA-256 fingerprints, not firmware fingerprints:

| Generated file | SHA-256 |
| --- | --- |
| `main/main.c` | `022C7570FA8B99F13FBB6801B14225B68BD465493AD881315BBF177948CEA6DD` |
| `diagram.json` | `F26212F5D4B46C941AD1B673FCAE07722AF49FD2D0398DC5C21126BDE9A6D370` |
| `wokwi.toml` | `C36D5A2D804F99F93EE9C8BAA2410C4A23455FE9E6D9A44A1D2B254CE1BD4445` |
| `wokwi-test.yaml` | `E005F1B87A35CA28381A5E770FD5DF140C816B6F0D602C188408F01A18A0751E` |

The generated scenario hash also matches the existing source scenario hash.

## Unblock the existing workflow

Use the already-written [installation/activation instructions](esp32_wokwi.md#install-prerequisites)
and [first simulation commands](esp32_wokwi.md#run-the-first-simulation), rather
than adding another exporter or runner.

1. Install ESP-IDF 5.4 or 5.5 plus managed Python, Xtensa tools, CMake and Ninja
   via the [official Windows installer](https://dl.espressif.com/dl/esp-idf/).
   Activate the selected framework with its installed shell shortcut or
   `export.ps1` in the same terminal that runs Dart. Check both `idf.py --version`
   and `cmd /d /c idf.py --version`; a PowerShell-only alias is insufficient.
   [Windows setup](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/windows-setup.html),
   [install/export scripts](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/windows-setup-update.html).
2. Install Wokwi CLI from [official releases](https://github.com/wokwi/wokwi-cli/releases),
   name the Windows executable `wokwi-cli.exe`, and add its directory to that
   terminal's PATH. Confirm `wokwi-cli --version`. The existing guide also
   documents the official installer. [CLI installation](https://docs.wokwi.com/wokwi-ci/cli-installation).
3. Obtain a token from the [Wokwi CI dashboard](https://wokwi.com/dashboard/ci),
   set `WOKWI_CLI_TOKEN` locally without committing/logging it, and ensure
   network/service access. [Credential and CLI requirements](https://docs.wokwi.com/wokwi-ci/cli-usage).
4. Build the fresh generated example using `idf.py -DIDF_TARGET=esp32 build`.
   Stop on diagnostics; require ELF, all flash images and metadata. Do not
   invoke Flint CLI `build` on this custom example: it regenerates a built-in
   example and overwrites the project. Do not fake binaries or use a host-only
   C syntax check as an ESP-IDF compile result.
5. Run existing lint/scenario commands. Preserve the native build log, exact
   tool versions, artifact hashes, serial log and VCD. Require actual scenario
   assertions to complete; reaching a timeout is not a pass. Wokwi's default
   timeout code is 42. [CLI result options](https://docs.wokwi.com/wokwi-ci/cli-usage).
6. Run the existing seven-case opt-in suite on separately activated 5.4 and
   5.5 environments, and qualify PWM waveforms. Only afterward use the
   [physical checklist](esp32_devkit_runbook.md#hardware-checklist-all-unperformed).

## Typed values and control flow: recommendation, not implementation

### Current IR boundary

[FirmwareOperation](../lib/src/compiler/firmware_program.dart) is a sealed
statement hierarchy with JSON serialization. `RepeatForever` contains a
statement list. `ReadDigitalInput` and `ReadUart` have no destination/value;
they only sample/consume and log in
[Esp32Program._emitOperations](../lib/src/backends/esp32/esp32_program.dart).
`WriteDigitalOutput`, `SetPwmDutyFraction` and `WriteUart` take literals.

[FirmwareLoopContext.readDigital/readUart](../lib/src/compiler/firmware_builder.dart)
return `void`. `FirmwareBuilder.loop` executes its Dart callback on the host
once to record statements. An ordinary Dart `if` in that callback is a host
construction-time decision, not a condition evaluated on the ESP32.

Existing sensor classes do not close this gap:
[Hcsr04Sonar](../lib/src/drivers/hc_sr04_sonar.dart) converts a supplied integer
duration to distance but does not measure a native echo pulse;
[Dht22Sensor](../lib/src/drivers/dht22_sensor.dart) and
[Mpu6050Imu](../lib/src/drivers/mpu6050_imu.dart) are descriptors/data models,
not ESP-IDF acquisition operations. `FirmwareBuilder.sonar` configures two
GPIOs; `dht22` configures an input; `imu` currently returns a descriptor without
adding bus operations. The Dart
[RobotStateMachine](../lib/src/robotics/robot_state_machine.dart) stores host
callbacks/streams and is not lowered into firmware. None should be mistaken
for existing sensor-dependent firmware control flow.

### Small additive design

Keep the current builder and C backend. Add a typed expression layer and
structured statements alongside the existing literal/logging operations.
The names below are proposed, not existing APIs:

| Proposed IR element | Semantics |
| --- | --- |
| `FirmwareExpr<T>`, `FirmwareValue<T>` | Expression/result handles with explicit firmware type tags and stable IDs; not Dart runtime sensor values |
| Typed literals and `ValueRef<T>` | Begin with boolean and `DigitalLevel`; then explicitly sized signed/unsigned integers and selected numeric representations |
| `SampleDigitalInput(pin, resultId)` | One effectful read at this statement's position; bind a snapshot used by subsequent pure expressions |
| Typed comparisons, logical not/and/or | Produce boolean conditions; define operand compatibility and short-circuit semantics |
| `IfElse(condition, thenOperations, elseOperations)` | Both branch bodies recorded on the host; one branch selected on the device |
| `SetDigitalValue` / later `SetPwmDutyValue` | Dynamic typed outputs; preserve existing literal setters and validation |
| Later bounded UART/sensor result nodes | Explicit status, value/count and bounded storage; absence/failure is not a valid zero sensor measurement |

Do not overload Dart equality to try to return an IR condition: it produces
a Dart `bool`. Prefer explicit expression methods such as `eq`, `lt`, `and`.
Keep reads out of expressions so repeated references do not resample inputs.

Proposed first example, **not executable with the current API**:

```dart
firmware.loop((loop) {
  final level = loop.sampleDigital(32); // Proposed FirmwareValue<DigitalLevel>.
  loop.ifThen(
    level.eq(DigitalLevel.low),
    thenBody: (block) => block.setDigital(25, DigitalLevel.high),
    elseBody: (block) => block.setDigital(25, DigitalLevel.low),
  );
  loop.delay(const Duration(milliseconds: 20));
});
```

The equivalent native behavior is a local GPIO sample and a C `if/else` inside
the existing forever loop. No on-device Dart callback, Rust or frontend is
needed. Setup continues to declare the LED/input once outside branches/loops.

### Semantics and validation before sensors

- Preserve `readDigital`/`readUart` logging semantics and literal setters. Add
  new methods/result nodes rather than changing existing return types or
  silently changing their behavior. Maintain existing manifest/IR output for
  legacy programs; version the schema when new nodes need new readers.
- Validate type tags as well as Dart generics. Dart `int` alone does not specify
  native width. Define bounds, conversions, division-by-zero and overflow
  policy; do not inherit C signed-overflow behavior. Choose fixed-point or
  explicit float precision/finite checks for each numeric use case.
- Enforce unique result IDs, program ownership, declaration before use and
  lexical scope. Start with immutable iteration-local values; branch-local
  results do not escape. Later persistent variables require explicit setup
  initialization and typed assignments. Analyze definite assignment across
  branches rather than treating one branch's definitions as global.
- Continue whole-program capability/resource validation before any writes.
  Peripheral setup remains outside branches/loops; dynamic outputs still
  require declared pins/channels. Conditions do not bypass target limits.
- Dynamic duty needs an explicit checked-range or clamp operation. Reject
  invalid constants as today; do not silently clamp arbitrary values or pass
  NaN/out-of-range counts into LEDC. Preserve full-duty/resume handling.
- Bound buffers and waits. A UART result needs count, status and safe indexing
  of only received bytes; it is not an unbounded Dart list. Sensor results
  need validity/error/timeout semantics, units, and later sample age/staleness
  policy. Invalid or stale inputs must lead to explicit safe control behavior.
- Initially allow only structured `IfElse` inside the existing `RepeatForever`.
  Avoid arbitrary jumps, recursion or data-dependent busy loops. Keep scheduler
  yielding and a bounded sampling/poll interval; plan debounce and hysteresis
  as explicit state/timing behavior, not simulator settings.

### Components to extend later

| Existing component | Necessary additive work |
| --- | --- |
| [firmware_program.dart](../lib/src/compiler/firmware_program.dart) | Typed value/expression/result nodes, structured branches, serializable IDs/types/children |
| [firmware_builder.dart](../lib/src/compiler/firmware_builder.dart) | Result-producing reads and branch-recording block contexts; retain existing APIs |
| [esp32_program.dart](../lib/src/backends/esp32/esp32_program.dart) | Type/scope/definite-assignment checks, bounded result storage and expression/branch C lowering; keep existing resource allocation |
| [firmware_validation.dart](../lib/src/compiler/firmware_validation.dart) and other emitters/backends | Recursively visit both branches; explicitly reject new nodes until supported, including nested unsupported operations |
| [Wokwi diagram generator](../lib/src/emitters/wokwi_esp32_diagram.dart) | Reuse GPIO declarations unchanged for the button proof; add explicit sensor-to-part metadata only when an actual native sensor operation exists |
| [Simulator backend](../lib/src/backends/simulator/simulated_board.dart) / tests | Reuse existing controllers for deterministic tests if adding an IR evaluator; this evaluator does not exist today and is not an ESP32 substitute |
| ESP-IDF project/CLI/Wokwi adapter | Reuse existing artifact pipeline; no replacement compiler or duplicate simulator runner needed |

A generic IR visitor may become useful once branch traversal repeats, but the
first change should stay small. Do not infer a sonar, DHT or I2C driver from a
bare GPIO declaration. Add one actual native acquisition implementation at a
time, with explicit resources, bounded timing and typed result conversion.
Host helper functions accepting ordinary Dart values cannot automatically
operate on firmware expression handles.

### Practical roadmap and acceptance gates

1. **Prove the existing firmware first.** Resolve the environment blockers,
   compile the current fixture on 5.4/5.5, execute the existing scenario and
   qualify both PWM traces. Capture evidence tied to real binary hashes.
2. **Add digital sample values and `IfElse`.** Keep the existing example intact
   and add a button-controls-LED example only when this new functionality is
   implemented. Test both branches, one sample per iteration, type errors,
   scope/ownership errors and unsupported-backend rejection. Require native
   compilation and real Wokwi pin assertions for pressed and released states.
3. **Add bounded state and numeric expressions.** Test initialization, dynamic
   duty checks, comparisons/conversions, debounce/hysteresis, scheduler progress
   and safe fallback conditions. Add waveform assertions using real captures,
   not just log or file-presence checks.
4. **Add one sensor path with validity and units.** Implement its native read
   and typed conversion, timeout/error result and fail-safe branch. Test known
   normal/threshold/failure samples in an applicable virtual fixture, then
   physical sensor wiring, timing and calibration. Existing sensor descriptors
   are not implementations and do not authorize a blanket sensor-support claim.

Typed values/control flow can be added entirely through the current Dart
builder -> IR -> ESP-IDF C architecture. These are recommendations only;
the missing toolchain/simulator credentials must be resolved before any claim
of verified native or sensor-dependent operation.
