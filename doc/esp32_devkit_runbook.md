# ESP32 DevKit build and hardware validation runbook

Date: 2026-10-10. Commands below target Windows PowerShell and a classic,
dual-core ESP32 DevKit/WROOM-32 with a USB-to-UART bridge. They are procedures
to perform, not records of successful native compilation or hardware tests.
Do not use this pin plan for ESP32-S3, C3, ESP32-CAM, or an unknown board.

The status table below is the historical pre-Wokwi milestone snapshot.
See the [latest native build and execution verification](esp32_execution_verification.md)
for installed toolchains, real native build results and remaining simulation
blockers. Virtual execution and physical validation are still unverified.
The build/flash and safety procedures here remain applicable.

## Verification status on this machine

| Stage | Observed result | Evidence / boundary |
| --- | --- | --- |
| Dart tests | PASS: 68 passed, 5 skipped, 0 failed | `dart test`; original tests and existing goldens still pass; skipped tests are real ESP-IDF builds |
| Dart static analysis | PASS: no issues | `dart analyze`, Dart 3.11.0 |
| Project generation | PASS | Both new DevKit variants generated C/CMake/manifest files and passed generation tests |
| Generated C compilation | BLOCKED / NOT VERIFIED | Fresh CLI build returned `HardwareException(toolchainUnavailable)` before ESP-IDF could run; no compiler/linker result or firmware binaries |
| Firmware flashing | NOT PERFORMED | No flash command executed |
| Physical execution | NOT PERFORMED | No board execution, measured GPIO/PWM, UART loopback, or monitor captures |

Toolchain discovery was not limited to the current `PATH`:

- `idf.py`, `idf.ps1`, CMake, Ninja and `xtensa-esp32-elf-gcc` did not resolve.
  Dart, Git and `C:\Python314\python.exe` were available; Python alone is not
  an ESP-IDF installation.
- Current shell, User and Machine environment settings contained no ESP-IDF
  activation paths (`IDF_PATH`, `IDF_TOOLS_PATH`, `IDF_PYTHON_ENV_PATH`, etc.).
- Checked `C:\Espressif`, `D:\Espressif`, `%USERPROFILE%\.espressif`,
  `%USERPROFILE%\esp`, `%USERPROFILE%\esp-idf`, `C:\src\esp-idf`, the
  PlatformIO ESP-IDF package location, and Program Files Espressif locations.
  None provided an installation.
- Searched for `idf.py`, `export.ps1`, `idf-env.json`, `idf_cmd_init.bat` and
  ESP-IDF-named files under `C:\Users\Aim`, `C:\src`, `D:\hardware`,
  `D:\eulogia-tech`, `D:\Project`, and `D:\masterdart`: no matches.
- No Espressif uninstall registration, Start menu shortcut, or configured
  VS Code ESP-IDF path was found. WSL reported that it is not installed;
  Docker was not available on `PATH`.
- `devices` listed COM3/COM4. `Get-CimInstance Win32_SerialPort` identified
  both as **Standard Serial over Bluetooth link**, not an ESP32 USB bridge.

No usable ESP-IDF 5.4/5.5 installation or environment was detected in this
search scope. A custom installation elsewhere remains possible. No toolchain
was installed or environment modified as part of this investigation.

## Inspection findings and changed files

The current [project generator](../lib/src/backends/esp32/esp32_firmware.dart)
uses `EspIdfProjectGenerator.generate`, with CMake >= 3.22, an ESP-IDF 5.x >= 5.4
component check, explicit GPIO/LEDC/UART/FreeRTOS/log dependencies, and
`CONFIG_IDF_TARGET="esp32"`. Both DevKit and CAM map to chip target `esp32`.
[Esp32Program](../lib/src/backends/esp32/esp32_program.dart) validates and emits
real driver calls; `EspIdfToolchain.build` invokes `idf.py -DIDF_TARGET=esp32 build`.
No physical execution happens during generation or Dart tests.

Older ignored `build/esp32_blink` and `build/esp32_cam_blink` folders still had
`MINIMAL_BUILD ON` and undeclared component dependencies from an earlier
generator. They were left untouched. Always regenerate into a fresh directory;
do not treat those folders as current test fixtures or keep their CMake caches
when changing ESP-IDF versions.

The existing [peripheral fixture](../test/support/esp32_programs.dart) covers
7E2/8N1 framing, log escaping, short waits and shared timers. It is compile
coverage, not the recommended bench firmware: GPIO 2 is a boot strap, GPIO
16/17 can be PSRAM-connected, and `0xff` cannot be preserved as eight data bits
in its 7-bit UART configuration. The CAM fixture exercises basic I/O with
camera/SD inactive, not camera functionality. Existing goldens were unchanged.

