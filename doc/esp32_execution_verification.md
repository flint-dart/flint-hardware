# ESP32 native build and Wokwi execution verification

Date: 2026-10-10. Host: Windows PowerShell. This continuation uses the existing
Flint Hardware workflow; it does not add another exporter, change public APIs,
introduce Rust/FFI, or implement a Dart compiler frontend.

## Verification boundaries

This report supersedes the tool-discovery status in the earlier
[Wokwi audit](esp32_wokwi_verification.md). Those reports remain historical
records and useful implementation/runbook references.

| Stage | Observed result |
| --- | --- |
| Source/configuration generation | PASS: existing Wokwi example generated a fresh project |
| Dart tests | PASS: final default suite rerun, 95 passed, 7 opt-in integration skips, 0 failed |
| Static analysis | PASS: final `dart analyze` rerun, no issues found |
| Native ESP-IDF compilation | PASS: all six real integration builds plus the retained Wokwi example build, ESP-IDF 5.5.5 |
| Wokwi diagram lint | Exit 0, with two warnings and one informational diagnostic; not simulator execution |
| Wokwi CLI execution | BLOCKED: no `WOKWI_CLI_TOKEN`; actual Flint launch refused with exit 69 before simulator execution |
| Wokwi VS Code execution | BLOCKED: extension 4.0.0 installed, but user confirmed no editor license currently available; no execution |
| Firmware flashing | NOT PERFORMED |
| Physical execution | NOT PERFORMED; no board or electrical measurement evidence |

The first official Wokwi milestone still requires a real compiled binary,
completed scenario assertions, serial logs and signal captures. Compilation
alone cannot establish boot, runtime peripheral behavior or pin safety.

## Existing implementation audited

```text
Dart example, executed on host
  -> FirmwareBuilder -> FirmwareProgram operations
  -> ESP32 validation and native C emission
  -> generated ESP-IDF C/CMake project + Wokwi circuit/config/scenario
  -> idf.py -> CMake/Ninja -> Xtensa GCC/linker
  -> application ELF/bin + bootloader + partition table + flasher_args.json
  -> Wokwi CLI (CI token) OR VS Code extension (editor license)
  -> virtual ESP32 execution, logs and digital signal captures

Alternative after build: idf.py flash -> physical ESP32 -> separate validation
```

The Dart VM runs the builder on the development computer. The ESP32 receives
native firmware, not Dart source, a Dart runtime, or a Rust binary. This is
IR-to-C generation followed by the external ESP-IDF compiler, not compilation
of arbitrary Dart source.

| Source and functions | Responsibility |
| --- | --- |
| [example/esp32_wokwi.dart](../example/esp32_wokwi.dart), `createEsp32WokwiProgram`, `generateEsp32WokwiExample` | Existing GPIO/PWM/UART program; generate project and copy scenario without overwriting existing files |
| [FirmwareBuilder](../lib/src/compiler/firmware_builder.dart), `build` | Record hardware operations on the host and produce IR |
| [Esp32Program](../lib/src/backends/esp32/esp32_program.dart), constructor, `_validateOperations`, `_requireCapability`, `_claimPin`, `emit`, `_emitOperations` | Validate capabilities/resources; emit real `gpio_*`, `ledc_*`, `uart_*`, FreeRTOS and ESP logging calls |
| [EspIdfProjectGenerator.generate](../lib/src/backends/esp32/esp32_firmware.dart) | Generate C/CMake/SDK defaults/manifest and optional Wokwi files; does not compile |
| [EspIdfToolchain](../lib/src/backends/esp32/esp32_firmware.dart), `build`, `flash`, `monitor` | Invoke real external ESP-IDF processes |
| [generateEsp32WokwiDiagram](../lib/src/emitters/wokwi_esp32_diagram.dart) | Generate board, LEDs/resistors, pull-aware button, console, PWM probes and UART loopbacks from declarations |
| [WokwiToolchain](../lib/src/wokwi/wokwi_toolchain.dart), `lint`, `run`, `_requireFile`, `_run` | Optional CLI adapter; check token/artifacts, run lint/scenario, preserve failures and host deadline |
| [CLI `_wokwi`](../lib/src/cli/flint_hardware_cli.dart) | Load existing project metadata and delegate to the CLI adapter; no implicit build |
| [esp32_build_test.dart](../test/integration/esp32_build_test.dart) | Six opt-in real builds and nonempty ELF/bin/flasher/bootloader/partition assertions |
| [esp32_wokwi_test.dart](../test/integration/esp32_wokwi_test.dart) | Opt-in real build and simulation with GPIO/UART serial assertions and nonempty VCD check |
| [scenario.yaml](../example/esp32_wokwi/scenario.yaml) | Wait for GPIO/UART logs, assert output pin high/low, press/release input button |

