import '../exceptions/hardware_exception.dart';
import 'firmware_program.dart';

/// Prevents existing exporters from silently dropping the new I/O operations.
void rejectUnsupportedIoOperations(
  FirmwareProgram program, {
  required String backend,
}) {
  void visit(List<FirmwareOperation> operations) {
    for (final FirmwareOperation operation in operations) {
      if (operation is ReadDigitalInput ||
          operation is ConfigureUart ||
          operation is WriteUart ||
          operation is ReadUart) {
        throw UnsupportedCapabilityException(
          capability: operation.runtimeType.toString(),
          backend: backend,
        );
      }
      if (operation is RepeatForever) {
        visit(operation.operations);
      }
    }
  }

  visit(program.operations);
}
