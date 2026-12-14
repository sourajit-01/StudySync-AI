import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_lock.dart';

void main() {
  test(
    'lock requires successful device verification and stays enabled',
    () async {
      var persisted = true;
      var accepted = false;
      final prompts = <bool>[];
      final controller = DeviceLockController(
        loadSetting: () async => persisted,
        saveSetting: (value) async => persisted = value,
        hasBiometrics: () async => true,
        authenticate: (biometricOnly) async {
          prompts.add(biometricOnly);
          return accepted;
        },
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.locked, isTrue);
      await controller.unlock();
      expect(controller.locked, isTrue);

      accepted = true;
      await controller.unlock(allowDeviceCredential: true);
      expect(controller.locked, isFalse);
      expect(prompts, [true, false]);
      expect(persisted, isTrue);
      controller.onLifecycle(AppLifecycleState.inactive);
      expect(controller.locked, isFalse);
      controller.onLifecycle(AppLifecycleState.paused);
      expect(controller.locked, isTrue);
    },
  );

  test(
    'enable with enrolled biometrics; disabling also requires verification',
    () async {
      var persisted = false;
      var enrolled = false;
      var accepted = true;
      final controller = DeviceLockController(
        loadSetting: () async => persisted,
        saveSetting: (value) async => persisted = value,
        hasBiometrics: () async => enrolled,
        authenticate: (_) async => accepted,
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.locked, isFalse);
      await controller.setEnabled(true);
      expect(persisted, isFalse);

      enrolled = true;
      await controller.setEnabled(true);
      expect(persisted, isTrue);
      accepted = false;
      await controller.setEnabled(false);
      expect(persisted, isTrue);
    },
  );

  testWidgets('gate keeps the workspace unbuilt until unlocked', (
    tester,
  ) async {
    final controller = DeviceLockController(
      loadSetting: () async => true,
      saveSetting: (_) async {},
      hasBiometrics: () async => true,
      authenticate: (_) async => true,
    );
    addTearDown(controller.dispose);
    var built = false;
    await tester.pumpWidget(
      MaterialApp(
        home: DeviceLockGate(
          controller: controller,
          child: Builder(
            builder: (_) {
              built = true;
              return const Text('Private notes');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(built, isFalse);
    expect(find.text('Private notes'), findsNothing);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(built, isTrue);
    expect(find.text('Private notes'), findsOneWidget);
    controller.onLifecycle(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(find.text('Private notes'), findsNothing);
  });

  test('preference failure is locked and retryable', () async {
    var fails = true;
    final controller = DeviceLockController(
      loadSetting: () async {
        if (fails) throw StateError('disk unavailable');
        return false;
      },
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.loaded, isFalse);
    expect(controller.locked, isTrue);
    fails = false;
    await controller.load();
    expect(controller.loaded, isTrue);
    expect(controller.locked, isFalse);
  });
}
