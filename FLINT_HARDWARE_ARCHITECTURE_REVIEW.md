# Flint Hardware Architecture Review

Review date: 2026-10-10

Scope: `D:\eulogia-tech\flint\flint_hardware`

Verification performed:

- Inspected package source, examples, tests, and design docs.
- Ran `dart test` from the package root. Result: 38/38 tests passed.
- Did not modify implementation source code.

## Executive Summary

Flint Hardware is currently a Dart package with two distinct tracks:

1. A portable hardware abstraction API that can run Dart programs against an in-memory simulator.
2. A firmware IR and code-generation toolkit that can generate source files or embedded project scaffolds from a restricted set of Dart builder calls.

The current codebase does not contain a general Dart-to-microcontroller compiler. It does not parse arbitrary Dart hardware source code and transpile it. Instead, host-side Dart code executes normally on the developer machine, calls `FirmwareBuilder`, and produces a `FirmwareProgram` object. That object is a typed intermediate representation made of `FirmwareOperation` values. Emitters and project generators then lower that IR to C, Arduino-style C++, MicroPython, ROS 2 Python, ESP-IDF C, Pico SDK C, or Zephyr C scaffolding.

Dart is required on the host machine to run the builder, simulator, CLI, and code generators. Dart is not embedded in the generated ESP-IDF firmware. The ESP32 path explicitly generates native C and invokes `idf.py` as an external process when asked to build, flash, or monitor.

Physical hardware communication is currently narrow:

- ESP32 flashing and monitoring are delegated to an installed ESP-IDF `idf.py` command.
- Serial device discovery lists candidate COM or `/dev` ports but does not identify boards.
- Runtime GPIO/I2C/SPI/serial/analog access is implemented only by the simulator, not by a physical Linux, Raspberry Pi, Arduino, ESP32, or STM32 Dart backend.

## 1. Current Architecture

### Package Shape

The package is named `flint_hardware`, version `0.1.0`, with Dart SDK constraint `>=3.4.0 <4.0.0` and supported host platforms declared as Linux, macOS, and Windows. It has no normal package dependencies in `pubspec.yaml`; only `lints` and `test` are listed as dev dependencies. See `pubspec.yaml:1`, `pubspec.yaml:3`, `pubspec.yaml:9`, `pubspec.yaml:11`, and `pubspec.yaml:16`.

The public library is `lib/flint_hardware.dart`, which exports the package modules. It describes the package as portable hardware abstractions, multi-MCU code generators, multi-language emitters, descriptors, wireless mesh, and simulator support. See `lib/flint_hardware.dart:1`.

### Main Layers

#### Portable runtime API

The runtime API is centered around `HardwareBoard`, which exposes:

- `BoardDescriptor`
- `HardwareClock`
- `GpioController`
- `PwmController`
- `I2cController`
- `SpiController`
- `SerialController`
- `AnalogController`

Source references:

- `lib/src/core/hardware_board.dart:11` - `HardwareBoard`
- `lib/src/core/board_descriptor.dart:2` - `HardwareCapability`
- `lib/src/core/board_descriptor.dart:14` - `BoardDescriptor`
- `lib/src/core/hardware_clock.dart:4` - `HardwareClock`
- `lib/src/core/hardware_clock.dart:13` - `SystemHardwareClock`
- `lib/src/exceptions/hardware_exception.dart:2` - `HardwareErrorCode`
- `lib/src/exceptions/hardware_exception.dart:13` - `HardwareException`

The portable capability interfaces are abstract. For example:

- `lib/src/gpio/gpio.dart:33` - `GpioController`
- `lib/src/gpio/gpio.dart:54` - `DigitalOutput`
- `lib/src/gpio/gpio.dart:67` - `DigitalInput`
- `lib/src/pwm/pwm.dart:2` - `PwmController`
- `lib/src/pwm/pwm.dart:11` - `PwmChannel`
- `lib/src/i2c/i2c.dart:4` - `I2cController`
- `lib/src/i2c/i2c.dart:9` - `I2cBus`
- `lib/src/spi/spi.dart:8` - `SpiController`
- `lib/src/spi/spi.dart:19` - `SpiBus`
- `lib/src/serial/serial.dart:21` - `SerialController`
- `lib/src/serial/serial.dart:26` - `SerialPort`
- `lib/src/analog/analog.dart:2` - `AnalogController`
- `lib/src/analog/analog.dart:7` - `AnalogInput`

#### Simulator backend

The only complete runtime backend in the repository is the simulator:

- `lib/src/backends/simulator/simulated_board.dart:51` - `SimulatedBoard implements HardwareBoard`
- `lib/src/backends/simulator/simulated_board.dart:243` - simulated GPIO
- `lib/src/backends/simulator/simulated_board.dart:628` - simulated I2C
- `lib/src/backends/simulator/simulated_board.dart:766` - simulated SPI
- `lib/src/backends/simulator/simulated_board.dart:924` - simulated serial
- `lib/src/backends/simulator/simulated_board.dart:1085` - simulated analog

