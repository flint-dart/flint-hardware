import 'dart:convert';
import 'dart:io';

import 'package:flint_hardware/flint_hardware.dart';

// These are artifact/process preflight fixtures, not compiled firmware or Wokwi.
Future<void> writeFakeEspIdfBuild(EspIdfProject project) async {
  final Map<String, String> files = <String, String>{
    '0x1000': 'bootloader/bootloader.bin',
    '0x8000': 'partition_table/partition-table.bin',
    '0x10000': '${project.projectName}.bin',
  };
  for (final String name in <String>[
    ...files.values,
    '${project.projectName}.elf'
  ]) {
    final File file = File('${project.directory.path}/build/$name');
    await file.parent.create(recursive: true);
    await file.writeAsString('NOT REAL FIRMWARE: unit test fixture');
  }
  await project.flasherArguments.writeAsString(jsonEncode(<String, Object?>{
    'flash_files': files,
  }));
}

Future<WokwiToolchain> stubWokwi(Directory directory,
    {int exitCode = 0, bool token = true, bool hang = false}) async {
  final File script =
      File('${directory.path}/wokwi_stub.${Platform.isWindows ? 'cmd' : 'sh'}');
  await script.writeAsString(Platform.isWindows
      ? '@echo off\r\nif "%1"=="--version" (\r\n'
          'echo STUB Wokwi CLI\r\nexit /b 0\r\n)\r\n'
          'echo %*\r\n${hang ? ':wait\r\ngoto wait\r\n' : 'exit /b $exitCode\r\n'}'
      : '#!/bin/sh\nif [ "\$1" = "--version" ]; then\n'
          'echo "STUB Wokwi CLI"\nexit 0\nfi\n'
          'printf "%s\\n" "\$*"\n'
          '${hang ? 'while :; do :; done\n' : 'exit $exitCode\n'}');
  if (!Platform.isWindows) {
    final ProcessResult result =
        await Process.run('chmod', <String>['+x', script.path]);
    if (result.exitCode != 0) {
      throw StateError('Could not make stub executable.');
    }
  }
  return WokwiToolchain(executable: script.path, environment: <String, String>{
    'WOKWI_CLI_TOKEN': token ? 'stub-token-not-a-credential' : '',
  });
}