Legacy `simulate`/bundle export writes source templates and diagrams only.
`SimulatedBoard` tests are host-side Dart simulation, not execution of Xtensa
firmware. Fake toolchain fixtures are adapter tests, not native build evidence.

## Native integration matrix

The opt-in integration run enabled both `FLINT_ESP_IDF_BUILD=1` and
`FLINT_WOKWI_RUN=1`, with concurrency 1 and the real activated SDK/CLI. This is
separate from the default Dart suite run, whose seven integration skips are
intentional because those flags were not set there.

**Final integration result: 6 passed, 1 skipped, 0 failed, exit 0.** The skipped
case is simulator execution, because the CI token is absent. This is not seven
passing integration cases and does not complete the Wokwi milestone. The actual
integration transcript spans 74 minutes 22 seconds; allow time for full SDK
builds on this host. The retained example was built separately during that run.

| Existing case | Native coverage | Observed result |
| --- | --- | --- |
| `blink` | Classic ESP32 output and delay loop | PASS |
| `peripherals` | Digital inputs including input-only GPIO, independent PWM/timers, UART 1/2 including 7E2 and zero-timeout read emission | PASS |
| `cam` | ESP32-CAM profile GPIO/PWM/UART on the classic ESP32 chip; no camera operations | PASS |
| `devkit_validation` | Pull-up/down/external-pull inputs, three PWM channels/two timer configurations, binary UART 1/2 I/O | PASS |
| `devkit_nonblocking` | Same DevKit operations with zero-timeout UART reads and explicit scheduling delays | PASS |
| `wokwi_io` | Existing LED/button, two PWM channels and two UART loopback program | PASS; independent persistent build also passed |
| Wokwi execution scenario | Native build followed by real simulator GPIO/UART assertions and capture checks | SKIPPED before project generation/build/simulation in this case: CI token absent |

For every passing native case, the existing test checks actual `idf.py` exit 0
and nonempty application ELF/bin, flasher metadata, bootloader image and
partition-table image. These are not fake-tool tests. A successful `cam` case
does not add camera capture support. A successful `devkit_nonblocking` build
does not qualify runtime latency or make its UART writes nonblocking.

## Tools installed and available

| Tool | Actual version/location |
| --- | --- |
| ESP-IDF | `v5.5.5`, `D:\Espressif\frameworks\esp-idf-v5.5.5` |
| SDK tools root | `D:\Espressif\tools` (`IDF_TOOLS_PATH`) |
| SDK Python environment | `D:\Espressif\tools\python_env\idf5.5_py3.14_env`, Python 3.14.4; SDK dependency check passed |
| Xtensa GCC | 14.2.0, Espressif `esp-14.2.0_20260121` |
| CMake / Ninja | 3.30.2 / 1.12.1 |
| Wokwi CLI | 0.28.1 (`7cf4ffaebfd8`), `D:\Espressif\wokwi-cli\v0.28.1\wokwi-cli.exe` |
| Wokwi VS Code | Existing `Wokwi.wokwi-vscode` 4.0.0 installation |