The simulator records deterministic events, uses virtual time, requires explicit sensor/bus responders, and does not invent physical data. Tests confirm GPIO, PWM, I2C, SPI, serial, analog, and sensor behavior under `test/simulator`.

#### Firmware IR

The firmware path uses a restricted IR:

- `lib/src/compiler/firmware_program.dart:10` - `FirmwareOperation`
- `lib/src/compiler/firmware_program.dart:16` - `ConfigureDigitalOutput`
- `lib/src/compiler/firmware_program.dart:170` - `RepeatForever`
- `lib/src/compiler/firmware_program.dart:185` - `FirmwareProgram`
- `lib/src/compiler/firmware_program.dart:192` - `FirmwareProgram.blink`

Developers can build IR using:

- `lib/src/compiler/firmware_builder.dart:17` - `FirmwareBuilder`
- `lib/src/compiler/firmware_builder.dart:147` - `FirmwareBuilder.loop`
- `lib/src/compiler/firmware_builder.dart:154` - `FirmwareBuilder.build`
- `lib/src/compiler/firmware_builder.dart:167` - `FirmwareBuilder.exportBundle`
- `lib/src/compiler/firmware_builder.dart:174` - `FirmwareLoopContext`

Important distinction: `FirmwareBuilder.loop` executes a Dart callback immediately on the host. The callback appends IR operations to a list. The callback itself is not compiled into firmware and is not preserved as executable Dart code.

#### Code emitters and project generators

Generic source emitters:

- `lib/src/emitters/code_emitter.dart:4` - `ExportLanguage`
- `lib/src/emitters/code_emitter.dart:29` - `CodeEmitter`
- `lib/src/emitters/c_emitter.dart:6` - `CEmitter`
- `lib/src/emitters/cpp_emitter.dart:6` - `CppEmitter`
- `lib/src/emitters/micropython_emitter.dart:6` - `MicroPythonEmitter`
- `lib/src/emitters/ros2_python_emitter.dart:6` - `Ros2PythonEmitter`
- `lib/src/emitters/wokwi_bundle_exporter.dart:12` - `WokwiDiagramGenerator`
- `lib/src/emitters/wokwi_bundle_exporter.dart:96` - `FirmwareBundleExporter`

Embedded project generators:

- `lib/src/backends/esp32/esp32_firmware.dart:51` - `EspIdfProjectGenerator`
- `lib/src/backends/esp32/esp32_firmware.dart:54` - ESP-IDF project generation
- `lib/src/backends/esp32/esp32_firmware.dart:117` - ESP-IDF IR validation
- `lib/src/backends/esp32/esp32_firmware.dart:289` - ESP-IDF `main.c` generation
- `lib/src/backends/esp32/esp32_firmware.dart:448` - `EspIdfToolchain`
- `lib/src/backends/pico_sdk/pico_sdk_generator.dart:31` - `PicoSdkProjectGenerator`
- `lib/src/backends/pico_sdk/pico_sdk_generator.dart:34` - Pico project generation
- `lib/src/backends/zephyr/zephyr_generator.dart:28` - `ZephyrProjectGenerator`
- `lib/src/backends/zephyr/zephyr_generator.dart:31` - Zephyr project generation

#### CLI

The executable entry point is:

- `bin/flint_hardware.dart:5` - calls `runFlintHardwareCli`

The CLI dispatcher and commands live in:

- `lib/src/cli/flint_hardware_cli.dart:19` - `runFlintHardwareCli`
- `lib/src/cli/flint_hardware_cli.dart:65` - `doctor`
- `lib/src/cli/flint_hardware_cli.dart:88` - `devices`
- `lib/src/cli/flint_hardware_cli.dart:101` - `export`
- `lib/src/cli/flint_hardware_cli.dart:140` - `simulate`
- `lib/src/cli/flint_hardware_cli.dart:190` - `build`
- `lib/src/cli/flint_hardware_cli.dart:271` - `flash`
- `lib/src/cli/flint_hardware_cli.dart:284` - `monitor`
- `lib/src/cli/flint_hardware_cli.dart:321` - candidate serial port discovery

The CLI currently uses built-in blink IR templates. It does not accept an arbitrary Dart source file and compile it.

### Programming Languages and Libraries Used

Current implementation languages:

- Dart: all package implementation, APIs, simulator, IR, code emitters, CLI, tests, examples, docs site snippets.
- Generated C: ESP-IDF, Pico SDK, Zephyr, generic C emitter.
- Generated C++: Arduino/PlatformIO style source emitter.
- Generated Python: MicroPython and ROS 2 `rclpy` emitters.
- Shell/external tools: invoked only through `Process.run` or `Process.start` for ESP-IDF and serial discovery.

Current package libraries:

- Dart SDK libraries: `dart:io`, `dart:convert`, `dart:async`, `dart:typed_data`, `dart:collection`.
- Dev tooling: `test` and `lints`.
- No `dart:ffi` usage exists in the implementation.
- No Rust integration exists in `flint_hardware`.

There is a separate Rust `installer-app` elsewhere in the larger `flint` tree, but it is not referenced by `flint_hardware`.

### How Developers Write Hardware Programs

There are two different authoring styles today.