This continuation adds/updates:

| File | Change |
| --- | --- |
| [esp32_devkit_validation.dart](../example/esp32_devkit_validation.dart) | Generation-only DevKit bench example; timed and nonblocking UART variants; no overwrite, build or flash side effect |
| [esp32_devkit_validation_test.dart](../test/backend/esp32_devkit_validation_test.dart) | Three Dart tests for exclusive pin layout, 8N1, generated pull modes, PWM phases and UART timeouts |
| [esp32_build_test.dart](../test/integration/esp32_build_test.dart) | Adds both DevKit variants to the opt-in native compile matrix |
| [esp32.md](esp32.md), [esp32_milestone.md](esp32_milestone.md), this runbook | Updated status, procedures and evidence requirements |

No library/CLI public API changes or speculative CMake/driver fixes were made
in this continuation. Compiler/API/dependency correctness remains unverified
until the actual native builds run. No Rust, FFI or Dart compiler frontend was
introduced.

Reviewable, ignored generated outputs from this session:

```text
build/esp32_devkit_validation_review_20261010/
build/esp32_devkit_nonblocking_review_20261010/
build/esp32_cli_verification_20261010/
```

The first two were generated by the example. The third was generated by a
fresh CLI `build --example=io --pin=25 --input-pin=34 --pwm-pin=18 --tx-pin=26
--rx-pin=27` invocation that then failed to locate `idf.py`. All contain source,
not compiled firmware.

## Install and activate ESP-IDF

