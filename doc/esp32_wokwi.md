# ESP32 Wokwi integration report and first simulation

Date: 2026-10-10. Host: Windows PowerShell, Dart 3.11.0.

**Historical snapshot:** The tool-unavailable results below predate installation.
See the [latest native build and execution verification](esp32_execution_verification.md)
for installed tools, real native build results and the remaining simulation gate.
The generation, activation and first-simulation procedures below still apply.

The subsequent [verification audit and typed IR recommendations](esp32_wokwi_verification.md)
recheck this existing workflow, record fresh build/simulator launch attempts
and precise blockers, and propose additive control-flow work. This guide
remains the installation and first-simulation runbook.

**Implemented and tested: project/configuration generation and the optional host
adapter. Not verified: native compilation, Wokwi execution, flashing, or physical
operation.** ESP-IDF and Wokwi CLI were unavailable on this machine. Nothing in
this report is a claim that the generated firmware boots or operates correctly.

## Verification results

| Gate | Actual result | Evidence and boundary |
| --- | --- | --- |
| Dart tests | PASS: 95 passed, 7 skipped, 0 failed | `dart test --reporter=expanded`; existing tests and native C/CMake goldens pass |
| Static analysis | PASS: no issues | `dart analyze` |
| Source/configuration generation | PASS | Fresh example generated; JSON wiring, YAML scenario, normalized ELF path and overwrite/opt-out behavior tested |
| Independent TOML parse | PASS | Python standard-library `tomllib` parsed the fresh example's configuration; not Wokwi validation |
| Real ESP-IDF compilation | NOT RUN / toolchain unavailable | Six build cases explicitly enabled and skipped before compilation because `idf.py` could not execute |
| Real Wokwi diagram lint | NOT RUN / CLI unavailable | Actual Flint `wokwi --lint` invocation reported `toolchainUnavailable` |
| Virtual firmware execution | NOT RUN / prerequisites unavailable | Actual Flint `wokwi --scenario=...` could not execute Wokwi; enabled integration test skipped before generation/build/simulation |
| Firmware flashing | NOT PERFORMED | No flash command executed |
| Physical hardware validation | NOT PERFORMED | No board execution, electrical measurements, or physical serial captures |

There are six opt-in native build tests and one opt-in simulation test. Enabling
both flags and running `dart test test/integration --concurrency=1
--reporter=expanded` produced **0 passed, 7 skipped**. This is prerequisite
detection, not successful build or simulation evidence.

Current-shell `Get-Command` did not resolve `idf.py`, `wokwi-cli`, CMake, Ninja,
or `xtensa-esp32-elf-gcc`. No `IDF*`, `ESP_IDF*`, or `WOKWI*` environment variables
were present. The usual Espressif install directories, `%USERPROFILE%\.espressif`
and `%USERPROFILE%\.wokwi\bin\wokwi-cli.exe` did not provide tools. No matching
Wokwi VS Code extension was found in the checked user extension directory.
The [DevKit runbook](esp32_devkit_runbook.md) records the broader ESP-IDF search
and identifies the previously listed COM3/COM4 as Bluetooth ports, not board
evidence. A custom installation elsewhere remains possible.

Fresh generation was exercised with:

```powershell
dart run example/esp32_wokwi.dart build/esp32_wokwi_review_20261010_v2
```

That ignored output directory contains source, configuration and a scenario,
not an ELF, flash images, simulation log, or VCD. Use a fresh directory rather
than older `build/` artifacts, which can contain obsolete generator output.

## Architecture and inspection findings

```mermaid
flowchart TD
    D["Dart host: FirmwareBuilder"] --> I["FirmwareProgram IR"]
    I --> V["Existing ESP32 capability / pin / resource validation"]
    V --> C["Native ESP-IDF C + CMake + sdkconfig.defaults"]
    V --> W["diagram.json + wokwi.toml"]
    C --> B["Installed ESP-IDF 5.4 / 5.5: idf.py build"]
    B --> F["Real flasher_args.json + bootloader / partition / app binaries + project ELF"]
    F --> S["Optional Wokwi CLI / VS Code virtual ESP32"]
    W --> S
    F --> H["Separate idf.py flash / monitor on a physical ESP32"]
    S --> E["Virtual assertions + serial.log + signals.vcd"]
```