#### Runtime simulator style

A developer can write Dart that receives or constructs a `HardwareBoard`, then uses controller APIs:

- `example/blink.dart:4` constructs `SimulatedBoard`.
- The example opens `board.gpio.output(2)`, toggles it, advances virtual time, then prints recorded events.

This program runs as Dart on the host machine and talks only to the simulator.

#### Firmware builder style

A developer can write host-side Dart that constructs a `FirmwareBuilder`:

- `example/wokwi_robot_demo.dart:7`
- `example/rover_with_drivers_example.dart:11`
- `example/cam_ai_mesh_example.dart:7`

The builder records setup operations and loop operations, then `build()` returns a `FirmwareProgram`. `exportBundle()` writes generated files:

- `example/wokwi_robot_demo.dart:43`
- `example/rover_with_drivers_example.dart:63`

This is not arbitrary Dart compilation. It is host-side Dart constructing an IR.

### How Flint Hardware Communicates With Physical Devices

Current physical communication paths:

1. ESP-IDF external commands:
   - `EspIdfToolchain.build` invokes `idf.py -DIDF_TARGET=<target> build`.
   - `EspIdfToolchain.flash` invokes `idf.py -p <port> flash`.
   - `EspIdfToolchain.monitor` invokes `idf.py -p <port> monitor`.
   - See `lib/src/backends/esp32/esp32_firmware.dart:455`, `:461`, `:467`, `:479`, `:487`, and `:502`.

2. Candidate serial port discovery:
   - Windows: runs `reg query HKLM\HARDWARE\DEVICEMAP\SERIALCOMM`.
   - Unix-like systems: scans `/dev` for `ttyUSB`, `ttyACM`, and `cu.usb`.
   - See `lib/src/cli/flint_hardware_cli.dart:321` and `:325`.

3. Generated firmware:
   - ESP-IDF C calls GPIO/LEDC/FreeRTOS APIs after the project is built and flashed.
   - Pico SDK generated C uses Pico GPIO/PWM APIs.
   - Zephyr generated C currently includes headers and timing/logging, but GPIO writes are comments, not real Zephyr GPIO calls.

Not implemented:

- No Dart runtime backend for Raspberry Pi GPIO, Linux GPIO character devices, I2C, SPI, UART, or ADC.
- No direct `dart:ffi` backend.
- No direct serial library for host-to-board runtime commands.
- No physical backend implementation of `HardwareBoard` except the simulator.

## 2. Compilation and Code Translation

### What Happens When a Developer Writes Dart Hardware Code?

If the code uses `FirmwareBuilder`, the Dart program runs on the host machine. The developer's Dart calls methods such as:

- `digitalOutput`
- `digitalInput`
- `pwmOutput`
- `camera`
- `tfliteModel`
- `bluetooth`
- `meshSwarm`
- `loop`

Those calls append `FirmwareOperation` objects into internal lists. `FirmwareBuilder.build()` packages those operations into a `FirmwareProgram`.

The host-side execution pipeline is:

```text
Developer Dart script
  runs under host Dart VM/AOT
    -> calls FirmwareBuilder methods
      -> creates FirmwareOperation objects
        -> FirmwareBuilder.build()
          -> FirmwareProgram IR
            -> emitter or project generator
              -> generated source/project files
```

The Dart syntax itself is not analyzed as firmware source. Only explicit builder method calls become IR operations.

### Is Dart Compiled Directly Into a Native Executable?

For Flint Hardware firmware: no.

The package can be run by Dart as a normal host package, but the firmware path does not use `dart compile` to create microcontroller firmware. The design docs explicitly state that a normal Dart AOT executable is not ESP32 firmware (`doc/compiler_design.md:5`) and that the practical v1 pipeline is typed IR to ESP-IDF (`doc/compiler_design.md:19`).

Host-side Dart applications could be compiled for supported desktop/server platforms by normal Dart tooling, but that is separate from microcontroller firmware generation.

### Is Dart Translated or Transpiled?

Not in the general sense.

Current implementation:

- Translates a restricted `FirmwareProgram` IR into target code.
- Does not parse arbitrary Dart ASTs.
- Does not transpile developer Dart source files into C/C++/Rust/Python.
- Does not preserve Dart closures, control flow, classes, futures, isolates, async code, collections, or expressions as firmware semantics.

The design docs call a future analyzer front end "v2: constrained Dart authoring" (`doc/compiler_design.md:45`), which is not implemented.

### Does It Use Dart FFI, External Processes, Generated Code, or Another Mechanism?

Current mechanisms:

- Generated code: yes.
  - `CodeEmitter.emit(FirmwareProgram)` writes C/C++/Python source strings.
  - ESP-IDF/Pico/Zephyr generators write project files.
- External processes: yes, but only for ESP-IDF toolchain commands and serial discovery.
  - `Process.run` and `Process.start` are used in `EspIdfToolchain._run`.
  - `Process.run` is used for Windows serial port discovery.
- Dart FFI: no.
  - No `dart:ffi`, `DynamicLibrary`, or native binding code appears in `flint_hardware`.
- Rust: no current integration in this package.

