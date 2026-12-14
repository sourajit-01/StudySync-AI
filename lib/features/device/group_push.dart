import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'study_reminders.dart';

/// Opt-in registration for anonymous group-activity notifications on Android.
/// Push never carries message text, names, account IDs, or group IDs.
class GroupPush extends ChangeNotifier {
  GroupPush._();

  static final instance = GroupPush._();
  static const _installationKey = 'study_sync.fcm_installation.v1';
  static const _optInKey = 'study_sync.fcm_owner.v1';
  static const _pendingDeleteKey = 'study_sync.fcm_pending_token_delete.v1';
  static const _networkTimeout = Duration(seconds: 8);

  final _prefs = SharedPreferencesAsync();
  StreamSubscription<User?>? _authChanges;
  StreamSubscription<String>? _tokenChanges;
  Future<void> _pending = Future.value();
  String? _installationId;
  String? _registeredUid;
  String? _suppressedUid;
  bool enabled = false;
  bool busy = false;
  String? message;
  bool enabledFor(String? uid) =>
      enabled && uid != null && _registeredUid == uid;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Call after Firebase initialization. Passive startup never requests the
  /// notification permission or registers a device not previously opted in.
  void start() {
    if (!supported || Firebase.apps.isEmpty || _authChanges != null) return;
    _authChanges = FirebaseAuth.instance.idTokenChanges().listen((user) {
      unawaited(_serialize(() => _restore(user)));
    });
  }

  Future<void> _restore(User? candidate) async {
    final uid = candidate?.uid;
    final user = FirebaseAuth.instance.currentUser;
    if (uid != user?.uid) return; // Callback for an obsolete auth session.
    if (uid == null || uid != _registeredUid) {
      await _tokenChanges?.cancel();
      _tokenChanges = null;
      _registeredUid = null;
    }
    await _finishPendingRevocation();
    final optedIn = await _prefs.getString(_optInKey);
    enabled =
        uid != null &&
        uid != _suppressedUid &&
        optedIn == uid &&
        user?.emailVerified == true;
    message = null;
    if (!enabled || uid == null) {
      await FirebaseMessaging.instance
          .setAutoInitEnabled(false)
          .timeout(_networkTimeout);
      return;
    }
    final notifications = await FirebaseMessaging.instance
        .getNotificationSettings()
        .timeout(_networkTimeout);
    if (!_permissionGranted(notifications)) {
      enabled = false;
      await _remove(uid);
      message =
          'Allow notifications in phone settings to receive group alerts.';
      return;
    }
    // Token registration is called only after a previously recorded opt-in.
    await FirebaseMessaging.instance
        .setAutoInitEnabled(true)
        .timeout(_networkTimeout);
    await _publishToken(uid);
    _listenTokens(uid);
  }

  bool _permissionGranted(NotificationSettings value) =>
      value.authorizationStatus == AuthorizationStatus.authorized ||
      value.authorizationStatus == AuthorizationStatus.provisional;