The Dart host constructs the existing IR. The existing backend lowers it into
C driver calls; ESP-IDF remains the compiler/linker and flash tool. Wokwi
consumes compiled artifacts and a circuit. It neither replaces ESP-IDF nor
compiles Dart. There is no new Dart frontend, Rust backend, FFI layer, or
on-device Dart runtime in this change.

Before this integration, `FirmwareBundleExporter.exportToDirectory` and CLI
`simulate` exported separate MicroPython/Arduino/generic C/ROS 2 templates plus
a diagram. They did not run a native build or a simulator. The ESP32 exporter
already selected DevKitC, but used strings instead of routing arrays, wired
outputs without resistors, inferred sonar from generic inputs and servos from
low-frequency PWM, and had no data-UART circuit. The native ESP-IDF generator
did not produce Wokwi configuration.
The legacy exports remain available; their CLI output now explicitly labels
them as template generation, not execution. Use the new `wokwi` command for
the native workflow. Non-ESP32 legacy templates are not newly qualified here.

## Implementation and changed files

The working tree already contained the earlier GPIO/PWM/UART milestone. This
table identifies the Wokwi changes, not unrelated earlier edits.

| Source file | Relevant functions / changes |
| --- | --- |
| [esp32_firmware.dart](../lib/src/backends/esp32/esp32_firmware.dart) | `EspIdfProjectGenerator.generate` now emits Wokwi files by default; optional `includeWokwi: false` retains native-only generation. `EspIdfProject` adds `applicationElf`, `flasherArguments`, `wokwiDiagram`, `wokwiConfiguration` getters. Manifest gains additive `projectName`. |
| [wokwi_esp32_diagram.dart](../lib/src/emitters/wokwi_esp32_diagram.dart) | `generateEsp32WokwiDiagram` creates a deterministic classic ESP32 DevKit circuit directly from the configured IR pins, with resistors, buttons, console, PWM probes and data-UART loopbacks. |
| [wokwi_bundle_exporter.dart](../lib/src/emitters/wokwi_bundle_exporter.dart) | `WokwiDiagramGenerator.generate` reuses the ESP32 diagram implementation; legacy wire routing becomes an array. Existing exporter methods/files remain. |
| [wokwi_toolchain.dart](../lib/src/wokwi/wokwi_toolchain.dart) | New optional `WokwiToolchain.version`, `lint`, `run` and `WokwiCommandResult`. Uses an external executable, checks prerequisites/artifacts, preserves failures and applies a host deadline. |
| [flint_hardware_cli.dart](../lib/src/cli/flint_hardware_cli.dart) | Additive `wokwi` command and optional injectable toolchain. `_wokwi` reads the generated manifest's normalized project name; old manifests request regeneration. Existing build/flash/monitor commands retain their APIs. |
| [flint_hardware.dart](../lib/flint_hardware.dart) | Exports the new optional adapter. |
| [esp32_wokwi.dart](../example/esp32_wokwi.dart) | `createEsp32WokwiProgram`, `generateEsp32WokwiExample`, and generation-only `main`. |
| [scenario.yaml](../example/esp32_wokwi/scenario.yaml) | Ordered LED pin assertions, button press/release and UART binary receive checks; copied into the example as `wokwi-test.yaml`. |
| [pubspec.yaml](../pubspec.yaml) | Explicit test-only YAML parser dependency; no new production dependency. |
| [esp32_wokwi_test.dart](../test/backend/esp32_wokwi_test.dart) | 11 generation/schema/mapping/scenario/API-preservation tests. |
| [wokwi_toolchain_test.dart](../test/unit/wokwi_toolchain_test.dart) | 11 adapter tests: arguments, token/artifact checks, malformed metadata, unsupported target, missing CLI, failure codes and stalled-process termination. |
| [wokwi_cli_test.dart](../test/cli/wokwi_cli_test.dart) | Five CLI tests for routing, missing tools, lint-before-build, nonzero results and unbuilt firmware. |
| [wokwi_fakes.dart](../test/support/wokwi_fakes.dart) | Clearly labelled fake executable and fake build files for host unit tests only. |
| [esp32_golden_test.dart](../test/backend/esp32_golden_test.dart) | Adds blink diagram/TOML goldens. Existing native C/CMake goldens are unchanged; peripheral/CAM manifest goldens gain `projectName`. |
| [blink goldens](../test/goldens/esp32/blink/) | New `diagram.json` and `wokwi.toml`. |
| [peripheral manifest golden](../test/goldens/esp32/peripherals/flint_program.json), [CAM manifest golden](../test/goldens/esp32/cam/flint_program.json) | Add normalized `projectName`; existing native driver code is unchanged. |
| [esp32_build_test.dart](../test/integration/esp32_build_test.dart) | Adds the Wokwi I/O firmware to the native build matrix; verifies nonempty ELF/flasher metadata as well as flash images. Missing ESP-IDF produces explicit skips. |
| [esp32_wokwi_test.dart](../test/integration/esp32_wokwi_test.dart) | Opt-in real lint/build/simulation, serial assertions and VCD capture requirement. No fake toolchain is used in this test. |
| [README](../README.md), [ESP32 guide](esp32.md), [milestone report](esp32_milestone.md), [DevKit runbook](esp32_devkit_runbook.md), this report | Native simulation entry point, setup, verification boundaries and updated/current versus historical status. |