### Is the Dart Runtime Required on the Target Hardware?

It depends on target type:

- Simulator and host Dart apps: yes, Dart runs on the host machine.
- Generated ESP-IDF firmware: no. The generated manifest says the runtime is `native-esp-idf-c-no-dart-vm`, and tests assert that string. See `lib/src/backends/esp32/esp32_firmware.dart:90` and `test/backend/esp32_generator_test.dart`.
- Generated Pico SDK C project: no Dart runtime in the generated firmware.
- Generated Zephyr C project: no Dart runtime in the generated firmware.
- Exported Arduino C++ or MicroPython: Dart is not present in the exported program; the target needs the relevant Arduino runtime or MicroPython runtime.
- Raspberry Pi Linux SBC backend: not implemented, but a future Dart runtime backend would require Dart or a Dart AOT executable on Linux.

The docs are explicit for ESP32: Dart does not execute on the ESP32 in this path; the application is native C using ESP-IDF and FreeRTOS (`doc/esp32.md:7` and `doc/esp32.md:8`).

### Can the Resulting Program Run Independently on a Microcontroller?

Partially, depending on path:

- ESP32: yes in principle after ESP-IDF builds and flashes the generated native project. This is the strongest implemented physical firmware path. The current generated code covers blink-style GPIO output and some PWM/log descriptor lowering. Camera, TFLite, BLE, and mesh operations are currently logged, not implemented as functional drivers.
- RP2040/Pico: generated C project can be manually built with Pico SDK. The CLI does not invoke CMake/make or flash Pico. This path is a project generator, not an end-to-end build/flash pipeline.
- STM32F4/nRF52840: generated Zephyr project exists, but current GPIO operations are comments in generated C. It is not a complete physical GPIO firmware implementation.
- Arduino C++: emitter produces source, but there is no board target, project generator, build, or flash integration.
- MicroPython: emitter produces `main.py`, but there is no upload or board execution integration.
- ROS 2 Python: emitter produces a host-side ROS node, not microcontroller firmware.

### Current Compilation/Execution Pipeline Diagram

```mermaid
flowchart TD
    A[Developer Dart script or CLI command] --> B{Authoring path}

    B --> C[Runtime HardwareBoard API]
    C --> D[SimulatedBoard]
    D --> E[In-memory GPIO/PWM/I2C/SPI/serial/analog events]

    B --> F[FirmwareBuilder calls execute on host Dart]
    F --> G[FirmwareOperation list]
    G --> H[FirmwareProgram IR]

    H --> I{Emitter or generator}
    I --> J[CEmitter / CppEmitter / MicroPythonEmitter / Ros2PythonEmitter]
    J --> K[Source files only]

    I --> L[FirmwareBundleExporter]
    L --> M[main.py, sketch.cpp, main.c, ros2_node.py, diagram.json]

    I --> N[EspIdfProjectGenerator]
    N --> O[ESP-IDF C project]
    O --> P[idf.py build / flash / monitor]
    P --> Q[ESP32 native C firmware, no Dart VM]

    I --> R[PicoSdkProjectGenerator]
    R --> S[Pico SDK C project]
    S --> T[Manual CMake/make/flash outside Flint]

    I --> U[ZephyrProjectGenerator]
    U --> V[Zephyr C project scaffold]
    V --> W[Manual west build outside Flint]
```

### Exact Files and Functions Responsible

#### IR creation

- `FirmwareOperation` hierarchy: `lib/src/compiler/firmware_program.dart:10`
- `FirmwareProgram`: `lib/src/compiler/firmware_program.dart:185`
- Built-in blink IR: `lib/src/compiler/firmware_program.dart:192`
- `FirmwareBuilder`: `lib/src/compiler/firmware_builder.dart:17`
- `FirmwareBuilder.loop`: `lib/src/compiler/firmware_builder.dart:147`
- `FirmwareBuilder.build`: `lib/src/compiler/firmware_builder.dart:154`

#### General source emission

- `CodeEmitter`: `lib/src/emitters/code_emitter.dart:29`
- `CEmitter.emit`: `lib/src/emitters/c_emitter.dart:10`
- `CppEmitter.emit`: `lib/src/emitters/cpp_emitter.dart:10`
- `MicroPythonEmitter.emit`: `lib/src/emitters/micropython_emitter.dart:10`
- `Ros2PythonEmitter.emit`: `lib/src/emitters/ros2_python_emitter.dart:10`
- `FirmwareBundleExporter.exportToDirectory`: `lib/src/emitters/wokwi_bundle_exporter.dart:99`

#### Native project generation

- ESP-IDF:
  - `EspIdfProjectGenerator.generate`: `lib/src/backends/esp32/esp32_firmware.dart:54`
  - `_validate`: `lib/src/backends/esp32/esp32_firmware.dart:117`
  - `_validateOperations`: `lib/src/backends/esp32/esp32_firmware.dart:139`
  - `_mainC`: `lib/src/backends/esp32/esp32_firmware.dart:289`
  - `_emitOperations`: `lib/src/backends/esp32/esp32_firmware.dart:313`