1. Download the official [Windows ESP-IDF Tools Installer](https://dl.espressif.com/dl/esp-idf/).
   Select a 5.5 or 5.4 release and the ESP32 tools. For a pinned matrix use
   [v5.5.5](https://github.com/espressif/esp-idf/releases/tag/v5.5.5) and
   [v5.4.4](https://github.com/espressif/esp-idf/releases/tag/v5.4.4), recording
   which exact patch was installed; these are chosen pins, not a "latest" claim.
2. Install tools and framework into short ASCII paths without spaces, such
   as `C:\Espressif`. Use the installer's managed Python, cross-compiler,
   CMake and Ninja, not just the existing system Python. Launch the installed
   ESP-IDF PowerShell Environment or ESP-IDF Command Prompt shortcut for the
   selected framework. See [Espressif's Windows setup](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/windows-setup.html).
3. For an existing installation without an activated terminal, run its export
   script in the **same terminal** that will launch Dart. Replace the path below
   with the installed framework root. Python and Git must be accessible first.

```powershell
Set-Location C:\Espressif\frameworks\esp-idf-v5.5.5
. .\export.ps1
```

For CMD, use `cd /d <framework-root>` then `export.bat`. Opening another ordinary
terminal does not inherit this activation. If framework sources exist but tools
or its Python environment are missing, run `.\install.ps1` from that root, then
export again.
The supported commands are documented in
[Espressif's install/export guide](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/windows-setup-update.html).

If the installer does not offer the chosen patch, clone complete framework
sources into a **new** path, then point the installer at that existing checkout
to install its prerequisites, or run its install script with installer-managed
Python/Git on `PATH`:

```powershell
git clone --branch v5.5.5 --recursive https://github.com/espressif/esp-idf.git C:\Espressif\frameworks\esp-idf-v5.5.5
Set-Location C:\Espressif\frameworks\esp-idf-v5.5.5
.\install.ps1 esp32
. .\export.ps1
```

For the second matrix entry substitute `v5.4.4` and a different directory; use
a new terminal/activation. Recursive checkout is necessary; GitHub's plain
source ZIP omits submodules. See the
[v5.5.5 release instructions](https://github.com/espressif/esp-idf/releases/tag/v5.5.5)
and [install.ps1](https://github.com/espressif/esp-idf/blob/v5.5.5/install.ps1).

Confirm all of these before attempting a build:

```powershell
$env:IDF_PATH
$env:IDF_TOOLS_PATH
$env:IDF_PYTHON_ENV_PATH
Get-Command python,idf.py,cmake,ninja,xtensa-esp32-elf-gcc
python --version
idf.py --version
cmake --version
ninja --version
xtensa-esp32-elf-gcc --version
cmd /d /c idf.py --version
Set-Location D:\eulogia-tech\flint\flint_hardware
dart run flint_hardware:flint_hardware doctor
```

The CMD probe matters: Flint's Windows process adapter starts `idf.py` in a
child shell; a PowerShell-only alias/function does not establish child-process
availability. If direct Python invocation works but the CMD probe fails, repair
the installed environment's script invocation/association before calling the
CLI or compile tests ready. For manual native commands a diagnostic fallback is
`python "$env:IDF_PATH\tools\idf.py" --version`; use that prefix in place of
`idf.py` below if necessary. `doctor` proves command availability only, not
compiler compatibility. Current component bounds also admit later 5.x minors;
only 5.4/5.5 are this intended build matrix, not a verified compatibility range.

## Reproduce Dart and native build checks

In the activated terminal, at the Flint package root:

```powershell
dart pub get
dart analyze
dart test
$env:FLINT_ESP_IDF_BUILD = '1'
try {
    dart test test/integration/esp32_build_test.dart --concurrency=1 --reporter=expanded
    if ($LASTEXITCODE -ne 0) { throw 'Native compile matrix failed.' }
} finally {
    Remove-Item Env:\FLINT_ESP_IDF_BUILD -ErrorAction SilentlyContinue
}
```

When enabled, all six cases must build: blink, peripheral coverage, CAM basic
I/O, timed DevKit, nonblocking DevKit and Wokwi I/O. They invoke the installed real
toolchain and check nonempty application/bootloader/partition binaries; they
do not flash. Disabled/skipped cases are not native-build evidence. Tests use
temporary projects and delete them afterward, including on failure; capture
test output, or use the persistent project below for CMake/compiler diagnostics.
Repeat in separate activated 5.4 and 5.5 terminals and record exact versions.

Generate a persistent project with a fresh directory on every run:

```powershell
Set-Location D:\eulogia-tech\flint\flint_hardware
$runId = [guid]::NewGuid().ToString('N').Substring(0, 8)
$project = Join-Path $PWD "build\esp32_devkit_$runId"
dart run example/esp32_devkit_validation.dart $project
if ($LASTEXITCODE -ne 0) { throw 'Generation failed.' }
Set-Location $project
idf.py -DIDF_TARGET=esp32 build
if ($LASTEXITCODE -ne 0) { throw 'ESP-IDF build failed; do not flash.' }
Get-Item build\flint_devkit_validation.bin,build\bootloader\bootloader.bin,build\partition_table\partition-table.bin
Get-FileHash -Algorithm SHA256 build\flint_devkit_validation.bin,build\bootloader\bootloader.bin,build\partition_table\partition-table.bin
idf.py size
```

Retain full stdout/stderr, generated source/manifest, `sdkconfig`, ELF, map,
`build/compile_commands.json` and artifact hashes. Check every binary is
nonempty. The component declares dependencies and uses ESP-IDF APIs, but only
successful CMake configure, compile and link establish build compatibility.
See the [idf.py build/target reference](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/api-guides/tools/idf-py.html).
No build-only check establishes voltage levels, pin routing or driver runtime
success. Correct the Dart generator, not generated C, if native diagnostics
reveal a genuine generated-source problem; add a regression test and rebuild.

For nonblocking reads generate another fresh project, at the package root:

```powershell
dart run example/esp32_devkit_validation.dart "build\esp32_nonblocking_$runId" --nonblocking
```

Build it in its own directory. Its application is `flint_devkit_nonblocking.bin`.
Do not use CLI `build` to compile this custom example: that command regenerates
only its built-in blink/io templates. Use `idf.py` inside the generated project.
CLI `flash`/`monitor` can use an existing generated project.

## Pin plan and expected phases

Verify the exact module, header labels and schematic first. Numbers here are
**GPIO numbers**, not physical header positions. This plan avoids GPIO 0/2/5/12/15
boot straps, 6-11 flash, 16/17 PSRAM and 1/3 console; the backend's generic
DevKit profile is not a substitute for board-specific wiring verification.
Input-only GPIO 34 has no internal pull. See the
[GPIO restrictions](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/api-reference/peripherals/gpio.html).

| Function | Pin/configuration | Bench connection |
| --- | --- | --- |
| Digital output | GPIO 25, initial latch low | Scope/meter; optional LED to GND with 1 kohm series resistor |
| External-pull input | GPIO 34, no internal pull | 10 kohm pulldown to GND; apply board 3V3 through 1 kohm to test high |
| Pull-up input | GPIO 32, internal up | Open should log 1; switch to GND through 1 kohm should log 0 |
| Pull-down input | GPIO 33, internal down | Open should log 0; switch to board 3V3 through 1 kohm should log 1 |
| PWM A | GPIO 18, channel 0, timer 0, 5 kHz/10 bits | Scope/logic analyzer; high-impedance load |
| PWM B | GPIO 19, channel 1, same timer 0, 5 kHz/10 bits | Second probe; check independent duty |
| PWM C | GPIO 21, channel 2, timer 1, 50 Hz/12 bits | Third probe; no servo/motor load during initial validation |
| UART 1 | TX 26 / RX 27, 115200 8N1 | Local loopback 26 to 27 through 1 kohm, or crossed TX/RX to a 3.3 V peer |
| UART 2 | TX 22 / RX 23, 115200 8N1 | Local loopback 22 to 23 through 1 kohm, or separate 3.3 V peer |
| Logs/flash | UART 0, GPIO 1/3, onboard USB bridge | USB cable; leave 1/3 free of experimental loads |

Use common ground, 3.3 V logic only, no 5 V/RS-232 signals, no external supply
on an output, and no connection between two TX/output pins. Rewire with power
off. Do not drive motors, coils or high-current loads from GPIO. Power the
DevKit through USB only for this experiment; do not simultaneously feed its
5 V or 3V3 headers. The
[DevKitC guide](https://docs.espressif.com/projects/esp-dev-kits/en/latest/esp32/esp32-devkitc/user_guide.html)
describes module variants and mutually exclusive power sources. This example
does not configure single-core SOLO boards or every DevKit clone.

The loop repeats these expected (not measured) phases:

| Phase log | GPIO 25 | GPIO 18 duty | GPIO 19 duty | GPIO 21 duty |
| --- | --- | --- | --- | --- |
| `phase=zero` | Low | 0% | 25% | 0% |
| `phase=half` | High | 50% | 75% | 50% |
| `phase=full` | Low | Constant high | 25% | Constant high |
| `phase=resume` | High | 25% PWM resumes | 75% | 25% PWM resumes |

Per phase: log name, set outputs/PWM, log all three inputs, write/read UART 1,
write/read UART 2, then request a 500 ms dwell. UART 1 payload is hex
`00 01 55 aa fe ff`; UART 2 is `10 20 80 ff`. Both reads allow up to 32 bytes,
after a requested 10 ms arrival delay. Default reads wait up to 100 ms each;
`--nonblocking` reads use zero timeout. Phase spacing includes UART waits, logs,
tick quantization and an extra tick at the end of the forever loop: it is not a
500 ms period guarantee. The program only logs received bytes; it neither
asserts a byte-for-byte match nor echoes dynamically received data.

## Flash and collect serial evidence

Only proceed after a successful native build and the pin/power checks below.
Flashing replaces existing firmware and may overwrite data at the project's
partition offsets; use a designated test board and preserve needed contents.

1. Connect the DevKit with a data-capable USB cable. Identify the USB bridge
   and its driver, then confirm its COM port by unplug/replug in Device Manager.
   Do not select this machine's Bluetooth COM3/COM4 just because they appear
   in the CLI list. Close other terminals using the device.
2. At the built project's root, substitute the **confirmed** port:

```powershell
$port = 'COM7' # Example only; replace with the identified DevKit port.
idf.py -p $port -b 115200 flash
if ($LASTEXITCODE -ne 0) { throw 'Flash failed; hardware results are unavailable.' }
idf.py -p $port monitor
```

The lower flash rate is a conservative starting choice, independent of the
application UART framing. If automatic download fails, hold BOOT, press/release
EN/RESET, then release BOOT and retry. See
[Espressif's serial connection and download instructions](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/get-started/establish-serial-connection.html).
Do not manually invent flash offsets; use the generated project's flash metadata.

3. Save the flash log including detected chip and write/hash verification.
   In IDF Monitor press `Ctrl+T`, then `Ctrl+L` to save serial logs to a file;
   press `Ctrl+]` to exit. Retain boot logs and at least ten complete phase
   cycles. Connection normally resets the target. These controls are documented
   in [IDF Monitor](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32/api-guides/tools/idf-monitor.html).
   Expected application tag: `flint_hardware`; startup: `starting firmware`;
   samples: `GPIO 34 input=...` and `UART 1 received ... bytes` plus hex.
4. Run the measured GPIO/PWM/UART checks, keeping serial log capture active
   where needed and closing the monitor before any new flash. Capture
   each wiring arrangement, instrument settings, timestamps and results. A
   flash success alone is not evidence that the application runs correctly.

Existing CLI alternatives from the Flint package root:

```powershell
dart run flint_hardware:flint_hardware flash --project=$project --port=$port
dart run flint_hardware:flint_hardware monitor --project=$project --port=$port
```

## Hardware checklist (all unperformed)

### Identity, pin safety and boot

- [ ] Record board/module marking, chip revision, schematic, flash/PSRAM size,
  USB bridge, port, power source, ESP-IDF version, Dart version and repo revision.
- [ ] Photograph wiring; verify GPIO numbers, grounds, resistor values and
  3.3 V-only peer levels with power off. No straps/flash/PSRAM/console conflicts.
- [ ] Build artifacts and hash list match the firmware being flashed. Save
  flash verification, ELF/map and configuration before connecting loads.
- [ ] Record repeated cold boots and resets, with and without test wiring;
  no boot-mode changes, brownouts, aborts, panics or watchdog resets.
- [ ] Observe GPIO 25 from reset through configuration, including startup
  glitches. Latch preload does not guarantee a safe level throughout boot.

### GPIO input/output

- [ ] With a meter/scope, check GPIO 25 low/high in all four phases and verify
  an optional resistor-limited LED agrees. Logs alone do not prove levels.
- [ ] Drive GPIO 34 known low/high with its external pull and compare samples.
  Do not count an intentionally floating pin as a valid pass/fail test.
- [ ] GPIO 32 open/grounded logs 1/0; GPIO 33 open/3V3 logs 0/1. Confirm with
  measured voltage and release each switch to exercise the internal pulls.
- [ ] Confirm inputs do not glitch/reset other functions; reads are polling,
  not debounced or interrupt-driven, and may miss short pulses.

### PWM channels and timers

- [ ] Capture GPIO 18/19 simultaneously at 5 kHz and GPIO 21 at 50 Hz during
  fractional-duty phases. Record measured frequency/duty and instrument error;
  proposed initial acceptance: within 1% frequency and 2 percentage points duty.
- [ ] Confirm 0% is static low and 100% static high on 18/21, then PWM resumes
  in the next phase. Static endpoints have no waveform frequency to measure.
- [ ] Verify GPIO 19 keeps PWM running while 18 stops/resumes, despite sharing
  a timer; GPIO 21 has an independent timer. Check every phase against the table.
- [ ] Inspect requested resolution/counts (10-bit: 256/512/768; 12-bit:
  1024/2048) alongside waveform quantization. If proving one-count resolution,
  use adequate sample rate and a dedicated one-count sweep fixture; this
  quarter-duty fixture does not prove all 10/12-bit steps or the 20-bit boundary.
- [ ] Extend with dedicated 1 kHz/20-bit-boundary/resource-limit fixtures after
  baseline success. Do not infer those results from the three-channel example.

### UART and logging

- [ ] Both local loopbacks reproduce their binary payloads at 115200 8N1,
  including 00/80/ff; correlate each port's counts and hex bytes over ten cycles.
  Read chunks can split/coalesce; compare ordered byte streams, not log lines.
- [ ] Repeat with independent 3.3 V peers: crossed TX/RX, common ground, correct
  framing; inject known bytes into each RX and inspect scope/logic captures.
- [ ] Run the nonblocking firmware and compare results/timing. Disconnect RX
  loopbacks to exercise no-data timeouts: zero-byte reads emit no received log,
  so measure TX/phase timing; missing logs alone do not prove correct timeout.
- [ ] Check UART 0 console stays usable with both data UARTs active; save full
  logs at INFO level and verify phase order and GPIO input samples.
- [ ] Use a separate peer/test fixture for 9600 7E2 (payloads <= 0x7f), other
  supported framing/baud rates, continuous/burst traffic, buffer saturation,
  errors, scheduler progress, and long-duration operation. The current firmware
  has no event queue, flow control, sequence numbers, recovery, or loss counter;
  loopback success is not a sustained-throughput/overflow claim.

## Evidence and next steps

For each checklist item record **not run / pass / fail**, conditions, expected
versus measured result, and capture filenames. Keep the four gates separate:
Dart/generation, C compile/link, flash transfer, and physical execution.
Physical qualification requires measurement and logs associated with the
exact flashed binary hashes, not classes, fixture names or a successful upload.

Next: install/activate the pinned toolchains, run the six-case compile matrix
on both, resolve any real diagnostics with regression coverage, then build and
flash this bench project on an identified DevKit and execute the checklist.
Board-specific manifests, read-value/branching IR, remaining peripherals and
recovery policies are future work; this continuation does not add them.
