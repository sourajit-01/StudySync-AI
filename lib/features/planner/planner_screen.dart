import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

import '../../core/store.dart';
import '../device/study_reminders.dart';
import '../library/library_screen.dart';
import 'focus_screen.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;
DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);
String _formatted(DateTime d) => '${d.day} ${_months[d.month - 1]}';
List<String> _subjects(StudyStore store) => store
    .rows('subjects')
    .map((r) => (r['name'] ?? r['title'] ?? '').toString().trim())
    .where((s) => s.isNotEmpty)
    .toSet()
    .toList();

class PlannerScreen extends StatefulWidget {
  const PlannerScreen({required this.store, super.key});
  final StudyStore store;
  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  DateTime _selected = _day(DateTime.now());
  bool _allDates = true;
  String _filter = 'All';
  bool _saving = false;
  StudyStore get store => widget.store;
  static const _reminderCollection = 'localTaskReminders';
  bool _hasReminder(String id) =>
      store.rows(_reminderCollection).any((r) => r['id'] == id);
  Future<void> _cancelReminder(String id) async {
    if (!_hasReminder(id)) return;
    try {
      await StudyReminders.instance.cancel('task:$id');
    } catch (_) {}
    await store.remove(_reminderCollection, id);
  }

  String _reminderKey(String id) => 'task:$id';
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final week = DateTime(
      _selected.year,
      _selected.month,
      _selected.day - _selected.weekday + 1,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Planner'),
        actions: [
          IconButton(
            tooltip: 'Focus timer',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FocusScreen(store: store),
              ),
            ),
            icon: const Icon(Icons.timer_outlined),
          ),
          IconButton(
            tooltip: 'Calendar',
            onPressed: _calendar,
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _edit(),
        label: const Text('Add item'),
        icon: const Icon(Icons.add_rounded),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final all = [...store.rows('tasks')]
            ..sort((a, b) {
              final av = _date(a['due']);
              final bv = _date(b['due']);
              if (av == null) return bv == null ? 0 : 1;
              if (bv == null) return -1;
              return av.compareTo(bv);
            });
          final dated = all
              .where(
                (r) =>
                    _allDates ||
                    (_date(r['due']) != null &&
                        DateUtils.isSameDay(_date(r['due']), _selected)),
              )
              .toList();
          final visible = dated
              .where((r) => _filter == 'All' || r['kind'] == _filter)
              .toList();
          final complete = dated.where((r) => r['done'] == true).length;
          final remaining = dated.length - complete;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 104),
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(15, 14, 14, 15),
                decoration: BoxDecoration(
                  color: c.secondaryContainer,
                  border: Border(
                    left: BorderSide(width: 4, color: c.secondary),
                  ),
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(15),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ChapterTag('02  /  The week ahead'),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _allDates
                                ? 'Plan your week.'
                                : _formatted(_selected),
                            style: t.textTheme.headlineSmall?.copyWith(
                              color: c.onSecondaryContainer,
                            ),
                          ),
                        ),
                        if (store.aiAvailable)
                          IconButton(
                            tooltip: 'Get AI study plan',
                            color: c.onSecondaryContainer,
                            onPressed: _suggest,
                            icon: const Icon(Icons.auto_awesome_outlined),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$remaining open  ·  $complete complete',
                      style: t.textTheme.labelLarge?.copyWith(
                        color: c.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(height: 9),
                    LinearProgressIndicator(
                      value: dated.isEmpty ? 0 : complete / dated.length,
                      color: c.secondary,
                      backgroundColor: c.onSecondaryContainer.withValues(
                        alpha: .14,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      minHeight: 4,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 21),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_months[_selected.month - 1]} ${_selected.year}',
                      style: t.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous week',
                    onPressed: () => setState(
                      () => _selected = DateTime(
                        _selected.year,
                        _selected.month,
                        _selected.day - 7,
                      ),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    tooltip: 'Next week',
                    onPressed: () => setState(
                      () => _selected = DateTime(
                        _selected.year,
                        _selected.month,
                        _selected.day + 7,
                      ),
                    ),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                children: List.generate(7, (i) {
                  final day = DateTime(week.year, week.month, week.day + i);
                  final count = all
                      .where(
                        (x) =>
                            _date(x['due']) != null &&
                            DateUtils.isSameDay(_date(x['due']), day),
                      )
                      .length;
                  final active =
                      !_allDates && DateUtils.isSameDay(day, _selected);
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i == 6 ? 0 : 5),
                      child: Semantics(
                        button: true,
                        selected: active,
                        label: '${_days[i]} ${_formatted(day)}, $count items',
                        child: Material(
                          borderRadius: BorderRadius.circular(14),
                          color: active ? c.primary : c.surfaceContainer,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setState(() {
                              _selected = day;
                              _allDates = false;
                            }),
                            child: Column(
                              children: [
                                const SizedBox(height: 9),
                                Text(
                                  _days[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  style: t.textTheme.labelSmall?.copyWith(
                                    color: active
                                        ? c.onPrimary
                                        : c.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${day.day}',
                                  style: t.textTheme.titleSmall?.copyWith(
                                    color: active ? c.onPrimary : c.onSurface,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                AnimatedOpacity(
                                  duration: const Duration(milliseconds: 120),
                                  opacity: count == 0 ? 0 : 1,
                                  child: Icon(
                                    Icons.circle,
                                    size: 5,
                                    color: active ? c.onPrimary : c.primary,
                                  ),
                                ),
                                const SizedBox(height: 7),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _allDates
                          ? 'Your schedule'
                          : 'Schedule · ${_formatted(_selected)}',
                      style: t.textTheme.titleLarge,
                    ),
                  ),
                  if (!_allDates)
                    TextButton(
                      onPressed: () => setState(() => _allDates = true),
                      child: const Text('All dates'),
                    ),
                ],
              ),
              const SizedBox(height: 7),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final pair in const [
                      ('All', 'All'),
                      ('Assignment', 'Assignments'),
                      ('Exam', 'Exams'),
                      ('Study', 'Sessions'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: ChoiceChip(
                          label: Text(pair.$2),
                          selected: _filter == pair.$1,
                          onSelected: (_) => setState(() => _filter = pair.$1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (visible.isEmpty)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: c.surfaceContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.event_available_outlined,
                        size: 31,
                        color: c.primary,
                      ),
                      const SizedBox(height: 9),
                      Text(
                        'Nothing scheduled here',
                        style: t.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Add an assignment, exam, or study session.',
                        textAlign: TextAlign.center,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              for (final row in visible) _item(context, row),
            ],
          );
        },
      ),
    );
  }

  Widget _item(BuildContext context, Map<String, dynamic> row) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final kind = (row['kind'] ?? 'Study').toString();
    final title = (row['title'] ?? '').toString();
    final subject = (row['subject'] ?? '').toString();
    final noteId = row['noteId'] as String?;
    final noteAvailable =
        noteId != null && store.rows('notes').any((r) => r['id'] == noteId);
    final priority = (row['priority'] ?? 'Normal').toString();
    final due = _date(row['due']);
    final now = DateTime.now();
    final done = row['done'] == true;
    final prepared = ((row['preparation'] as num?)?.toInt() ?? 0).clamp(0, 100);
    final overdue = !done && due != null && due.isBefore(now);
    final icon = switch (kind) {
      'Assignment' => Icons.assignment_outlined,
      'Exam' => Icons.fact_check_outlined,
      _ => Icons.menu_book_outlined,
    };
    final metadata = [
      kind,
      if (subject.isNotEmpty) subject,
      if (due != null) _formatted(due),
      if (row['recurrence'] == 'Weekly') 'Weekly',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          borderRadius: BorderRadius.circular(19),
          onTap: () => _edit(row),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 7, 10),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: overdue ? c.errorContainer : c.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      icon,
                      color: overdue
                          ? c.onErrorContainer
                          : c.onPrimaryContainer,
                      size: 19,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        metadata,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      if (kind == 'Exam' && prepared > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            '$prepared% prepared',
                            style: t.textTheme.labelSmall?.copyWith(
                              color: c.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      if (overdue || priority == 'High')
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            overdue ? 'Overdue' : 'High priority',
                            style: t.textTheme.labelSmall?.copyWith(
                              color: c.error,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (noteAvailable)
                  IconButton(
                    tooltip: 'Open linked note',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Linked note')),
                          body: LibraryScreen(
                            store: store,
                            initialNoteId: noteId,
                          ),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.attach_file_rounded),
                  ),
                IconButton(
                  tooltip: done ? 'Mark incomplete' : 'Mark complete',
                  onPressed: _saving ? null : () => _toggle(row),
                  icon: Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: done ? c.primary : c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _calendar() async {
    final today = DateTime.now();
    final first = DateTime(today.year - 5);
    final last = DateTime(today.year + 12, 12, 31);
    final pick = await showDatePicker(
      context: context,
      initialDate: _selected.isBefore(first) || _selected.isAfter(last)
          ? today
          : _selected,
      firstDate: first,
      lastDate: last,
    );
    if (pick != null && mounted)
      setState(() {
        _selected = pick;
        _allDates = false;
      });
  }

  void _fail(Object error) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t save that change. Please try again.'),
        ),
      );
  }

  Future<void> _toggle(Map<String, dynamic> row) async {
    final id = row['id']?.toString();
    if (id == null || _saving) return;
    setState(() => _saving = true);
    try {
      final done = row['done'] != true;
      final due = _date(row['due']);
      if (done && due != null && row['recurrence'] == 'Weekly') {
        final next = DateTime(
          due.year,
          due.month,
          due.day + 7,
          due.hour,
          due.minute,
        );
        final origin = row['series']?.toString() ?? id;
        final key =
            '${origin}_repeat_${next.toIso8601String().substring(0, 10)}';
        final existing = store.rows('tasks').any((r) => r['id'] == key);
        if (!existing) {
          await store.upsert('tasks', {
            ...row,
            'id': key,
            'series': origin,
            'due': next.toUtc().toIso8601String(),
            'done': false,
          });
        }
      }
      await store.upsert('tasks', {...row, 'done': done});
      if (done) await _cancelReminder(id);
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final changes = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _TaskForm(
        row: row,
        selected: _selected,
        subjects: _subjects(store),
        notes: store.rows('notes'),
        reminder: row != null && _hasReminder(row['id'].toString()),
      ),
    );
    if (changes == null) return;
    try {
      if (changes['delete'] == true) {
        final id = row!['id'].toString();
        await store.remove('tasks', id);
        await _cancelReminder(id);
      } else {
        final id =
            row?['id']?.toString() ??
            'task_${DateTime.now().microsecondsSinceEpoch}';
        final requested = changes.remove('reminder') == true;
        final due = _date(changes['due']);
        await store.upsert('tasks', {...changes, 'id': id});
        if (requested &&
            due != null &&
            due.isAfter(DateTime.now()) &&
            changes['done'] != true) {
          try {
            await StudyReminders.instance.schedule(
              key: _reminderKey(id),
              title: (changes['title'] ?? 'StudySync').toString(),
              when: due,
              body:
                  'Your ${(changes['kind'] ?? 'study item').toString().toLowerCase()} is due now.',
            );
            await store.upsert(_reminderCollection, {
              'id': id,
              'due': due.toIso8601String(),
            });
          } catch (_) {
            if (mounted)
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Item saved without a reminder. Check that notifications are enabled.',
                  ),
                ),
              );
            await _cancelReminder(id);
          }
        } else {
          await _cancelReminder(id);
        }
        if (mounted)
          setState(() {
            _selected = _day(due ?? _selected);
            _filter = 'All';
          });
      }
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _suggest() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _PlanDialog(store: store),
    );
  }
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({
    required this.row,
    required this.selected,
    required this.subjects,
    required this.reminder,
    required this.notes,
  });
  final Map<String, dynamic>? row;
  final DateTime selected;
  final List<String> subjects;
  final List<Map<String, dynamic>> notes;
  final bool reminder;
  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.row?['title']?.toString(),
  );
  late final TextEditingController _subject = TextEditingController(
    text: widget.row?['subject']?.toString(),
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.row?['description']?.toString(),
  );
  late String _kind = switch (widget.row?['kind']) {
    'Assignment' => 'Assignment',
    'Exam' => 'Exam',
    _ => 'Study',
  };
  late String _priority = switch (widget.row?['priority']) {
    'Low' => 'Low',
    'High' => 'High',
    _ => 'Normal',
  };
  late bool _weekly = widget.row?['recurrence'] == 'Weekly';
  late double _preparation =
      ((widget.row?['preparation'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0)
          .toDouble();
  late bool _remind = widget.reminder;
  late String _note =
      widget.notes.any((note) => note['id'] == widget.row?['noteId'])
      ? widget.row!['noteId'] as String
      : '';
  late DateTime _due =
      _date(widget.row?['due']) ??
      DateTime(
        widget.selected.year,
        widget.selected.month,
        widget.selected.day,
        18,
      );
  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final first = DateTime(DateTime.now().year - 5);
    final last = DateTime(DateTime.now().year + 12, 12, 31);
    final day = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: _due.isBefore(first) || _due.isAfter(last)
          ? DateTime.now()
          : _due,
    );
    if (day != null && mounted)
      setState(
        () => _due = DateTime(
          day.year,
          day.month,
          day.day,
          _due.hour,
          _due.minute,
        ),
      );
  }

  Future<void> _time() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_due),
    );
    if (time != null && mounted)
      setState(
        () => _due = DateTime(
          _due.year,
          _due.month,
          _due.day,
          time.hour,
          time.minute,
        ),
      );
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, <String, dynamic>{
      ...?widget.row,
      'kind': _kind,
      'title': _title.text.trim(),
      'subject': _subject.text.trim(),
      'description': _description.text.trim(),
      'due': _due.toUtc().toIso8601String(),
      'priority': _priority,
      'recurrence': _kind == 'Study' && _weekly ? 'Weekly' : 'None',
      'done': widget.row?['done'] == true,
      'preparation': _kind == 'Exam' ? _preparation.round() : null,
      'reminder': _remind,
      'noteId': _note.isEmpty ? null : _note,
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 2, 22, 26),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.row == null
                    ? 'Add to your planner'
                    : 'Edit planner item',
                style: t.textTheme.headlineSmall,
              ),
              const SizedBox(height: 15),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(
                    value: 'Assignment',
                    child: Text('Assignment'),
                  ),
                  DropdownMenuItem(value: 'Exam', child: Text('Exam')),
                  DropdownMenuItem(
                    value: 'Study',
                    child: Text('Study session'),
                  ),
                ],
                onChanged: (v) => setState(() => _kind = v!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _title,
                maxLength: 100,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  counterText: '',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a title'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _subject,
                maxLength: 50,
                decoration: InputDecoration(
                  labelText: 'Subject',
                  counterText: '',
                  suffixIcon: widget.subjects.isEmpty
                      ? null
                      : PopupMenuButton<String>(
                          tooltip: 'Choose a saved subject',
                          onSelected: (v) => _subject.text = v,
                          itemBuilder: (_) => [
                            for (final s in widget.subjects)
                              PopupMenuItem(value: s, child: Text(s)),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(_formatted(_due)),
                  ),
                  OutlinedButton.icon(
                    onPressed: _time,
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(TimeOfDay.fromDateTime(_due).format(context)),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              DropdownButtonFormField<String>(
                initialValue: _priority,
                decoration: const InputDecoration(labelText: 'Priority'),
                items: const [
                  DropdownMenuItem(value: 'Low', child: Text('Low')),
                  DropdownMenuItem(value: 'Normal', child: Text('Normal')),
                  DropdownMenuItem(value: 'High', child: Text('High')),
                ],
                onChanged: (v) => setState(() => _priority = v!),
              ),
              if (_kind == 'Study')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Repeat weekly'),
                  subtitle: const Text(
                    'Schedule next week when marked complete.',
                  ),
                  value: _weekly,
                  onChanged: (v) => setState(() => _weekly = v),
                ),
              if (_kind == 'Exam') ...[
                const SizedBox(height: 10),
                Text(
                  'Preparation · ${_preparation.round()}%',
                  style: t.textTheme.titleSmall,
                ),
                Slider(
                  value: _preparation,
                  max: 100,
                  divisions: 20,
                  label: '${_preparation.round()}%',
                  onChanged: (v) => setState(() => _preparation = v),
                ),
              ],
              if (widget.row?['done'] != true)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Remind me at the due time'),
                  subtitle: const Text('Send a notification on this device.'),
                  value: _remind,
                  onChanged: (v) => setState(() => _remind = v),
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                minLines: 2,
                maxLines: 4,
                maxLength: 1500,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  alignLabelWithHint: true,
                  counterText: '',
                ),
              ),
              if (widget.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _note,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Attach a saved note',
                    prefixIcon: Icon(Icons.attach_file_rounded),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('No note attached'),
                    ),
                    for (final note in widget.notes)
                      DropdownMenuItem(
                        value: note['id'] as String,
                        child: Text(
                          (note['title'] ?? 'Untitled note').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _note = value ?? ''),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Save item'),
              ),
              if (widget.row != null)
                TextButton.icon(
                  onPressed: () async {
                    final approved = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Delete this item?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (approved == true && context.mounted)
                      Navigator.pop(context, {'delete': true});
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete item'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanDialog extends StatefulWidget {
  const _PlanDialog({required this.store});
  final StudyStore store;
  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  final _time = TextEditingController(text: '60');
  String? _answer, _error;
  bool _loading = false;
  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    final minutes = int.tryParse(_time.text.trim());
    if (minutes == null || minutes < 10 || minutes > 600) {
      setState(() => _error = 'Enter 10–600 minutes.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _answer = null;
    });
    final open =
        widget.store.rows('tasks').where((r) => r['done'] != true).toList()
          ..sort(
            (a, b) => (a['due'] ?? '').toString().compareTo(
              (b['due'] ?? '').toString(),
            ),
          );
    final topics = open
        .take(18)
        .map(
          (r) =>
              "${r['kind']}: ${r['title']} | subject: ${r['subject']} | deadline: ${r['due']} | priority: ${r['priority']}",
        )
        .join('\n');
    try {
      final answer = await widget.store.ai(
        'plan',
        'Suggest a practical study plan for today with $minutes total minutes available. Prioritize deadlines and leave time for breaks. Today: ${DateTime.now().toIso8601String()}.\nUpcoming items:\n$topics',
      );
      if (mounted) setState(() => _answer = answer);
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Couldn’t generate a plan. Check your connection and AI setup.',
        );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('AI study plan'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Get suggestions based on your open planner items. Your schedule won’t change automatically.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _time,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Minutes available'),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 15),
              child: LinearProgressIndicator(),
            ),
          if (_answer != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SelectableText(_answer!),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: _loading ? null : _request,
        child: const Text('Generate'),
      ),
    ],
  );
}