- Pico SDK:
  - `PicoSdkProjectGenerator.generate`: `lib/src/backends/pico_sdk/pico_sdk_generator.dart:34`
  - `_validate`: `lib/src/backends/pico_sdk/pico_sdk_generator.dart:76`
  - `_mainCContent`: `lib/src/backends/pico_sdk/pico_sdk_generator.dart:141`
- Zephyr:
  - `ZephyrProjectGenerator.generate`: `lib/src/backends/zephyr/zephyr_generator.dart:31`
  - `_validate`: `lib/src/backends/zephyr/zephyr_generator.dart:75`
  - `_mainCContent`: `lib/src/backends/zephyr/zephyr_generator.dart:129`

#### External execution/device operations

- ESP-IDF command adapter: `lib/src/backends/esp32/esp32_firmware.dart:448`
- `build`: `lib/src/backends/esp32/esp32_firmware.dart:455`
- `flash`: `lib/src/backends/esp32/esp32_firmware.dart:461`
- `monitor`: `lib/src/backends/esp32/esp32_firmware.dart:467`
- process execution: `lib/src/backends/esp32/esp32_firmware.dart:479`, `:487`, `:502`
- CLI serial discovery: `lib/src/cli/flint_hardware_cli.dart:321`

## 3. Hardware Compatibility

### Declared Targets

`BoardTarget` declares:

- `esp32`
- `esp32_cam`
- `esp32s3`
- `rp2040`
- `stm32f4`
- `nrf52840`

See `lib/src/targets/target_profile.dart:5`.

Registered target profiles:

- `Esp32Profile`: `lib/src/targets/board_profiles.dart:6`
- `Esp32CamProfile`: `lib/src/targets/board_profiles.dart:47`
- `Rp2040Profile`: `lib/src/targets/board_profiles.dart:84`
- `Stm32F4Profile`: `lib/src/targets/board_profiles.dart:123`
- `Nrf52840Profile`: `lib/src/targets/board_profiles.dart:162`
- `TargetRegistry`: `lib/src/targets/board_profiles.dart:202`

Important limitation: `esp32s3` exists in `BoardTarget`, but there is no `Esp32S3Profile` in `TargetRegistry`. The ESP-IDF generator maps all non-ESP32-CAM ESP targets to the classic ESP32 profile, and `sdkconfig.defaults` is written with `CONFIG_IDF_TARGET="esp32"`. So ESP32-S3 support is declared but not properly implemented as a distinct hardware profile.

### Platform-by-Platform Status

| Platform | Current status | Executes Dart on target? | Notes |
| --- | --- | --- | --- |
| Host simulator | Implemented | Yes, on host | `SimulatedBoard` is complete for v0.1 APIs. |
| Linux PC/macOS/Windows host | Implemented for tooling | Yes | Runs CLI, builders, tests, generators. |
| Raspberry Pi Linux SBC | Not implemented as physical backend | Not currently | Docs propose future Linux SBC backend using GPIO character devices. No `HardwareBoard` backend exists. |
| Raspberry Pi Pico / RP2040 | Pico SDK C project generator | No | Generates C project; no Flint build/flash invocation. |
| ESP32 DevKit | Best implemented MCU path | No | Generates ESP-IDF C project; CLI can call `idf.py` build/flash/monitor. |
| ESP32-CAM | Partial target profile/descriptors | No | Camera/TFLite operations currently lower to log lines, not functional camera/AI code. |
| ESP32-S3 | Declared but incomplete | No | No target profile; generator uses ESP32 assumptions. |
| STM32F4 | Zephyr project scaffold | No | Generated GPIO writes are comments; no flash integration. |
| Nordic nRF52840 | Zephyr project scaffold | No | BLE config flags are generated, but runtime BLE/GPIO implementation is not complete. |
| Arduino boards | Source export only | No Dart | C++ emitter emits Arduino-style code; no target profile or build/flash integration. |
| MicroPython boards | Source export only | No Dart | Emits `main.py`; no upload/runtime management. |
| ROS 2 host | Source export only | Python runtime | Emits `rclpy` node for host/robotics integration, not MCU firmware. |

### Unsupported or Not Yet Verified

The docs and code show several planned items:

- Linux SBC backend is planned, not present (`doc/roadmap.md:27`).
- Physical digital input, PWM LED fade, DHT22, and servo experiments are documented as planned or requiring future codegen/validation (`doc/hardware_lab.md:48`, `:55`, `:68`, `:75`).
- The ESP32 backend doc says no Dart VM, arbitrary Dart compiler, interrupt lowering, Wi-Fi/Bluetooth abstraction, OTA, secure boot, verified DHT22 timing, or Linux backend exists (`doc/esp32.md:66`).

## 4. Rust Integration

### Can Dart Remain the Developer Language While Rust Handles Low-Level Operations?

Yes. The current architecture already has a useful separation:

- Dart public API and builder surface.
- Intermediate representation (`FirmwareProgram`).
- Backend-specific lowering/generation.
- Runtime backend abstraction through `HardwareBoard`.

Rust could be introduced behind those boundaries without abandoning Dart.

### Best Rust Integration Points

