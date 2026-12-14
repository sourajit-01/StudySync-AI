import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as zone_data;
import 'package:timezone/timezone.dart' as tz;

class DeviceFeatureException implements Exception {
  const DeviceFeatureException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// One-shot OS notifications. Inexact delivery works without special alarm
/// access. Android may delay those reminders in power-saving modes.
class StudyReminders {
  StudyReminders._();

  static final instance = StudyReminders._();
  static const _idsKey = 'study_sync.reminder_ids.v1';

  final _plugin = FlutterLocalNotificationsPlugin();
  final _prefs = SharedPreferencesAsync();
  Future<void>? _initializing;
  Future<void> _pending = Future.value();
  Map<String, int>? _registeredIds;

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static const _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'study_sync_reminders_v1',
      'Study reminders',
      channelDescription: 'Planner and focus timer reminders',
      importance: Importance.high,
      priority: Priority.high,
      visibility: NotificationVisibility.private,
    ),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> _ensureReady() async {
    if (!supported) {
      throw const DeviceFeatureException(
        'Scheduled reminders are available on Android and iOS.',
      );
    }
    try {
      await (_initializing ??= _init());
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  Future<void> _init() async {
    zone_data.initializeTimeZones();
    final result = await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_study'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    if (result == false) {
      throw const DeviceFeatureException(
        'Could not initialize phone notifications.',
      );
    }
  }

  /// Request only after the user explicitly chooses to schedule a reminder.
  Future<void> _ensurePermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _android;
      if (await android?.areNotificationsEnabled() == true ||
          await android?.requestNotificationsPermission() == true) {
        return;
      }
    } else {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (await ios?.requestPermissions(alert: true, sound: true) == true) {
        return;
      }
    }
    throw const DeviceFeatureException(
      'Notifications are off. Allow them in phone settings, then try again.',
    );
  }

  Future<void> schedule({
    required String key,
    required String title,
    required DateTime when,
    String body = 'Time to study.',
    bool exact = false,
  }) => _serialize(() async {
    if (key.trim().isEmpty || title.trim().isEmpty) {
      throw const DeviceFeatureException('A reminder needs a title.');
    }
    if (!when.isAfter(DateTime.now())) {
      throw const DeviceFeatureException('Pick a reminder time in the future.');
    }
    await _ensureReady();
    await _ensurePermission();

    final android = _android;
    final exactMode = exact && android != null;
    // Special alarm permissions are never requested automatically.
    if (exact &&
        android != null &&
        await android.canScheduleExactNotifications() != true) {
      throw const DeviceFeatureException(
        'Exact alarms are off. Enable Alarms and reminders in phone settings, or use a standard reminder.',
      );
    }

    if (!when.isAfter(DateTime.now())) {
      throw const DeviceFeatureException(
        'That time passed while notifications were being enabled. Pick a later time.',
      );
    }

    final ids = await _ids();
    final existingId = ids[key];
    final nextId =
        existingId ??
        (ids.values.fold(0, (max, id) => id > max ? id : max) + 1);
    if (existingId == null) {
      await _save({...ids, key: nextId});
    }
    // Convert the absolute instant to UTC. This avoids relying on ambiguous
    // device timezone abbreviations and still delivers at the chosen instant.
    try {
      await _plugin.zonedSchedule(
        id: nextId,
        title: title.trim(),
        body: body,
        scheduledDate: tz.TZDateTime.from(when.toUtc(), tz.UTC),
        notificationDetails: _notificationDetails,
        androidScheduleMode: exactMode
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {
      if (existingId == null) {
        await _save({...ids});
      }
      rethrow;
    }
  });

  Future<void> cancel(String key) => _serialize(() async {
    if (!supported) return; // No reminder could have been registered here.
    final ids = await _ids();
    final id = ids[key];
    if (id == null) return;
    await _ensureReady();
    await _plugin.cancel(id: id);
    await _save({...ids}..remove(key));
  });

  /// Remove app notifications on sign-out, if the app shares one local profile.
  Future<void> cancelAll() => _serialize(() async {
    if (!supported) return;
    await _ensureReady();
    await _plugin.cancelAll();
    await _save({});
  });

  Future<Map<String, int>> _ids() async {
    final cached = _registeredIds;
    if (cached != null) return cached;
    final stored = await _prefs.getString(_idsKey);
    final decoded = stored == null ? null : jsonDecode(stored);
    final map = decoded is Map
        ? <String, int>{
            for (final item in decoded.entries)
              if (item.key is String && item.value is int && item.value > 0)
                item.key as String: item.value as int,
          }
        : <String, int>{};
    return _registeredIds = map;
  }

  Future<void> _save(Map<String, int> ids) async {
    await _prefs.setString(_idsKey, jsonEncode(ids));
    _registeredIds = ids;
  }

  Future<void> _serialize(Future<void> Function() action) {
    final next = _pending.then((_) async {
      try {
        await action();
      } on DeviceFeatureException {
        rethrow;
      } on MissingPluginException {
        throw const DeviceFeatureException(
          'Phone notifications need a native app build. Rebuild and try again.',
        );
      } catch (_) {
        throw const DeviceFeatureException(
          'Could not update the reminder. Try again.',
        );
      }
    });
    // A failed request must not block any later schedule or cancellation.
    _pending = next.then((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }
}