  Future<void> setEnabled(bool want) {
    if (!supported || Firebase.apps.isEmpty) return Future.value();
    start();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return _serialize(() async {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.uid != uid) {
        message = 'Sign in again to update group alerts.';
        return;
      }
      if (want) {
        if (!user.emailVerified) {
          message = 'Verify your email first to enable group alerts.';
          return;
        }
        _suppressedUid = null;
        await _finishPendingRevocation();
        final permission = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: false,
          sound: true,
        );
        if (!_permissionGranted(permission)) {
          message =
              'Allow notifications in phone settings to receive group alerts.';
          return;
        }
        await user.getIdToken(true).timeout(_networkTimeout);
        try {
          await FirebaseMessaging.instance
              .setAutoInitEnabled(true)
              .timeout(_networkTimeout);
          await _publishToken(user.uid);
          // Persist only once Firestore accepted the opt-in registration.
          await _prefs.setString(_optInKey, user.uid);
          enabled = true;
          message = null;
          _listenTokens(user.uid);
        } catch (_) {
          _suppressedUid = user.uid;
          await _remove(user.uid);
          rethrow;
        }
      } else {
        _suppressedUid = user.uid;
        await _remove(user.uid);
      }
    });
  }

  /// Best-effort cleanup while Firestore still has the current account token.
  /// Never blocks account sign-out if the network is unreachable.
  Future<void> beforeSignOut() {
    if (!supported || Firebase.apps.isEmpty) return Future.value();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Future.value();
    _suppressedUid = uid;
    return _serialize(() async {
      if (await _prefs.getString(_optInKey) == uid || _registeredUid == uid) {
        await _remove(uid);
      }
    });
  }

  Future<void> _remove(String uid) async {
    enabled = false;
    _registeredUid = null;
    await _tokenChanges?.cancel();
    _tokenChanges = null;
    await _prefs.setBool(_pendingDeleteKey, true);
    bool recordRemoved = false;
    bool tokenDeleted = false;
    // Local opt-in must remain cleared even if remote cleanup fails.
    if (await _prefs.getString(_optInKey) == uid) {
      await _prefs.remove(_optInKey);
    }
    await Future.wait([
      () async {
        try {
          // Even if the network is unavailable, the delete can be queued.
          final id = await _installation();
          await _row(uid, id).delete().timeout(_networkTimeout);
          recordRemoved = true;
        } catch (_) {}
      }(),
      () async {
        try {
          await FirebaseMessaging.instance
              .setAutoInitEnabled(false)
              .timeout(_networkTimeout);
          // ignore: deprecated_member_use
          await FirebaseMessaging.instance.deleteToken().timeout(
            _networkTimeout,
          );
          tokenDeleted = true;
        } catch (_) {}
      }(),
    ]);
    if (recordRemoved || tokenDeleted) await _prefs.remove(_pendingDeleteKey);
    message = recordRemoved || tokenDeleted ? null : 'Turn off StudySync notifications in phone settings if alerts continue.';
  }

  Future<void> _finishPendingRevocation() async {
    if (await _prefs.getBool(_pendingDeleteKey) != true) return;
    await FirebaseMessaging.instance
        .setAutoInitEnabled(false)
        .timeout(_networkTimeout);
    // ignore: deprecated_member_use
    await FirebaseMessaging.instance.deleteToken().timeout(_networkTimeout);
    await _prefs.remove(_pendingDeleteKey);
  }

  Future<void> _publishToken(String uid, [String? renewed]) async {
    final current = FirebaseAuth.instance.currentUser;
    if (current?.uid != uid ||
        current?.emailVerified != true ||
        _suppressedUid == uid) {
      throw const DeviceFeatureException(
        'Sign in with a verified email first.',
      );
    }
    final token =
        renewed ??
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.getToken().timeout(_networkTimeout);
    if (token == null || token.length < 20 || token.length > 4096) {
      throw const DeviceFeatureException(
        'No push token is available on this device.',
      );
    }
    if (FirebaseAuth.instance.currentUser?.uid != uid ||
        _suppressedUid == uid) {
      throw const DeviceFeatureException('The signed-in account changed.');
    }
    await _row(uid, await _installation())
        .set({'token': token, 'updatedAt': FieldValue.serverTimestamp()})
        .timeout(_networkTimeout);
    _registeredUid = uid;
  }

  void _listenTokens(String uid) {
    // ignore: deprecated_member_use
    _tokenChanges ??= FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      unawaited(
        _serialize(() async {
          if (enabled &&
              FirebaseAuth.instance.currentUser?.uid == uid &&
              await _prefs.getString(_optInKey) == uid) {
            await _publishToken(uid, token);
          }
        }),
      );
    });
  }

  DocumentReference<Map<String, dynamic>> _row(String uid, String id) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('devices')
          .doc(id);

  Future<String> _installation() async {
    final saved = _installationId ?? await _prefs.getString(_installationKey);
    if (saved != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(saved)) {
      return _installationId = saved;
    }
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _prefs.setString(_installationKey, id);
    return _installationId = id;
  }

  Future<void> _serialize(Future<void> Function() action) {
    final next = _pending.then((_) async {
      busy = true;
      notifyListeners();
      try {
        await action();
      } on DeviceFeatureException catch (error) {
        message = error.message;
      } catch (_) {
        message = 'Could not update group alerts. Try again with an internet connection.';
      } finally {
        busy = false;
        notifyListeners();
      }
    });
    _pending = next.then((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }
}

class GroupPushTile extends StatefulWidget {
  const GroupPushTile({super.key, required this.firebaseReady});
  final bool firebaseReady;

  @override
  State<GroupPushTile> createState() => _GroupPushTileState();
}

class _GroupPushTileState extends State<GroupPushTile> {
  void _init() {
    if (widget.firebaseReady) GroupPush.instance.start();
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant GroupPushTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.firebaseReady != widget.firebaseReady) _init();
  }

  @override
  Widget build(BuildContext context) {
    if (!GroupPush.supported ||
        !widget.firebaseReady ||
        Firebase.apps.isEmpty) {
      return const ListTile(
        leading: Icon(Icons.notifications_outlined),
        title: Text('Study group push alerts'),
        subtitle: Text('Available with Firebase on Android.'),
        enabled: false,
      );
    }
    final service = GroupPush.instance;
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) => ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final user = snapshot.data;
          final active = user?.emailVerified == true;
          return SwitchListTile(
            secondary: const Icon(Icons.notifications_outlined),
            title: const Text('Study group push alerts'),
            value: active && service.enabledFor(user?.uid),
            subtitle: Text(
              active
                  ? service.message ??
                        'Opt in on this device. Message text stays private.'
                  : user == null
                  ? 'Sign in to enable alerts.'
                  : 'Verify your email to enable alerts.',
            ),
            onChanged: !active || service.busy ? null : service.setEnabled,
          );
        },
      ),
    );
  }
}