#### Linux-based boards

For Raspberry Pi and other Linux SBCs, Rust is a good fit as a native backend implementation:

```text
Dart application
  -> HardwareBoard API
    -> LinuxHardwareBoard package
      -> Dart FFI
        -> Rust cdylib
          -> Linux GPIO character devices, I2C, SPI, UART, PWM
```

This keeps developer applications in Dart while Rust handles file descriptors, ioctl calls, polling, memory safety, and platform-specific errors.

This approach matches the docs' direction: the future Linux backend can use Dart FFI and Linux character devices, and native loading should stay inside the backend (`doc/architecture.md:87` and `doc/upstream_research.md:50`).

#### Microcontrollers

Dart FFI is not appropriate inside ESP32/STM32/RP2040 firmware because no host Dart VM runs on those targets. The architecture doc explicitly says a host-side FFI binding cannot be reused inside firmware because no host Dart VM is running there (`doc/architecture.md:92`).

For MCUs, Rust can help in two ways:

1. Rust firmware generation:
   - Lower `FirmwareProgram` IR into Rust using `embedded-hal`, Embassy, `esp-idf-hal`, or target-specific HALs.
   - Build with `cargo` and target-specific flashing tools.
   - Pros: memory safety, strong embedded ecosystem, reusable HAL traits.
   - Cons: toolchain complexity, target maturity differences, harder ESP-IDF integration in some cases, longer learning curve.

2. Rust firmware agent plus protocol:
   - Keep a generic Rust/C firmware on the MCU that exposes GPIO/PWM/I2C/SPI/ADC commands over serial, BLE, USB CDC, or Wi-Fi.
   - Dart runs on a host/SBC/phone and sends typed commands.
   - Pros: fast to implement for robotics and Linux-hosted systems; Dart remains fully expressive.
   - Cons: not standalone MCU application logic unless the agent includes a small command scheduler or interpreter.

### Should Flint Use Dart FFI, Rust-Generated Firmware, or a Protocol?

Recommended split:

- Use Dart FFI plus Rust for Linux SBC physical I/O.
- Use generated firmware for standalone MCUs.
- Use a typed protocol for hybrid robots where a Dart host controls one or more microcontrollers.

Do not try to make Dart FFI the universal answer. It applies to host Dart processes, not bare-metal or RTOS firmware without Dart.

### Can Rust Improve Microcontroller Support?

Yes, but it is optional.

Rust can improve:

- Memory safety in generated firmware.
- Shared abstractions across STM32/RP2040/nRF through `embedded-hal`.
- Async embedded workflows through Embassy.
- Protocol implementations and robust serial/BLE framing.

Rust will not automatically solve:

- Board-specific pin maps.
- Flash layout and bootloaders.
- Interrupt/timing validation.
- Camera/TFLite/BLE stack maturity.
- The absence of a Dart source compiler.

### Existing Components That Would Need Modification

Minimal changes for a Rust source emitter:

- Add `ExportLanguage.rust` in `lib/src/emitters/code_emitter.dart`.
- Add `RustEmitter` beside `CEmitter`, `CppEmitter`, and `MicroPythonEmitter`.
- Add tests under `test/unit/emitters_test.dart`.
- Update `FirmwareBundleExporter` if bundle export should include Rust.

For Rust project generation:

- Add a project generator beside ESP-IDF/Pico/Zephyr backends.
- Add CLI routing in `flint_hardware_cli.dart`.
- Add target-specific manifests and build commands.
- Extend `TargetProfile` and validation where Rust HAL capabilities differ.

For a Linux Rust FFI backend:

- Add a separate backend package or submodule so the portable package does not load native libraries at import time.
- Implement `HardwareBoard` for Linux.
- Provide FFI bindings and native library packaging.
- Add physical integration tests behind explicit opt-in tags.

For a host-to-MCU protocol:

- Extend the IR or add a command schema.
- Reuse `TelemetryPacket`/`TelemetryBridge` concepts, but formalize framing, versioning, checksums, and backpressure.
- Add a Dart protocol client.
- Add generated or hand-written Rust/C firmware agent.

### What Should Remain Implemented in Dart?

- Public developer APIs (`HardwareBoard`, controllers, `FirmwareBuilder`).
- `FirmwareProgram` IR and validation that is target-independent.
- Simulator and deterministic test environment.
- CLI orchestration and project generation glue.
- High-level robotics helpers, telemetry models, and docs.
- Future analyzer front end for constrained Dart authoring.

## 5. Recommendations

### 1. What Flint Hardware Currently Does

Current verified capabilities:

- Defines portable hardware capability interfaces in Dart.
- Provides a complete deterministic simulator for v0.1 hardware APIs.
- Provides high-level descriptors/helpers for sensors, robotics, BLE, mesh, camera, TinyML, telemetry, and state machines.
- Lets developers construct a restricted firmware IR using `FirmwareBuilder`.
- Emits source files for C, Arduino-style C++, MicroPython, and ROS 2 Python.
- Exports Wokwi-oriented bundles with `main.py`, `sketch.cpp`, `main.c`, `ros2_node.py`, and `diagram.json`.
- Generates ESP-IDF C projects for restricted firmware programs.
- Delegates ESP32 build, flash, and monitor to `idf.py`.
- Generates Pico SDK and Zephyr project scaffolds.
- Passes its current test suite.