The official full ESP-IDF release archive and required tool archives were
downloaded and checksum-verified. SDK `install --targets=esp32` and
`install-python-env` completed successfully. Framework Git executable-mode
checks were disabled locally to account for archive extraction on Windows;
SDK sources were not edited. Its clean version is `v5.5.5`. The first build
started before this metadata adjustment and may identify the SDK as
`v5.5.5-dirty`; that suffix did not represent edited SDK source.

Verified download SHA-256 values:

```text
ESP-IDF v5.5.5 full release archive
48fffe90304573ef366bda06e38c92fd65c6f3636d785ce103ff82e4647964c8

Wokwi CLI v0.28.1 Windows x64 executable
9b8232b05433fe94240c330dfcf0af417e48f5eb2b291f6f05ba78d5dab4f77e
```

Only ESP-IDF 5.5.5 was tested in this run. ESP-IDF 5.4 compatibility remains
unverified. The existing CMake guard accepts SDK 5.x releases at minor 4 or
higher; that guard is not evidence that all such releases are qualified.

Wokwi CLI was added to the Windows user PATH without replacing existing
entries. Open a new terminal to inherit it. ESP-IDF still requires activation
in each build terminal. No credentials were installed or written into the repo.

Official sources: [ESP-IDF v5.5.5 release](https://github.com/espressif/esp-idf/releases/tag/v5.5.5),
[Windows installation/activation](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/windows-setup-update.html),
[Wokwi CLI v0.28.1](https://github.com/wokwi/wokwi-cli/releases/tag/v0.28.1).

## Persistent project and evidence

The existing example generated:

```text
build/esp32_native_verification_20261010_v2/
  main/main.c
  CMakeLists.txt
  diagram.json
  wokwi.toml
  wokwi-test.yaml
  evidence/
```

This directory is ignored build output, not a second maintained example.
The actual persistent `idf.py -DIDF_TARGET=esp32 build` completed with exit 0.
Compiler, CMake, SDK driver dependency, linker and image-size checks succeeded
without changing Flint C output. Integration tests use temporary projects and
delete them; this persistent project retains usable firmware artifacts.

Evidence under `evidence/` includes `native-build.log`, `artifacts.json`,
`elf-header.log`, `wokwi-artifact-check.log`, `integration-tests.log`,
`dart-tests.log`, `dart-analysis.log`, `wokwi-lint.log`, tool versions/download
checksums, SDK installation logs, `pin-mapping-check.log`, `driver-symbols.log` and
`simulation-prerequisite-check.log`. `activated-toolchain.log` records the
refreshed real Flint `doctor` result, ESP-IDF v5.5.5 and Dart 3.11.0. `doctor`
checks command/version availability only; its generic verification disclaimer
does not run a compiler or replace the actual build evidence here.
No `serial.log` or `signals.vcd` from actual firmware execution is available.

Independent `readelf -h` identifies the application as an ELF32, little-endian
EXEC file for the Tensilica Xtensa processor. Project metadata records
`git_revision: v5.5.5`, `target: esp32`, and `app_elf: flint_wokwi_io.elf`.
The application version uses the dirty workspace's Git description; that is
not an SDK/compiler failure. The application image is 199,888 bytes; the SDK
partition-size check reports 81% free in its 1 MiB application partition.

Independent `nm --defined-only` inspection found `app_main` and all twelve
selected SDK driver symbols: `gpio_get_level`, `gpio_set_level`,
`ledc_timer_config`, `ledc_channel_config`, `ledc_set_duty`, `ledc_stop`,
`ledc_update_duty`, `uart_driver_install`, `uart_param_config`, `uart_set_pin`,
`uart_write_bytes`, and `uart_read_bytes`. Native driver implementations were
linked into this firmware; this does not prove their behavior under execution.

| Build artifact | Bytes | Flash offset |
| --- | ---: | --- |
| `build/flint_wokwi_io.elf` | 3,219,712 | Not a flash image; executable/debug metadata |
| `build/flint_wokwi_io.bin` | 199,888 | `0x10000` |
| `build/bootloader/bootloader.bin` | 26,128 | `0x1000` |
| `build/partition_table/partition-table.bin` | 3,072 | `0x8000` |

Recorded SHA-256 values identify this build, not bit-for-bit reproducibility
across other paths, times or SDKs:

```text
flint_wokwi_io.elf
25b287fbfce46c68d5a6800f4bf74f2ec2e3648d14527e4f1e285da1a1c797c4
flint_wokwi_io.bin
2365651c507e71c09757aeba24fb34d346ba19969d0ff5b2f9d0f1d218a2dd10
bootloader.bin
3faf019036dc18c6e28d356d9e711169f0d20e71ceb3873ef957c51b5a3d4348
partition-table.bin
7f00b6c042a89b15b0cac534f82ed988caf29278ff5700b0c511eb1b5bb7c820
```

Generated configuration, unchanged:

```toml
[wokwi]
version = 1
firmware = "build/flasher_args.json"
elf = "build/flint_wokwi_io.elf"
```

An independent Python `tomllib`/JSON check passed against the actual build:
both TOML paths resolve, all `flash_files` images are nonempty and metadata/board
target classic ESP32. This validates artifact selection, not firmware execution.

`project(flint_wokwi_io)` determines the ELF name. Wokwi must load the complete
flash layout: image paths in `flash_files` are relative to the directory of
`flasher_args.json`, not to the project root. The diagram targets classic ESP32,
matching `IDF_TARGET=esp32`. This is the documented configuration for native
[ESP-IDF simulation](https://docs.wokwi.com/vscode/esp-idf).

## Pin and behavior checks

| Function | Firmware and circuit agree on | Runtime acceptance still required |
| --- | --- | --- |
| Digital output | GPIO 25 -> 1 kohm resistor -> green LED -> GND | GPIO high/low assertions and observed switching; startup behavior |
| Digital input | GPIO 32, internal pull-up, button to GND, bounce disabled | Released logs 1; pressed logs 0; release returns to 1 |
| PWM A | GPIO 18 -> blue LED/resistor and `pwm_analyzer:D0`; channel 0/timer 0, 1 kHz/10 bits | 0%, approximately 50%, static high at 100%, approximately 25% after resume |
| PWM B | GPIO 19 -> blue LED/resistor and `pwm_analyzer:D1`; independent channel 1, same timer | Approximately 75% throughout; not disrupted when channel A stops/resumes |
| UART 1 | TX 26 -> RX 27; analyzer D0/D1, 115200 8N1 | Receive six exact bytes `00 01 55 aa fe ff` |
| UART 2 | TX 22 -> RX 23; analyzer D0/D1, 115200 8N1 | Receive four exact bytes `10 20 80 ff` independently |
| Console | UART 0 board TX/RX -> serial monitor | Boot and phase logs; no panic, watchdog or `ESP_ERROR_CHECK` failure |

Each phase waits 500 ms, with bounded UART reads. The button is sampled/logged;
it does not select a branch or control the LED. Phase changes are unconditional.

Actual CLI lint returned exit 0 but emitted two unknown-`channelNames` warnings
for UART analyzers and an informational undocumented-board diagnostic for
`board-esp32-devkit-c-v4`. The analyzer attribute is explicitly described in
[Wokwi's analyzer reference](https://docs.wokwi.com/parts/wokwi-logic-analyzer).
Existing labels and board output were preserved. This appears to be a
documentation/CLI registry discrepancy; successful simulator compatibility has
not been established. Lint exit 0 is not a clean-warning or execution claim.

The current scenario asserts GPIO and UART smoke behavior, not numerical PWM
timing. A nonempty VCD is capture evidence only. Qualify both channels by
measuring stable intervals away from phase boundaries: 1 ms periods, expected
high times (within quantization/timing tolerance), static endpoint levels and
independence. Check analyzer scopes instead of assuming the first VCD signal
is GPIO 18. UART loopback does not qualify an external device/protocol.

## Reproduce on this machine

Activate the installed SDK in a fresh PowerShell terminal:

```powershell
$env:IDF_TOOLS_PATH = 'D:\Espressif\tools'
$env:CCACHE_DIR = 'D:\Espressif\ccache'
$env:IDF_CCACHE_ENABLE = '1'
. 'D:\Espressif\frameworks\esp-idf-v5.5.5\export.ps1'
$env:Path = 'D:\Espressif\wokwi-cli\v0.28.1;' + $env:Path
cmd /d /c idf.py --version
wokwi-cli --version
Set-Location D:\eulogia-tech\flint\flint_hardware
```

`cmd /d /c idf.py --version` verifies the SDK command is available to Dart's
child process too; a PowerShell-only function is not sufficient.

Build the persistent project without regenerating/overwriting it:

```powershell
$project = Join-Path $PWD 'build\esp32_native_verification_20261010_v2'
Push-Location $project
try {
    idf.py -DIDF_TARGET=esp32 build
    if ($LASTEXITCODE -ne 0) { throw 'Native build failed.' }
    Get-Item build\flasher_args.json,build\flint_wokwi_io.elf,build\flint_wokwi_io.bin,build\bootloader\bootloader.bin,build\partition_table\partition-table.bin
} finally { Pop-Location }
```

For a new project use `dart run example/esp32_wokwi.dart <fresh-directory>` from
the package root, then build with `idf.py`. Do not use Flint CLI `build` on the
custom example: it regenerates its built-in blink/I/O program. Keep the default
inner `build/` directory; custom build directories require config/adapter work.

### VS Code route without a CI token

The user's linked [Wokwi extension](https://marketplace.visualstudio.com/items?itemName=Wokwi.wokwi-vscode)
is already installed. Its editor license is separate from CLI credentials.
When a license becomes available, use F1 -> **Wokwi: Request a New License**
and complete account/license activation locally. The user's latest reply
confirmed no editor license is currently available. Installation alone does not
establish an active entitlement. Consult
the account's current license terms; no subscription purchase was made here.
[Official activation instructions](https://docs.wokwi.com/vscode/getting-started).

After the native build succeeds, open the generated project folder in a
separate VS Code window so its `wokwi.toml` is unambiguous:

```powershell
code --new-window $project
```

Run F1 -> **Wokwi: Start Simulator**. Press/release the button, inspect serial
output and capture analyzer traces. Preserve evidence tied to the ELF hash.
Interactive observations are not a passing automated YAML scenario; the CLI
integration case still needs a CI token. No Arduino, PlatformIO, ESP-IDF 6.x or
`idf-wokwi` migration is needed for this project.

An automated editor inspection was attempted, but the Windows computer-use
helper timed out on `list_apps`/`list_windows`, including recovery after a
session reset. No editor input, license activation or simulator launch occurred.
This is an automation-tool limitation, not evidence that the Wokwi extension
itself failed. Editor activation can be completed manually using the steps above.

### Automated CLI route

Only after obtaining and configuring `WOKWI_CLI_TOKEN` locally (never in source,
screenshots/logs or chat), run:

```powershell
dart run flint_hardware:flint_hardware wokwi --project=$project --lint
if ($LASTEXITCODE -ne 0) { throw 'Diagram lint failed.' }
dart run flint_hardware:flint_hardware wokwi --project=$project --timeout-ms=20000 --scenario=wokwi-test.yaml --fail-text="Guru Meditation Error" --serial-log=serial.log --vcd=signals.vcd
if ($LASTEXITCODE -ne 0) { throw 'No passing simulation result.' }
Get-Content (Join-Path $project 'serial.log')
Get-Item (Join-Path $project 'signals.vcd')
```

The user confirmed no CI token or editor license is currently available. No license extraction,
credential bypass or conversion of an editor license into a CI token was
attempted. Wokwi may send the diagram/firmware/ELF to its service; review this
boundary for proprietary projects. Network availability is also required.

Run the existing integration tests in the activated environment:

```powershell
$env:FLINT_ESP_IDF_BUILD = '1'
$env:FLINT_WOKWI_RUN = '1'
dart test test/integration --concurrency=1 --reporter=expanded
```

There are six native cases and one simulator case, not seven simulator cases.
A skipped case does not pass. A timeout/failure must not be forced to exit 0.
The adapter has a separate two-minute host deadline from virtual simulation time.

## Physical hardware remains separate

No flash command was executed and no physical execution evidence exists.
Use the [DevKit build/flash/safety checklist](esp32_devkit_runbook.md) for the
broader hardware fixture. For this Wokwi fixture, first verify a classic ESP32
DevKit/WROOM-32, 3.3 V logic, actual board pin labels and an identified USB serial
port. Do not assume the historical Bluetooth COM3/COM4 are an ESP32.

- [ ] Disconnect power before wiring; common ground and current-limited LEDs.
- [ ] Avoid GPIO 6-11 flash pins, input-only 34-39 as outputs, boot-strapping
  pins and UART0 console conflicts. These fixtures use separate pins.
- [ ] No 5 V UART/inputs or motor/relay/servo loads on GPIO; use appropriate
  level translation/drivers and safe supplies for later hardware work.
- [ ] Verify output levels/startup state, button idle/pressed values and pull
  behavior with measured voltages, not log text alone.
- [ ] Measure both PWM channels, endpoints, resume and channel independence
  using real probes; virtual traces do not establish physical timing/loading.
- [ ] Check both UART loopbacks and then a separate 3.3 V UART peer, framing,
  timeouts and sustained behavior. Disconnect loopbacks for external peers.
- [ ] Save board identity, wiring, exact tool versions, binary hashes, flash
  output, boot/serial log and measurements including any failures.

Flashing overwrites existing firmware/data at the selected layout. Only after
identifying the intended device and choosing to replace its firmware:

```powershell
# In the generated project, replace COM7 with the verified ESP32 USB port.
idf.py -p COM7 flash
if ($LASTEXITCODE -ne 0) { throw 'Flash failed.' }
idf.py -p COM7 monitor
```

## Remaining limitations and next gates

1. Keep the verified ESP-IDF 5.5.5 native build and existing golden/unit checks
   as the baseline; retain tool versions and binary hashes with future results.
2. Activate an editor license for interactive execution or obtain a CI token
   for the existing automated scenario; preserve actual logs/captures.
3. Qualify PWM quantitatively and investigate real simulation warnings/errors
   before treating the virtual firmware milestone as complete.
4. Repeat native/simulation verification with a separately activated SDK 5.4;
   5.5.5 success does not prove 5.4 or other ESP32 families.
5. Perform physical validation independently when hardware becomes available.
6. Only after the first successful simulation, pursue the additive typed-value,
   sampling and structured-condition design in the
   [existing IR recommendations](esp32_wokwi_verification.md#small-additive-design).
   Preserve literal/logging APIs; validate types, resource ownership and
   definite assignment, then add C lowering and branch-behavior tests. No
   Rust or Dart source compiler is required to add that IR capability.

### Files changed in this continuation

- `doc/esp32_execution_verification.md`: this report, installed-environment
  commands, artifact/evidence records and separate verification gates.
- `README.md`: replace the obsolete missing-tool status and link this report.
- `doc/esp32_wokwi.md`: mark the original integration results as historical.
- `doc/esp32_wokwi_verification.md`: mark the earlier missing-tool audit as
  historical without changing its implementation audit or proposed IR design.
- `doc/esp32_devkit_runbook.md`: point historical results at the latest status;
  retain existing physical safety/build/flash procedures.

No retained source, test, golden, dependency or public API changes were needed.
All native compiler/CMake/API/dependency checks passed without a firmware fix.
Existing unrelated worktree changes were preserved. Tool installations
and ignored generated artifacts are machine-local changes, not new public APIs
or architectural features.
