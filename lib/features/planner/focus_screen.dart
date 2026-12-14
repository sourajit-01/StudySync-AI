import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

import '../../core/store.dart';
import '../device/study_reminders.dart';

enum _Mode { focus, shortBreak, longBreak }

const _durations = <int>[25, 5, 15];
const _modeLabels = <String>['Focus', 'Short break', 'Long break'];

class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, required this.store});
  final StudyStore store;
  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> with WidgetsBindingObserver {
  Timer? _pulse;
  _Mode _mode = _Mode.focus;
  List<int> _minutes = [..._durations];
  DateTime? _deadline;
  int? _paused;
  DateTime? _started;
  String _subject = '';
  bool _saving = false;
  bool _finishing = false;
  bool _ended = false;
  bool _notify = false;
  int get _total => _minutes[_mode.index] * 60;
  bool get _canCustomize => _started == null && !_saving && !_finishing;
  StudyStore get store => widget.store;
  static const stateId = 'pomodoro';
  String get _alarmKey => 'focus:${store.scope}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
    _pulse = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  void _restore() {
    final rows = store.rows('localFocusState');
    if (rows.isEmpty) return;
    final r = rows.firstWhere(
      (r) => r['id'] == stateId,
      orElse: () => const {},
    );
    _subject = (r['subject'] ?? '').toString();
    _notify = r['notify'] == true;
    final raw = r['minutes'];
    if (raw is List &&
        raw.length == 3 &&
        raw.every((v) => v is int && v >= 1 && v <= 180))
      _minutes = raw.cast<int>().toList();
    final mode = r['mode'];
    if (mode is int && mode >= 0 && mode < _Mode.values.length)
      _mode = _Mode.values[mode];
    _deadline = DateTime.tryParse((r['deadline'] ?? '').toString());
    _started = DateTime.tryParse((r['started'] ?? '').toString());
    _paused = r['remaining'] is int ? r['remaining'] as int : null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  @override
  void dispose() {
    _pulse?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  int _remaining() {
    final end = _deadline;
    if (end == null)
      return (_paused ?? (_ended ? 0 : _total)).clamp(0, _total).toInt();
    return (end.difference(DateTime.now()).inMilliseconds / 1000)
        .ceil()
        .clamp(0, _total)
        .toInt();
  }

  void _tick() {
    if (!mounted || _deadline == null || _finishing || _saving) return;
    if (_remaining() == 0) {
      unawaited(_finish());
      return;
    }
    setState(() {});
  }

  Future<void> _saveState() => store.upsert('localFocusState', {
    'id': stateId,
    'mode': _mode.index,
    'minutes': _minutes,
    'subject': _subject,
    'notify': _notify,
    'started': _started?.toIso8601String(),
    'deadline': _deadline?.toIso8601String(),
    'remaining': _paused,
  });
  void _message(String message) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _mutate(VoidCallback update) async {
    if (_finishing || _saving) return;
    final previous = (
      _mode,
      _minutes,
      _deadline,
      _paused,
      _started,
      _subject,
      _ended,
      _notify,
    );
    setState(() {
      _saving = true;
      update();
    });
    try {
      await _saveState();
      if (_notify && _deadline != null && _deadline!.isAfter(DateTime.now())) {
        final title = '${_modeLabels[_mode.index]} complete';
        try {
          await StudyReminders.instance.schedule(
            key: _alarmKey,
            title: title,
            when: _deadline!,
            body: 'Open StudySync to review your session.',
            exact: true,
          );
        } catch (_) {
          // Android can deny its special exact-alarm permission independently
          // of ordinary notification permission. Keep a best-effort alert.
          try {
            await StudyReminders.instance.schedule(
              key: _alarmKey,
              title: title,
              when: _deadline!,
              body: 'Open StudySync to review your session.',
            );
          } catch (_) {
            _message(
              'Timer running without a notification. Check notification permissions.',
            );
          }
        }
      } else if (_notify || previous.$8) {
        try {
          await StudyReminders.instance.cancel(_alarmKey);
        } catch (_) {}
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _mode = previous.$1;
          _minutes = previous.$2;
          _deadline = previous.$3;
          _paused = previous.$4;
          _started = previous.$5;
          _subject = previous.$6;
          _ended = previous.$7;
          _notify = previous.$8;
        });
        _message('Couldn’t save the timer. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _startPause() async {
    if (_deadline != null && _remaining() == 0) {
      await _finish();
      return;
    }
    await _mutate(() {
      if (_deadline != null) {
        _paused = _remaining();
        _deadline = null;
      } else {
        final now = DateTime.now();
        final seconds = _paused ?? _total;
        _started ??= now;
        _deadline = now.add(Duration(seconds: seconds));
        _paused = null;
        _ended = false;
      }
    });
  }

  Future<void> _finish() async {
    if (_finishing || _saving) return;
    final start = _started;
    final end = _deadline;
    setState(() => _finishing = true);
    try {
      if (start != null && _mode == _Mode.focus) {
        final key = 'focus_${start.toUtc().microsecondsSinceEpoch}';
        if (!store.rows('sessions').any((row) => row['id'] == key)) {
          await store.upsert('sessions', {
            'id': key,
            'subject': _subject.trim().isEmpty ? 'General' : _subject.trim(),
            'minutes': _minutes[0],
            'date': (end ?? DateTime.now()).toIso8601String(),
          });
        }
      }
      _started = null;
      _deadline = null;
      _paused = null;
      _ended = true;
      await _saveState();
      if (_notify) {
        try {
          await StudyReminders.instance.cancel(_alarmKey);
        } catch (_) {}
      }
      _message(
        _mode == _Mode.focus
            ? 'Focus session saved. Take a breather.'
            : 'Break complete. Ready to focus again?',
      );
    } catch (_) {
      _deadline = null;
      _paused = null;
      _started = null;
      _ended = false;
      _message('Couldn’t save session history. Check storage and try again.');
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  Future<void> _settings() async {
    final settings = await showModalBottomSheet<(List<int>, String, bool)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) =>
          _TimerSettings(minutes: _minutes, subject: _subject, notify: _notify),
    );
    if (settings != null && mounted)
      await _mutate(() {
        _minutes = settings.$1;
        _subject = settings.$2;
        _notify = settings.$3;
        _ended = false;
      });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final seconds = _remaining();
    final stamp =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    final now = DateTime.now();
    final running = _deadline != null;
    final availability = _saving || _finishing;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus timer'),
        actions: [
          IconButton(
            tooltip: 'Timer settings',
            onPressed: _canCustomize ? _settings : null,
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final sessions = [...store.rows('sessions')]
            ..sort(
              (a, b) => (b['date'] ?? '').toString().compareTo(
                (a['date'] ?? '').toString(),
              ),
            );
          final today = sessions.where(
            (s) => DateUtils.isSameDay(
              DateTime.tryParse((s['date'] ?? '').toString())?.toLocal(),
              now,
            ),
          );
          final minutes = today.fold<int>(
            0,
            (sum, r) => sum + ((r['minutes'] as num?)?.toInt() ?? 0),
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Text(
                'Time for one thing.',
                style: t.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _subject.trim().isEmpty
                    ? 'A little focus goes a long way.'
                    : 'Focusing on $_subject',
                style: t.textTheme.bodyMedium?.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 7,
                runSpacing: 3,
                children: [
                  for (final mode in _Mode.values)
                    ChoiceChip(
                      label: Text(_modeLabels[mode.index]),
                      selected: _mode == mode,
                      onSelected: _canCustomize
                          ? (_) => _mutate(() {
                              _mode = mode;
                              _ended = false;
                            })
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Semantics(
                    label: '$seconds seconds remaining',
                    child: _FocusTicket(
                      stamp: stamp,
                      fraction: (seconds / _total).clamp(0.0, 1.0),
                      label: running
                          ? 'IN PROGRESS'
                          : (_paused != null
                                ? 'PAUSED'
                                : (_ended ? 'COMPLETE' : 'READY')),
                      isFocus: _mode == _Mode.focus,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: availability ? null : _startPause,
                      icon: Icon(
                        running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(
                        running
                            ? 'Pause'
                            : (_paused != null
                                  ? 'Resume'
                                  : 'Start ${_mode == _Mode.focus ? 'focus' : 'break'}'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: availability || (_started == null && !_ended)
                        ? null
                        : () => _mutate(() {
                            _deadline = null;
                            _paused = null;
                            _started = null;
                            _ended = false;
                          }),
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.secondaryContainer,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.insights_outlined,
                      color: c.onSecondaryContainer,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        'Today’s focus',
                        style: t.textTheme.titleSmall?.copyWith(
                          color: c.onSecondaryContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '$minutes min',
                      style: t.textTheme.titleMedium?.copyWith(
                        color: c.onSecondaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Session history', style: t.textTheme.titleLarge),
              const SizedBox(height: 7),
              if (sessions.isEmpty)
                Text(
                  'Completed focus sessions appear here.',
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              for (final session in sessions.take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: c.primaryContainer,
                    child: Icon(
                      Icons.check_rounded,
                      color: c.onPrimaryContainer,
                      size: 19,
                    ),
                  ),
                  title: Text((session['subject'] ?? 'General').toString()),
                  subtitle: Text(_sessionDate(context, session['date'])),
                  trailing: Text("${session['minutes'] ?? 0} min"),
                ),
            ],
          );
        },
      ),
    );
  }

  String _sessionDate(BuildContext context, Object? raw) {
    final d = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    return d == null
        ? ''
        : MaterialLocalizations.of(context).formatMediumDate(d);
  }
}

class _FocusTicket extends StatelessWidget {
  const _FocusTicket({
    required this.stamp,
    required this.fraction,
    required this.label,
    required this.isFocus,
  });
  final String stamp, label;
  final double fraction;
  final bool isFocus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const paper = Color(0xfff7c583);
    const ink = Color(0xff421f17);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(17, 15, 17, 17),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                isFocus ? Icons.timelapse_outlined : Icons.spa_outlined,
                color: ink,
                size: 21,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: ChapterTag(
                  isFocus ? 'Focus ticket' : 'Break ticket',
                  ink: ink,
                ),
              ),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              stamp,
              style: theme.textTheme.displayLarge?.copyWith(
                fontSize: 72,
                color: ink,
                height: 1,
                letterSpacing: -3,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 15),
          Divider(height: 1, color: ink.withValues(alpha: .27)),
          const SizedBox(height: 11),
          Row(
            children: [
              for (var i = 0; i < 20; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1.4),
                    height: i % 5 == 0 ? 10 : 6,
                    decoration: BoxDecoration(
                      color: i < (20 * fraction).ceil()
                          ? ink
                          : ink.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimerSettings extends StatefulWidget {
  const _TimerSettings({
    required this.minutes,
    required this.subject,
    required this.notify,
  });
  final List<int> minutes;
  final String subject;
  final bool notify;
  @override
  State<_TimerSettings> createState() => _TimerSettingsState();
}

class _TimerSettingsState extends State<_TimerSettings> {
  final _form = GlobalKey<FormState>();
  late final _durationControllers = widget.minutes
      .map((v) => TextEditingController(text: '$v'))
      .toList();
  late final _subject = TextEditingController(text: widget.subject);
  late bool _notify = widget.notify;
  @override
  void dispose() {
    for (final ctrl in _durationControllers) {
      ctrl.dispose();
    }
    _subject.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Customize timer',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 13),
            for (final (i, ctrl) in _durationControllers.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextFormField(
                  controller: ctrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: '${_modeLabels[i]} (minutes)',
                  ),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return n == null || n < 1 || n > 180
                        ? 'Enter 1–180 minutes'
                        : null;
                  },
                ),
              ),
            TextFormField(
              controller: _subject,
              maxLength: 50,
              decoration: const InputDecoration(
                labelText: 'Subject (optional)',
                counterText: '',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notify when the timer ends'),
              value: _notify,
              onChanged: (value) => setState(() => _notify = value),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () {
                if (_form.currentState!.validate())
                  Navigator.pop(context, (
                    _durationControllers
                        .map((c) => int.parse(c.text.trim()))
                        .toList(),
                    _subject.text.trim(),
                    _notify,
                  ));
              },
              child: const Text('Save settings'),
            ),
          ],
        ),
      ),
    ),
  );
}