### 2. What Flint Hardware Does Not Do

Not currently implemented:

- No general Dart compiler for microcontrollers.
- No arbitrary Dart-to-C/C++/Rust/Python transpiler.
- No Dart VM on ESP32/RP2040/STM32/nRF firmware.
- No physical Linux/Raspberry Pi `HardwareBoard` backend.
- No Dart FFI backend.
- No Rust backend or generator.
- No generic CLI command that consumes a user's Dart source file and compiles it.
- No end-to-end Pico/Zephyr build/flash command.
- No complete Zephyr GPIO lowering.
- No working camera, TFLite Micro, BLE, ESP-NOW mesh, I2C/SPI/UART/ADC firmware implementations beyond descriptors/logging/scaffolds.
- No physical hardware tests in normal CI.

### 3. Does a Compiler or Transpiler Actually Exist?

A general compiler/transpiler does not exist.

What exists is:

- A typed firmware IR model.
- A fluent Dart builder that constructs that IR.
- Several emitters/project generators that lower that IR into other languages or project files.

The docs correctly describe future compiler work as an analyzer front end for a restricted Dart hardware subset (`doc/compiler_design.md:45`). That future compiler is not present in the current source.

### 4. Best Architecture for Linux Boards and Microcontrollers

Use two separate execution models.

#### Linux-based boards

Run Dart on the board as a normal Linux process:

```text
Dart app on Raspberry Pi / Linux SBC
  -> Flint HardwareBoard API
    -> Linux backend
      -> Rust or C native library through Dart FFI
        -> Linux GPIO cdev, I2C, SPI, UART, PWM, ADC
```

This supports rich Dart logic, async workflows, telemetry, and local services.

#### Microcontrollers

Keep Dart host-side and generate firmware:

```text
Dart authoring
  -> restricted Flint IR
    -> target validation
      -> ESP-IDF / Pico SDK / Zephyr / Rust embedded generator
        -> vendor build tools
          -> standalone firmware image
```

This respects MCU memory, startup, timing, and toolchain constraints.

#### Hybrid robotics

For advanced robots:

```text
Dart host/SBC/phone application
  -> typed Flint device protocol
    -> serial / USB CDC / BLE / Wi-Fi
      -> small MCU firmware agent
        -> real-time GPIO/PWM/I2C/SPI/ADC
```

This avoids pretending that every Dart feature can run on a microcontroller while still keeping developer code mostly in Dart.

### 5. Is Rust Necessary or Optional?

Rust is optional for the current architecture.

Use Rust where it clearly improves the system:

- Linux SBC native backend.
- Safe protocol parser/framer.
- Embedded firmware generation for selected targets.
- Shared low-level HAL work.

Do not require Rust for the entire project. The current C SDK generator path is practical for ESP-IDF and Pico SDK, and Zephyr is C-first. Rust should be introduced as a backend option, not a replacement for Dart or existing vendor SDK paths.

### 6. Practical Implementation Roadmap

#### Phase 1: Make current capabilities precise

- Update docs and README to distinguish implemented, scaffolded, planned, and research features.
- Add a generated-code support matrix for each operation and backend.
- Mark ESP32-S3 as incomplete until a real profile and `CONFIG_IDF_TARGET` handling exist.
- Fix generated manifests for Pico/Zephyr to use valid JSON instead of `program.toJson().toString()`.

#### Phase 2: Complete one physical vertical slice

- Choose ESP32 DevKit as the first fully verified MCU.
- Expand ESP-IDF lowering for:
  - digital output
  - digital input with pull modes
  - PWM/LEDC
  - UART logging/serial
- Add golden tests for generated C.
- Add an opt-in hardware-in-loop test tag and lab docs.
- Build generated ESP-IDF projects in CI with a pinned ESP-IDF version.

#### Phase 3: Linux SBC backend

- Create `LinuxHardwareBoard` as a separate backend.
- Prefer Rust FFI or a small C adapter for GPIO cdev, I2C, SPI, serial, and PWM.
- Keep native handles out of public Dart APIs.
- Add Raspberry Pi examples that run Dart directly on Linux.

#### Phase 4: Strengthen the IR

- Add operation coverage for:
  - I2C transactions
  - SPI transfers
  - UART read/write
  - ADC reads
  - interrupts/edge events
  - timers
  - task ownership and resource lifetimes
- Add target capability validation before codegen.
- Add a stable manifest schema with target, toolchain, generated files, flash layout, and operation list.

#### Phase 5: Project generators

- ESP-IDF: move from blink-only to reusable components.
- Pico SDK: add build/flash orchestration and validate actual UF2 output.
- Zephyr: replace GPIO comments with real device tree/GPIO API calls.
- Arduino/PlatformIO: add optional project generation, not just source emission.
- MicroPython: add optional upload/run support.

#### Phase 6: Optional Rust track