Validation still occurs before filesystem writes in `Esp32Program`. Native
generation rejects unsupported operations/targets and invalid pin claims.
The default no-overwrite policy now includes both Wokwi files, protecting an
existing circuit before any project writes. Explicit `overwrite: true`, used
by CLI `build`, replaces generated Wokwi files too: keep customized circuits
separately or regenerate into fresh directories. `includeWokwi: false` omits
new Wokwi writes; it does not delete files already present.

### Configuration and pin mapping

The example writes exactly:

```toml
[wokwi]
version = 1
firmware = "build/flasher_args.json"
elf = "build/flint_wokwi_io.elf"
```

The ELF stem is the same normalized name used by CMake `project(...)`, not the
output directory name. These files are references to future ESP-IDF outputs;
generation does not create substitutes. Wokwi's ESP-IDF configuration loads
the flash images/offsets from `flasher_args.json`, with image paths relative
to that metadata file's directory. This preserves the actual bootloader and
partition layout, unlike loading only the application binary.
[Wokwi ESP-IDF configuration](https://docs.wokwi.com/vscode/esp-idf).

`diagram.json` uses `board-esp32-devkit-c-v4`, unique component IDs, and
four-element connections whose fourth item is a routing array. Special header
names are mapped from GPIO 1/3/36/39 to `TX`/`RX`/`VP`/`VN`; native validation
reserves 1/3 for the console. The endpoint tests use the published board pin
reference. [Diagram format](https://docs.wokwi.com/diagram-format),
[DevKitC board definition](https://raw.githubusercontent.com/wokwi/wokwi-boards/main/boards/esp32-devkit-c-v4/board.json).

| Example function | GPIO / connection | Expected behavior, not observed here |
| --- | --- | --- |
| Digital LED | 25 -> 1 kohm -> green LED anode; cathode -> GND | Low/high following the four phases |
| Button input | 32 with internal pull-up -> button `1.l`; `2.l` -> GND | Released reads 1; pressed reads 0; bounce disabled in the virtual component |
| PWM A | 18 -> 1 kohm -> blue LED -> GND; `pwm_analyzer:D0` | 1 kHz, 10-bit, 0 / 50 / constant-high / 25 percent |
| PWM B | 19 -> 1 kohm -> blue LED -> GND; `pwm_analyzer:D1` | 1 kHz, 10-bit, 75 percent throughout; independent channel on a shared timer |
| UART 1 | TX 26 wired to RX 27; analyzer D0 TX / D1 RX | 115200 8N1, loopback `00 01 55 aa fe ff` |
| UART 2 | TX 22 wired to RX 23; analyzer D0 TX / D1 RX | 115200 8N1, loopback `10 20 80 ff` |
| Log console | UART 0 board TX/RX wired to serial monitor RX/TX | Phase, GPIO sample and UART receive logs; separate from data UARTs |

For other valid IR programs, each output/PWM declaration gets its own LED and
series resistor. Input pull-up buttons switch to ground; pull-down buttons
switch to 3V3; no-pull inputs get an external 10 kohm pull-up and ground button
so they do not float in this test circuit. Each configured data UART receives
a self-loopback and analyzer, not an external peer. Up to eight PWM declarations
map to distinct D0-D7 analyzer inputs. Analyzers share board ground. These are
test-circuit choices, not general peripheral inference.

The example repeats `zero`, `half`, `full`, `resume`, with a 500 ms delay per
phase, plus UART waits and the backend's scheduler tick. Button samples are
logged only: pressing it does **not** control the LED. The current IR has no
read-value/conditional branch representation. UART reads consume data and log
it; they do not produce an application value.

Wokwi documents GPIO, UART and LEDC models for classic ESP32, but model support
does not establish compatibility of this firmware/SDK combination.
[ESP32 simulator support](https://docs.wokwi.com/guides/esp32).
Logic analyzers expose D0-D7 and record VCD; signal measurements must inspect
the captured channels rather than infer PWM correctness from LED brightness.
[Logic analyzer reference](https://docs.wokwi.com/parts/wokwi-logic-analyzer).

The scenario uses `expect-pin: {part-id, name, value}` according to the current
[CLI implementation](https://raw.githubusercontent.com/wokwi/wokwi-cli/main/packages/cli/src/scenario/ExpectPinCommand.ts).
Its documentation example used `expected`, which the inspected implementation
does not read. YAML regression coverage checks the actual fields and button
IDs. The automation API is still labelled alpha; record/pin your CLI version
when the first real run is qualified.
[Automation scenarios](https://docs.wokwi.com/wokwi-ci/automation-scenarios).

## Install prerequisites

### ESP-IDF 5.4 / 5.5

Follow the [Windows installation and activation runbook](esp32_devkit_runbook.md#install-and-activate-esp-idf).
Use the official [Espressif installer](https://dl.espressif.com/dl/esp-idf/),
select a 5.4 or 5.5 framework and ESP32 tools, and use its managed Python,
CMake, Ninja and Xtensa toolchain. The proposed pinned matrix is
[v5.4.4](https://github.com/espressif/esp-idf/releases/tag/v5.4.4) and
[v5.5.5](https://github.com/espressif/esp-idf/releases/tag/v5.5.5), not a claim
that these were installed or compiled here.

For an existing framework, activate it in the same PowerShell process that
launches Dart (replace the framework path if different):

```powershell
Set-Location C:\Espressif\frameworks\esp-idf-v5.5.5
. .\export.ps1
Get-Command idf.py,cmake,ninja,xtensa-esp32-elf-gcc
idf.py --version
cmd /d /c idf.py --version
Set-Location D:\eulogia-tech\flint\flint_hardware
dart run flint_hardware:flint_hardware doctor
```

If framework tools are missing, run its `install.ps1 esp32` first, then export.
Alternatively launch the installer's ESP-IDF PowerShell/Command Prompt shortcut.
A PowerShell-only alias is not enough for Flint's child process; the CMD probe
must resolve the tool too. Separate ordinary terminals do not inherit an
activation performed afterward. [Windows setup](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/windows-setup.html),
[install/export scripts](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/windows-setup-update.html).

### Wokwi CLI or VS Code

For CLI, download the Windows binary from
[official releases](https://github.com/wokwi/wokwi-cli/releases), rename it
`wokwi-cli.exe`, and put its directory on PATH in the activated ESP-IDF terminal.
Alternatively review and use the official PowerShell installer:

```powershell
iwr https://wokwi.com/ci/install.ps1 -useb | iex
Get-Command wokwi-cli
wokwi-cli --version
```

These are setup instructions, not commands executed during this milestone.
Linux/macOS installation is covered by the
[official CLI installation guide](https://docs.wokwi.com/wokwi-ci/cli-installation).
Obtain a token from the [Wokwi CI dashboard](https://wokwi.com/dashboard/ci)
and set `WOKWI_CLI_TOKEN` locally in the process that launches Dart/Wokwi.
Never commit the token, include it in generated files, or publish it in logs.
Lint can run without compiled firmware or a token, but normally fetches board
definitions from the registry. Simulation requires working credentials and
network access. [CLI usage](https://docs.wokwi.com/wokwi-ci/cli-usage).

The inspected CLI uploads diagram, firmware and ELF to the simulation service;
review that data boundary before using proprietary firmware. Unit-test stub
tokens and fake binaries are not credentials or build artifacts.
[CLI simulation implementation](https://raw.githubusercontent.com/wokwi/wokwi-cli/main/packages/cli/src/commands/simulate.ts).

For interactive use, install **Wokwi for VS Code**, activate its license with
F1 -> **Wokwi: Request a new License**, then open the generated ESP-IDF folder
as the workspace after building it. Use F1 -> **Wokwi: Start Simulator**. This
extension can use the same generated configuration without the Flint CLI
adapter. CLI token setup and extension license setup are separate.
[VS Code setup](https://docs.wokwi.com/vscode/getting-started).
No `idf-wokwi` extension, ESP-IDF 6.x, Arduino or PlatformIO migration is needed.

## Run the first simulation

### Generate and build

In an activated ESP-IDF terminal, from the Flint package root:

```powershell
Set-Location D:\eulogia-tech\flint\flint_hardware
dart pub get
$runId = [guid]::NewGuid().ToString('N').Substring(0, 8)
$project = Join-Path $PWD "build\esp32_wokwi_$runId"
dart run example/esp32_wokwi.dart $project
if ($LASTEXITCODE -ne 0) { throw 'Generation failed.' }
Push-Location $project
try {
    idf.py -DIDF_TARGET=esp32 build
    if ($LASTEXITCODE -ne 0) { throw 'Native build failed; do not simulate.' }
    Get-Item build\flasher_args.json,build\flint_wokwi_io.elf,build\flint_wokwi_io.bin,build\bootloader\bootloader.bin,build\partition_table\partition-table.bin
    Get-FileHash build\flint_wokwi_io.elf,build\flint_wokwi_io.bin,build\bootloader\bootloader.bin,build\partition_table\partition-table.bin
} finally {
    Pop-Location
}
```

Do not use CLI `build` to compile this custom example directory: that command
generates its built-in `blink` or `io` program, overwriting the example. Build
this generated project with `idf.py` as above. Keep the default inner `build/`
directory; a custom `idf.py -B ...` needs manually adjusted TOML and is not
supported by the adapter's artifact checks.

### Lint and execute

After the build succeeds and `WOKWI_CLI_TOKEN` is set:

```powershell
dart run flint_hardware:flint_hardware wokwi --project=$project --lint
if ($LASTEXITCODE -ne 0) { throw 'Diagram lint failed.' }
dart run flint_hardware:flint_hardware wokwi --project=$project --timeout-ms=20000 --scenario=wokwi-test.yaml --fail-text="Guru Meditation Error" --serial-log=serial.log --vcd=signals.vcd
if ($LASTEXITCODE -ne 0) { throw 'No passing simulation result.' }
Get-Content (Join-Path $project 'serial.log')
Get-Item (Join-Path $project 'signals.vcd')
```

Or run Wokwi directly from the generated directory:

```powershell
Push-Location $project
try {
    wokwi-cli lint .
    if ($LASTEXITCODE -ne 0) { throw 'Diagram lint failed.' }
    wokwi-cli . --timeout 20000 --scenario wokwi-test.yaml --fail-text "Guru Meditation Error" --serial-log-file serial.log --vcd-file signals.vcd
    if ($LASTEXITCODE -ne 0) { throw 'Simulation failed or timed out.' }
} finally {
    Pop-Location
}
```

The adapter does not build automatically. It requires nonempty configuration,
diagram, ELF, application binary, flasher metadata and every metadata-referenced
flash image before launching simulation. Missing tools/token/files fail with
setup guidance. It preserves Wokwi's nonzero results; it does not set
`--timeout-exit-code=0`. Wokwi uses simulation milliseconds, and reaching its
timeout normally returns 42. A scenario must actually finish its assertions
to produce passing evidence. [Timeout and assertion options](https://docs.wokwi.com/wokwi-ci/cli-usage).
The host process also has a separate two-minute wall-clock deadline; it can
fail even if twenty virtual seconds have not elapsed. Dart callers may set
`WokwiToolchain(processTimeout: ...)` for a deliberately longer run.

Interactive VS Code checks: watch the green LED; press/release the button and
inspect input logs; inspect both PWM probe signals and each UART loopback.
Save serial/VCD evidence and tool versions. Nonempty VCD alone does not prove
PWM frequency, duty, independence or correct channel scope.

## Reproduce automated checks

From the package root, with installed tools available to child processes:

```powershell
dart analyze
dart test
$env:FLINT_ESP_IDF_BUILD = '1'
$env:FLINT_WOKWI_RUN = '1'
try {
    dart test test/integration --concurrency=1 --reporter=expanded
    if ($LASTEXITCODE -ne 0) { throw 'Integration tests failed.' }
} finally {
    Remove-Item Env:\FLINT_ESP_IDF_BUILD -ErrorAction SilentlyContinue
    Remove-Item Env:\FLINT_WOKWI_RUN -ErrorAction SilentlyContinue
}
```

For POSIX: `FLINT_ESP_IDF_BUILD=1 FLINT_WOKWI_RUN=1 dart test test/integration
--concurrency=1 --reporter=expanded` after activating ESP-IDF and exporting the
token. All seven integration cases must **pass, not skip**, to establish both
build-matrix and smoke-simulation success. Repeat under separately activated
5.4 and 5.5 environments with fresh build directories; record exact patch
versions and the CLI version. An available but failing compiler is a failure,
not a missing-tool skip.

The real simulation test generates the example, runs real lint, builds via
ESP-IDF, executes its scenario, checks LED/input and both binary UART logs,
rejects `ESP_ERROR_CHECK failed`, and requires VCD capture. PWM measurement
is not automated. Integration projects/captures are temporary and deleted
after the test; use the persistent manual workflow for retained diagnostic
evidence. The unit/CLI tests use stubs to exercise orchestration; their passing
results do not count as native compilation or virtual firmware execution.

## Remaining limitations and next steps

- No native compiler/linker diagnostics are available yet. Intended 5.4/5.5
  compatibility, chip startup, SDK clock configuration and peripheral behavior
  remain unverified until real builds and runs complete.
- No automatic source-to-binary freshness/hash binding exists. Artifact
  presence checks do not prove a real ELF or a current build. Always rebuild
  after IR changes and retain hashes/configuration with captured evidence.
- Only the existing classic ESP32 backend is integrated. CAM basic I/O gets a
  generic virtual DevKit circuit, not an ESP32-CAM board/camera/PSRAM model.
  ESP32-S3 and other native targets remain outside this workflow.
- UART loopback is not an external-peer, flow-control, event-queue, overflow
  or sustained-throughput test. Other framing/baud modes still need coverage.
- The smoke scenario checks digital output/input and binary UART receive.
  Two PWM channels and probes are generated, but frequency/duty/independence
  still require actual VCD assertions or manual measurement, including full
  duty followed by resumed PWM. Simulator wall-clock speed is not physical
  timing evidence.
- Button bouncing is disabled for reproducibility, not debounced in firmware.
  No-pull input circuits intentionally add an external pull-up. Neither models
  floating-wire behavior, electrical loading, startup glitches or unsafe wiring.
- Pin choices avoid common flash/strap/console/PSRAM conflicts for the proposed
  classic DevKit example, but still require the actual board schematic and
  voltage/current checks. A generated diagram is not a certified wiring plan.
- Read operations only log; unsupported IR peripherals/operations remain
  rejected. Camera, AI, BLE, mesh, a Dart frontend and Rust are not added.
- CLI/service/registry availability and the alpha scenario API are external
  dependencies. No minimum Wokwi version has been empirically qualified here;
  pin the version that passes the first real workflow.

Next: install/activate the pinned ESP-IDF matrix and Wokwi, obtain local
credentials, run the real seven-case checks, and resolve actual failures with
regression tests. Then qualify both PWM channels from VCD and retain firmware
hashes plus logs. Only afterward flash an identified DevKit and execute the
unchecked [physical test checklist](esp32_devkit_runbook.md#hardware-checklist-all-unperformed),
including pin safety, GPIO levels/pulls, PWM timing, UART peers, logging and
load testing. A virtual pass does not close physical hardware validation.
