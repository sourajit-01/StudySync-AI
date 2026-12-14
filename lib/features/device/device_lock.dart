import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An optional on-device privacy lock. It does not replace Firebase auth.
class DeviceLockController extends ChangeNotifier {
  DeviceLockController({
    Future<bool> Function()? loadSetting,
    Future<void> Function(bool)? saveSetting,
    Future<bool> Function()? hasBiometrics,
    Future<bool> Function(bool biometricOnly)? authenticate,
  }) : _loadSetting = loadSetting ?? _readSetting,
       _saveSetting = saveSetting ?? _writeSetting,
       _hasBiometrics = hasBiometrics ?? _checkBiometrics,
       _authenticate = authenticate ?? _requestAuthentication;

  static const _preferenceKey = 'study_sync.device_lock.enabled';
  static final _prefs = SharedPreferencesAsync();
  static final _auth = LocalAuthentication();

  final Future<bool> Function() _loadSetting;
  final Future<void> Function(bool) _saveSetting;
  final Future<bool> Function() _hasBiometrics;
  final Future<bool> Function(bool) _authenticate;
  bool _disposed = false;
  bool _backgrounded = false;

  bool loaded = false;
  bool busy = false;
  bool enabled = false;
  bool locked = true;
  String? errorMessage;

  static bool get supportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<bool> _readSetting() async =>
      supportedPlatform && (await _prefs.getBool(_preferenceKey) ?? false);

  static Future<void> _writeSetting(bool value) =>
      _prefs.setBool(_preferenceKey, value);

  static Future<bool> _checkBiometrics() async =>
      supportedPlatform && (await _auth.getAvailableBiometrics()).isNotEmpty;

  static Future<bool> _requestAuthentication(bool biometricOnly) async {
    if (!supportedPlatform) return false;
    return _auth.authenticate(
      localizedReason: 'Confirm your identity to unlock StudySync.',
      biometricOnly: biometricOnly,
      persistAcrossBackgrounding: true,
      sensitiveTransaction: true,
    );
  }

  Future<void> load() async {
    if (loaded || busy) return;
    busy = true;
    errorMessage = null;
    _update();
    try {
      // Ignore preferences on unsupported platforms. On Android/iOS a read
      // failure must not expose a previously locked workspace.
      enabled = await _loadSetting();
      locked = enabled;
      loaded = true;
    } catch (_) {
      locked = true;
      errorMessage = 'Could not read the privacy lock setting. Try again.';
    } finally {
      busy = false;
      _update();
    }
  }

  /// Verifies the OS identity before enabling or disabling the safeguard.
  Future<void> setEnabled(bool value) async {
    if (!loaded || busy || locked || value == enabled) return;
    busy = true;
    errorMessage = null;
    _update();
    try {
      if (value && !await _hasBiometrics()) {
        errorMessage =
            'Set up fingerprint or face unlock in phone settings first.';
        return;
      }
      if (!await _authenticate(value)) {
        errorMessage = 'Device verification was not completed.';
        return;
      }
      await _saveSetting(value);
      enabled = value;
      locked = value && _backgrounded;
    } catch (_) {
      errorMessage =
          'Could not update App lock. Check your device settings and retry.';
    } finally {
      busy = false;
      _update();
    }
  }

  /// Re-lock only on actual backgrounding, not when the OS prompt goes inactive.
  void onLifecycle(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _backgrounded = true;
      if (enabled && !locked) {
        locked = true;
        errorMessage = null;
        _update();
      }
    }
  }

  Future<void> unlock({bool allowDeviceCredential = false}) async {
    if (!loaded || !enabled || !locked || busy) return;
    busy = true;
    errorMessage = null;
    _update();
    try {
      final accepted = await _authenticate(!allowDeviceCredential);
      if (!accepted) {
        errorMessage = 'Device verification was not completed.';
      } else if (!_backgrounded) {
        locked = false;
      }
    } on LocalAuthException catch (e) {
      errorMessage = switch (e.code) {
        LocalAuthExceptionCode.noBiometricHardware =>
          'Biometrics are unavailable. Try your device passcode.',
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          'Biometrics are locked. Try your device passcode.',
        _ => 'Could not unlock with that method. Try again or use your device passcode.',
      };
    } catch (_) {
      errorMessage = 'Could not start device verification. Please try again.';
    } finally {
      busy = false;
      _update();
    }
  }

  void _update() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class DeviceLockGate extends StatefulWidget {
  const DeviceLockGate({
    super.key,
    required this.controller,
    required this.child,
  });

  final DeviceLockController controller;
  final Widget child;

  @override
  State<DeviceLockGate> createState() => _DeviceLockGateState();
}

class _DeviceLockGateState extends State<DeviceLockGate>
    with WidgetsBindingObserver {
  var _openedOnce = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(widget.controller.load());
  }

  @override
  void didUpdateWidget(covariant DeviceLockGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _openedOnce = false;
      unawaited(widget.controller.load());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.controller.onLifecycle(state);
    if (widget.controller.locked) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final lock = widget.controller;
      final open = lock.loaded && !lock.locked;
      _openedOnce |= open;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (_openedOnce)
            Positioned.fill(
              child: ExcludeFocus(
                excluding: !open,
                child: ExcludeSemantics(
                  excluding: !open,
                  child: TickerMode(
                    enabled: open,
                    child: Offstage(offstage: !open, child: widget.child),
                  ),
                ),
              ),
            ),
          if (!open) Positioned.fill(child: _LockedWorkspace(controller: lock)),
        ],
      );
    },
  );
}

class _LockedWorkspace extends StatelessWidget {
  const _LockedWorkspace({required this.controller});
  final DeviceLockController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 370),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.fingerprint,
                    size: 68,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 20),
                  Text('StudySync', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(
                    controller.errorMessage ??
                        (controller.loaded
                            ? 'Unlock your private study workspace.'
                            : 'Opening your study workspace…'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  if (controller.busy)
                    const CircularProgressIndicator()
                  else if (!controller.loaded)
                    FilledButton(
                      onPressed: controller.load,
                      child: const Text('Retry'),
                    )
                  else ...[
                    FilledButton.icon(
                      icon: const Icon(Icons.fingerprint),
                      onPressed: () => controller.unlock(),
                      label: const Text('Unlock'),
                    ),
                    TextButton(
                      onPressed: () =>
                          controller.unlock(allowDeviceCredential: true),
                      child: const Text('Use device passcode'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DevicePreferencesTile extends StatelessWidget {
  const DevicePreferencesTile({super.key, required this.controller});
  final DeviceLockController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => SwitchListTile(
      value: controller.enabled,
      secondary: const Icon(Icons.fingerprint),
      title: const Text('Biometric app lock'),
      subtitle: Text(
        controller.errorMessage ??
            (DeviceLockController.supportedPlatform
                ? 'Require device verification when reopening StudySync.'
                : 'Available on supported Android and iOS devices.'),
      ),
      onChanged:
          controller.loaded &&
              !controller.busy &&
              DeviceLockController.supportedPlatform
          ? controller.setEnabled
          : null,
    ),
  );
}