- Add `RustEmitter` for a small subset of IR.
- Add an embedded Rust project generator for one target only after toolchain proof.
- Add a Rust-based Linux backend only after FFI packaging strategy is clear.
- Keep C SDK generation as the baseline until Rust backends are tested on hardware.

#### Phase 7: Constrained Dart compiler front end

- Use the Dart analyzer to accept only a documented restricted subset.
- Reject unsupported Dart features with source diagnostics.
- Lower accepted code into the existing `FirmwareProgram` IR.
- Do not call it general Dart compilation.

## Current vs Proposed Functionality

| Area | Current implementation | Proposed direction |
| --- | --- | --- |
| Developer language | Dart builder APIs and simulator code | Keep Dart as primary authoring language |
| Arbitrary Dart compilation | Not implemented | Add optional constrained analyzer front end later |
| Runtime hardware API | Interfaces plus simulator | Add Linux SBC physical backend |
| ESP32 | ESP-IDF C generation plus `idf.py` build/flash/monitor | Complete GPIO/PWM/I2C/SPI/UART/ADC and hardware tests |
| ESP32-CAM | Profile and descriptors; camera logs only | Real camera/TFLite Micro backend if prioritized |
| ESP32-S3 | Declared target but no profile | Add real profile and IDF target handling or mark unsupported |
| RP2040 | Pico SDK project generation | Add build/flash and physical validation |
| STM32/nRF | Zephyr project scaffolds | Generate real Zephyr GPIO/PWM/devicetree code |
| Arduino | C++ source emission only | Optional PlatformIO/Arduino project generator |
| MicroPython | `main.py` emission only | Optional upload/run integration |
| Rust | Not present | Optional backend/generator, especially Linux FFI |
| Communication | ESP-IDF commands; serial candidate listing | Formal serial/BLE/Wi-Fi protocol for hybrid systems |

## Technical Risks and Trade-Offs

### Capability overclaiming

README and docs contain broad claims such as multi-MCU native binaries, Edge AI, Bluetooth, mesh, and simulation. The code includes descriptors and scaffolds for many of these, but not complete physical implementations. The project should label feature maturity precisely.

### IR expressiveness

The IR is intentionally small. This makes generators simple and testable, but it cannot represent arbitrary control flow, sensor reads, conditions, interrupts, concurrency, dynamic data structures, or real-time ownership yet.

### Backend divergence

ESP-IDF, Pico SDK, Zephyr, Arduino, MicroPython, ROS 2, and future Rust all have different capabilities and runtime models. A shared IR must encode capability requirements explicitly or emitters will silently produce partial behavior.

### Toolchain complexity

ESP-IDF, Pico SDK, Zephyr, Rust embedded targets, Arduino, and MicroPython all require different installation, build, and flash workflows. The CLI should surface exactly which external tool owns each step.

### Rust adoption cost

Rust can improve safety and Linux backend quality, but adding Rust also adds packaging, cross-compilation, toolchain, FFI, and CI complexity. It should be introduced behind backend boundaries.

### Dart-on-MCU runtime risk

A Dart VM or Dart-semantics runtime on microcontrollers would be a major research project. Current docs correctly warn against presenting this as a linker flag. The practical near-term route is IR-to-native firmware.

### Physical validation

Tests currently verify generated fragments and simulator behavior. They do not prove every generated project builds or runs on physical hardware. Hardware-in-loop tests should stay opt-in but must exist before claiming board support as complete.

## Proposed Dart + Rust Architecture Diagram

```mermaid
flowchart TD
    A[Dart developer code] --> B{Execution target}

    B --> C[Linux SBC / host runtime]
    C --> D[HardwareBoard public Dart API]
    D --> E[Linux backend package]
    E --> F[Dart FFI boundary]
    F --> G[Rust native library]
    G --> H[GPIO cdev / I2C / SPI / UART / PWM / ADC]

    B --> I[Standalone microcontroller firmware]
    I --> J[Restricted Dart builder or analyzer front end]
    J --> K[FirmwareProgram IR]
    K --> L[Target validation and capability checks]
    L --> M{Generator}
    M --> N[ESP-IDF C]
    M --> O[Pico SDK C]
    M --> P[Zephyr C]
    M --> Q[Optional embedded Rust]
    N --> R[Vendor build and flash tools]
    O --> R
    P --> R
    Q --> R
    R --> S[Standalone MCU firmware, no Dart runtime]

    B --> T[Hybrid robot]
    T --> U[Dart host controller]
    U --> V[Typed device protocol]
    V --> W[Serial / USB CDC / BLE / Wi-Fi]
    W --> X[Rust or C MCU firmware agent]
    X --> Y[Real-time physical I/O]
```

## Bottom Line

Flint Hardware currently has a promising Dart-first architecture, a real simulator, a small typed firmware IR, and several code/project generators. It does not yet have a general compiler, a physical Linux backend, or complete multi-MCU hardware support.

The best next step is not to replace Dart with Rust. The best next step is to preserve Dart as the authoring and orchestration layer, make the IR and support matrix explicit, complete one physical vertical slice end to end, and then add Rust where it strengthens low-level backends or firmware generation.
