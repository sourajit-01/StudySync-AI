import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

typedef StudyRow = Map<String, dynamic>;
typedef AiRequest = Future<String> Function(String mode, String prompt);
typedef StudySkillRequest = Future<String> Function(String topic);
typedef CloudWrite = Future<void> Function(StudyRecord record);

class StudyRecord {
  const StudyRecord(
    this.collection,
    this.id,
    this.data,
    this.updatedAt, {
    this.removed = false,
    this.dirty = false,
  });
  final String collection, id;
  final StudyRow data;
  final int updatedAt;
  final bool removed, dirty;

  String get key => '${collection}_${id}';

  Map<String, dynamic> cloudJson() => {
    'collection': collection,
    'id': id,
    'data': data,
    'updatedAt': updatedAt,
    'removed': removed,
  };

  StudyRecord clean() =>
      StudyRecord(collection, id, data, updatedAt, removed: removed);
}

class StudyStore extends ChangeNotifier {
  StudyStore({
    this.database,
    this.scope = 'guest',
    this.requestAi,
    this.requestStudySkill,
    this.writeCloud,
  });
  final Database? database;
  final String scope;
  final AiRequest? requestAi;
  final StudySkillRequest? requestStudySkill;
  final CloudWrite? writeCloud;
  final Map<String, StudyRecord> _records = {};
  int _counter = 0;
  int _stamp = 0;
  bool _closed = false, _syncing = false;
  String? syncError;

  bool get aiAvailable => requestAi != null;
  bool get studySkillsAvailable => requestStudySkill != null;
  Future<String> studySkill(String topic) {
    final request = requestStudySkill;
    if (request == null)
      throw StateError('Sign in and verify your email to use study skills.');
    return request(topic);
  }

  bool get cloudEnabled => writeCloud != null;
  int get pendingSync => _records.values.where((r) => r.dirty).length;
  static bool localOnly(String collection) => collection.startsWith('local');

  static Future<Database> open() async => openDatabase(
    '${await getDatabasesPath()}/studysync.sqlite',
    version: 1,
    onCreate: (db, _) => db.execute('''CREATE TABLE records (
          scope TEXT NOT NULL, collection TEXT NOT NULL, id TEXT NOT NULL,
          data TEXT NOT NULL, updatedAt INTEGER NOT NULL, removed INTEGER NOT NULL,
          dirty INTEGER NOT NULL, PRIMARY KEY(scope, collection, id)
        )'''),
  );

  Future<void> load() async {
    final records = await database?.query(
      'records',
      where: 'scope = ?',
      whereArgs: [scope],
    );
    for (final row in records ?? <Map<String, Object?>>[]) {
      final record = StudyRecord(
        row['collection']! as String,
        row['id']! as String,
        (jsonDecode(row['data']! as String) as Map).cast<String, dynamic>(),
        row['updatedAt']! as int,
        removed: row['removed'] == 1,
        dirty: row['dirty'] == 1,
      );
      _records[record.key] = record;
      if (record.updatedAt > _stamp) _stamp = record.updatedAt;
    }
    _emit();
  }

  List<StudyRow> rows(String collection) {
    final selected =
        _records.values
            .where((r) => r.collection == collection && !r.removed)
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return selected.map((r) => {...r.data, 'id': r.id}).toList();
  }

  StudyRow get profile => rows('profile').firstOrNull ?? {};
  DateTime? dateOf(dynamic value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;
  static bool isDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  int _nextStamp() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _stamp = now > _stamp ? now : _stamp + 1;
  }

  Future<void> upsert(String collection, StudyRow row) async {
    final id =
        (row['id'] as String?) ??
        '${DateTime.now().microsecondsSinceEpoch}.${_counter++}';
    final data = {...row}..remove('id');
    await _put(
      StudyRecord(
        collection,
        id,
        data,
        _nextStamp(),
        dirty: cloudEnabled && !localOnly(collection),
      ),
    );
    unawaited(sync());
  }

  Future<void> remove(String collection, String id) async {
    await _put(
      StudyRecord(
        collection,
        id,
        {},
        _nextStamp(),
        removed: true,
        dirty: cloudEnabled && !localOnly(collection),
      ),
    );
    unawaited(sync());
  }

  Future<void> _put(StudyRecord record) async {
    if (_closed) return;
    // A write already queued by a more recent edit must not be overwritten.
    final prev = _records[record.key];
    if (prev != null && prev.updatedAt > record.updatedAt) return;
    _records[record.key] = record;
    await database?.insert('records', {
      'scope': scope,
      'collection': record.collection,
      'id': record.id,
      'data': jsonEncode(record.data),
      'updatedAt': record.updatedAt,
      'removed': record.removed ? 1 : 0,
      'dirty': record.dirty ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _emit();
  }

  Future<void> merge(Iterable<StudyRecord> records) async {
    if (_closed) return;
    for (final remote in records) {
      if (localOnly(remote.collection)) continue;
      if (remote.updatedAt > _stamp) _stamp = remote.updatedAt;
      final local = _records[remote.key];
      if (local != null && local.updatedAt >= remote.updatedAt) continue;
      await _put(remote.clean());
    }
  }

  Future<void> sync() async {
    if (_closed || _syncing || writeCloud == null) return;
    _syncing = true;
    try {
      var dirty = _records.values.where((r) => r.dirty).toList();
      while (!_closed && dirty.isNotEmpty) {
        for (final record in dirty) {
          if (_closed) return;
          if (!identical(_records[record.key], record)) continue;
          await writeCloud!(record);
          if (identical(_records[record.key], record))
            await _put(record.clean());
        }
        dirty = _records.values.where((r) => r.dirty).toList();
      }
      syncError = null;
    } catch (_) {
      syncError = 'Sync paused. Changes are saved on this device.';
    } finally {
      _syncing = false;
      _emit();
    }
  }

  Future<String> ai(String mode, String prompt) {
    final call = requestAi;
    if (call == null)
      throw StateError('Sign in and verify your email to use the AI tools.');
    return call(mode, prompt);
  }

  void _emit() {
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
