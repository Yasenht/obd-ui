import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _VinDevice extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  Completer<String>? response;
  final commands = <String>[];

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) {
    commands.add(command);
    return response!.future;
  }

  @override
  Future<void> dispose() => states.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'registration VIN reuses VIN command without an active vehicle and prevents overlap',
      () async {
    final device = _VinDevice()..response = Completer<String>();
    final controller = AppController(bleService: device)..startServices();
    device.states.add(ObdConnectionStatus.connected);
    await Future<void>.delayed(Duration.zero);
    final pending = controller.readVinForRegistration();
    expect(await controller.readVinForRegistration(), isNull);
    expect(device.commands, ['VIN\r']);
    device.response!.complete('VIN=1HGCM82633A004352');
    expect(await pending, '1HGCM82633A004352');
    expect(controller.vehicleDetails, isNull);
    controller.dispose();
  });

  test('invalid, failed and disconnected VIN responses return null', () async {
    final device = _VinDevice();
    final controller = AppController(bleService: device)..startServices();
    expect(await controller.readVinForRegistration(), isNull);
    device.states.add(ObdConnectionStatus.connected);
    await Future<void>.delayed(Duration.zero);
    for (final value in ['N/A', 'NO DATA', '', '1HGCM82633A00435I']) {
      device.response = Completer<String>()..complete(value);
      expect(await controller.readVinForRegistration(), isNull);
    }
    device.response = Completer<String>();
    final pending = controller.readVinForRegistration();
    device.states.add(ObdConnectionStatus.disconnected);
    await Future<void>.delayed(Duration.zero);
    device.response!.complete('VIN=1HGCM82633A004352');
    expect(await pending, isNull);
    controller.dispose();
  });
}
