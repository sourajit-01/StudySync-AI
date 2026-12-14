import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'study_reminders.dart';

void main() {
  test('past reminders fail before contacting a native plugin', () async {
    final reminders = StudyReminders.instance;
    await expectLater(
      reminders.schedule(
        key: 'task:past',
        title: 'Past task',
        when: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
      throwsA(
        isA<DeviceFeatureException>().having(
          (error) => error.message,
          'message',
          contains('in the future'),
        ),
      ),
    );
  });

  test('unsupported-platform failure does not block later requests', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final reminders = StudyReminders.instance;
    await expectLater(
      reminders.schedule(
        key: 'focus',
        title: 'Focus complete',
        when: DateTime.now().add(const Duration(minutes: 5)),
      ),
      throwsA(
        isA<DeviceFeatureException>().having(
          (error) => error.message,
          'message',
          contains('Android and iOS'),
        ),
      ),
    );
    await expectLater(reminders.cancel('focus'), completes);
    await expectLater(reminders.cancelAll(), completes);
  });
}
