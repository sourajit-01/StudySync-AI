import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'app.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'features/account/sign_in_screen.dart';
import 'features/device/device_lock.dart';
import 'features/device/group_push.dart';
import 'features/tools/study_ai_client.dart';

const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
const _appId = String.fromEnvironment('FIREBASE_APP_ID');
const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
const _storage = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Bootstrap());
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();
  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late Future<(Database, SharedPreferences, bool)> _boot =
      _initializeWithSplash();
  final _lock = DeviceLockController();
  @override
  void dispose() {
    _lock.dispose();
    super.dispose();
  }

  Future<void> _holdSplash() async {
    await WidgetsBinding.instance.endOfFrame;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await const MethodChannel('dev.studysync/splash')
            .invokeMethod<bool>('waitForNativeSplash')
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Continue if the native splash callback is unavailable.
      }
    }

    await Future<void>.delayed(const Duration(milliseconds: 1500));
  }

  Future<(Database, SharedPreferences, bool)> _initializeWithSplash() async {
    final splash = _holdSplash();

    try {
      return await _initialize();
    } finally {
      await splash;
    }
  }

  Future<(Database, SharedPreferences, bool)> _initialize() async {
    final db = await StudyStore.open();
    final prefs = await SharedPreferences.getInstance();
    var firebase = Firebase.apps.isNotEmpty;
    final hasOverrides = [
      _projectId,
      _appId,
      _apiKey,
      _senderId,
    ].every((value) => value.isNotEmpty);
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (!firebase && (hasOverrides || isAndroid)) {
      try {
        await Firebase.initializeApp(
          options: hasOverrides
              ? const FirebaseOptions(
                  apiKey: _apiKey,
                  appId: _appId,
                  messagingSenderId: _senderId,
                  projectId: _projectId,
                  storageBucket: _storage == '' ? null : _storage,
                )
              : null,
        );
        firebase = true;
      } catch (e) {
        debugPrint(
          'Firebase setup failed (${e.runtimeType}). Running on-device.',
        );
      }
    }
    if (firebase) GroupPush.instance.start();
    return (db, prefs, firebase);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _boot,
    builder: (context, snap) {
      final config = snap.data;
      if (config == null)
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'StudySync AI',
          theme: StudyTheme.build(Brightness.light),
          darkTheme: StudyTheme.build(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const StudyMark(size: 65),
                  const SizedBox(height: 13),
                  const Text(
                    'StudySync AI',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (snap.hasError) ...[
                    const Text('Could not open your local study workspace.'),
                    TextButton(
                      onPressed: () => setState(() => _boot = _initialize()),
                      child: const Text('Retry'),
                    ),
                  ] else
                    const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                ],
              ),
            ),
          ),
        );
      final (db, prefs, firebase) = config;
      return StudyApp(
        preferences: prefs,
        lockController: _lock,
        home: _Entry(
          db: db,
          preferences: prefs,
          firebaseReady: firebase,
          lock: _lock,
        ),
      );
    },
  );
}

class _Entry extends StatefulWidget {
  const _Entry({
    required this.db,
    required this.preferences,
    required this.firebaseReady,
    required this.lock,
  });
  final Database db;
  final SharedPreferences preferences;
  final bool firebaseReady;
  final DeviceLockController lock;
  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  late bool guest = widget.preferences.getBool('continue_on_device') ?? false;
  void _goGuest() {
    setState(() => guest = true);
    widget.preferences.setBool('continue_on_device', true);
  }

  void _showSignIn() {
    setState(() => guest = false);
    widget.preferences.setBool('continue_on_device', false);
  }

  Widget _gate(User? user) {
    if (user == null && !guest)
      return SignInScreen(
        onGuest: _goGuest,
        firebaseReady: widget.firebaseReady,
      );
    return _StoredWorkspace(
      key: ValueKey((user?.uid, user?.emailVerified)),
      user: user,
      db: widget.db,
      firebaseReady: widget.firebaseReady,
      lock: widget.lock,
      onShowSignIn: _showSignIn,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.firebaseReady) return _gate(null);
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) => _gate(snapshot.data),
    );
  }
}

class _StoredWorkspace extends StatefulWidget {
  const _StoredWorkspace({
    super.key,
    required this.user,
    required this.db,
    required this.firebaseReady,
    required this.lock,
    required this.onShowSignIn,
  });
  final User? user;
  final Database db;
  final bool firebaseReady;
  final DeviceLockController lock;
  final VoidCallback onShowSignIn;
  @override
  State<_StoredWorkspace> createState() => _StoredWorkspaceState();
}

class _StoredWorkspaceState extends State<_StoredWorkspace> {
  late final StudyStore store;
  late final Future<void> ready;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
  @override
  void initState() {
    super.initState();
    final user = widget.user;
    final db = user == null ? null : FirebaseFirestore.instance;
    final records = db
        ?.collection('users')
        .doc(user!.uid)
        .collection('records');
    store = StudyStore(
      database: widget.db,
      scope: user?.uid ?? 'guest',
      requestStudySkill: user?.emailVerified == true && StudyAiClient.configured
          ? (topic) => StudyAiClient.request(topic, expectedUid: user!.uid)
          : null,
      writeCloud: records == null || db == null
          ? null
          : (record) => db.runTransaction((transaction) async {
              final doc = records.doc(record.key);
              final server = await transaction.get(doc);
              final remote = server.data()?['updatedAt'];
              final time = remote is Timestamp
                  ? remote.millisecondsSinceEpoch
                  : remote;
              if (time is! int || time < record.updatedAt)
                transaction.set(doc, record.cloudJson());
            }),
    );
    ready = _load(records);
  }

  Future<void> _load(CollectionReference<Map<String, dynamic>>? records) async {
    await store.load();
    if (!mounted) return;
    if (records != null)
      sub = records.snapshots().listen(
        (snapshot) async {
          final remote = <StudyRecord>[];
          for (final doc in snapshot.docs) {
            final row = doc.data();
            final c = row['collection'],
                id = row['id'],
                data = row['data'],
                updated = row['updatedAt'];
            if (c is String && id is String && data is Map) {
              final ms = updated is Timestamp
                  ? updated.millisecondsSinceEpoch
                  : updated;
              if (ms is int)
                remote.add(
                  StudyRecord(
                    c,
                    id,
                    data.cast<String, dynamic>(),
                    ms,
                    removed: row['removed'] == true,
                  ),
                );
            }
          }
          try {
            await store.merge(remote);
            if (!snapshot.metadata.isFromCache) await store.sync();
          } catch (e) {
            debugPrint('Could not cache cloud records (${e.runtimeType}).');
          }
        },
        onError: (Object e) {
          debugPrint('Cloud listener unavailable (${e.runtimeType}).');
        },
      );
  }

  @override
  void dispose() {
    sub?.cancel();
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: ready,
    builder: (context, snapshot) {
      if (snapshot.hasError)
        return const Scaffold(
          body: Center(
            child: Text(
              'Could not load this workspace. Reopen the app to retry.',
            ),
          ),
        );
      if (snapshot.connectionState != ConnectionState.done)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      return Workspace(
        store: store,
        firebaseReady: widget.firebaseReady,
        lockController: widget.lock,
        onShowSignIn: widget.user == null ? widget.onShowSignIn : null,
      );
    },
  );
}
