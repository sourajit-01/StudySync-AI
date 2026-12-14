import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/store.dart';
import '../../core/theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.store,
    required this.onOpen,
    required this.onTab,
    super.key,
  });
  final StudyStore store;
  final ValueChanged<String> onOpen;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final theme = Theme.of(context);
      final c = theme.colorScheme;
      final now = DateTime.now();
      final metrics = StudyMetrics(store, now);
      final name = (store.profile['name']?.toString() ?? '').trim();
      final first = name.isNotEmpty ? name.split(RegExp(r'\s+')).first : '';
      final date = MaterialLocalizations.of(context).formatCompactDate(now);
      final tasks = store.rows('tasks').where((r) => r['done'] != true).toList()
        ..sort(
          (a, b) => (a['due']?.toString() ?? '').compareTo(
            b['due']?.toString() ?? '',
          ),
        );
      return SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 25),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 690),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const StudyMark(size: 33),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'StudySync AI',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        date,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Open profile',
                        onPressed: () => onTab(4),
                        icon: const Icon(Icons.account_circle_outlined),
                      ),
                    ],
                  ),
                  Divider(color: c.outlineVariant, height: 15),
                  const SizedBox(height: 12),
                  const ChapterTag('01  /  The daily page'),
                  const SizedBox(height: 5),
                  Text(
                    first.isEmpty ? 'Your study desk.' : 'Your desk, $first.',
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontSize: 39,
                      height: 1.06,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Plan the day. Make room to focus.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Hero(metrics: metrics, onStart: () => onOpen('focus')),
                  const SizedBox(height: 11),
                  _DeskStats(metrics: metrics),
                  const SizedBox(height: 13),
                  _Section(
                    title: 'On your desk',
                    action: 'See plan',
                    onTap: () => onTab(1),
                  ),
                  if (tasks.isEmpty)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.event_available_outlined),
                        title: const Text('Nothing due yet'),
                        subtitle: const Text(
                          'Add an assignment, exam, or session.',
                        ),
                        onTap: () => onTab(1),
                      ),
                    )
                  else
                    Card(
                      child: Column(
                        children: [
                          for (final (index, task)
                              in tasks.take(3).indexed) ...[
                            if (index > 0)
                              const Divider(
                                height: 1,
                                indent: 15,
                                endIndent: 15,
                              ),
                            ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              leading: CircleAvatar(
                                radius: 15,
                                backgroundColor: index.isEven
                                    ? c.secondaryContainer
                                    : c.tertiaryContainer,
                                foregroundColor: index.isEven
                                    ? c.onSecondaryContainer
                                    : c.onTertiaryContainer,
                                child: Text(
                                  '${index + 1}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              title: Text(
                                task['title']?.toString() ?? 'Task',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                              subtitle: Text(
                                [
                                      task['subject'],
                                      if (store.dateOf(task['due'])
                                          case final day?)
                                        MaterialLocalizations.of(context)
                                            .formatShortDate(day),
                                    ]
                                    .where(
                                      (v) =>
                                          v != null && v.toString().isNotEmpty,
                                    )
                                    .join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(
                                Icons.arrow_outward_rounded,
                                size: 17,
                              ),
                              onTap: () => onTab(1),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  _Section(
                    title: 'Study kit',
                    action: 'All tools',
                    onTap: () => onOpen('tools'),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _KitTile(
                          title: 'Ask AI',
                          icon: Icons.auto_awesome_outlined,
                          tint: c.secondaryContainer,
                          ink: c.onSecondaryContainer,
                          action: () => onTab(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _KitTile(
                          title: 'Revise',
                          icon: Icons.style_outlined,
                          tint: c.tertiaryContainer,
                          ink: c.onTertiaryContainer,
                          action: () => onOpen('tools'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _KitTile(
                          title: 'Library',
                          icon: Icons.auto_stories_outlined,
                          tint: c.primaryContainer,
                          ink: c.onPrimaryContainer,
                          action: () => onTab(3),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _Section(
                    title: 'Weekly focus',
                    action: 'Analytics',
                    onTap: () => onOpen('analytics'),
                  ),
                  WeeklyChart(metrics: metrics),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

String shortMinutes(int min) => min >= 60
    ? (min % 60 == 0 ? '${min ~/ 60}h' : '${min ~/ 60}h ${min % 60}m')
    : '${min}m';

class StudyMetrics {
  StudyMetrics(this.store, this.now);
  final StudyStore store;
  final DateTime now;
  int get target =>
      (store.profile['targetMinutes'] as num?)?.toInt().clamp(5, 720) ?? 60;
  int get done => store.rows('tasks').where((r) => r['done'] == true).length;
  int get totalTasks => store.rows('tasks').length;
  int timeOn(DateTime day) => store.rows('sessions').fold(0, (total, item) {
    final date = store.dateOf(item['date']);
    return total +
        (date != null && StudyStore.isDay(date, day)
            ? (item['minutes'] as num?)?.toInt() ?? 0
            : 0);
  });
  int get today => timeOn(now);
  List<DateTime> get days =>
      List.generate(7, (i) => DateTime(now.year, now.month, now.day + i - 6));
  List<int> get weekly => days.map(timeOn).toList();
  int get weekTotal => weekly.fold(0, (a, b) => a + b);
  int get totalFocus => store
      .rows('sessions')
      .fold(0, (a, r) => a + ((r['minutes'] as num?)?.toInt() ?? 0));
  int get streak {
    final dates = store
        .rows('sessions')
        .where((row) => ((row['minutes'] as num?) ?? 0) > 0)
        .map((r) => store.dateOf(r['date']))
        .whereType<DateTime>()
        .map((d) => (d.year, d.month, d.day))
        .toSet();
    var offset = today > 0 ? 0 : -1;
    var count = 0;
    while (true) {
      final day = DateTime(now.year, now.month, now.day + offset--);
      if (!dates.contains((day.year, day.month, day.day))) return count;
      count++;
    }
  }

  Map<String, int> get subjects {
    final result = <String, int>{};
    for (final row in store.rows('sessions')) {
      final s = row['subject']?.toString().trim() ?? '';
      final key = s.isEmpty ? 'General' : s;
      result.update(
        key,
        (v) => v + ((row['minutes'] as num?)?.toInt() ?? 0),
        ifAbsent: () => ((row['minutes'] as num?)?.toInt() ?? 0),
      );
    }
    return result;
  }

  List<StudyRow> get attempts => store.rows('quiz_attempts');
  int? get accuracy {
    final total = attempts.fold<num>(
      0,
      (a, r) => a + ((r['total'] as num?) ?? 0),
    );
    if (total <= 0) return null;
    final score = attempts.fold<num>(
      0,
      (a, r) => a + ((r['score'] as num?) ?? 0),
    );
    return (100 * score / total).round();
  }
}

class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({required this.store, super.key});
  final StudyStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your progress')),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final m = StudyMetrics(store, DateTime.now());
        final subjects = m.subjects.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Show up. Stack wins.',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 7),
            const Text(
              'Progress updates from your sessions, assignments and quizzes.',
            ),
            const SizedBox(height: 19),
            Row(
              children: [
                Expanded(
                  child: _Stat(
                    label: 'Total focus',
                    value: shortMinutes(m.totalFocus),
                    icon: Icons.timer_outlined,
                    color: const Color(0xff934030),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Stat(
                    label: 'Quiz accuracy',
                    value: m.accuracy == null ? '—' : '${m.accuracy}%',
                    icon: Icons.quiz_outlined,
                    color: const Color(0xff51582e),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            WeeklyChart(metrics: m),
            const SizedBox(height: 18),
            Text('Subjects', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (subjects.isEmpty)
              const Card(
                child: ListTile(
                  title: Text(
                    'Finish a focus session to see subject progress.',
                  ),
                ),
              ),
            for (final e in subjects)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.book_outlined),
                    title: Text(e.key),
                    trailing: Text(shortMinutes(e.value)),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Text('Milestones', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final (title, subtitle, unlocked) in [
              ('First focus', 'Complete a focus session', m.totalFocus > 0),
              ('On a roll', 'Reach a three-day streak', m.streak >= 3),
              ('Deadline hero', 'Complete five planner tasks', m.done >= 5),
              (
                'Practice makes progress',
                'Finish three quizzes',
                m.attempts.length >= 3,
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      unlocked
                          ? Icons.emoji_events_outlined
                          : Icons.lock_outline_rounded,
                    ),
                    title: Text(title),
                    subtitle: Text(unlocked ? 'Unlocked' : subtitle),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class WeeklyChart extends StatefulWidget {
  const WeeklyChart({required this.metrics, super.key});
  final StudyMetrics metrics;
  @override
  State<WeeklyChart> createState() => _WeeklyChartState();
}

class _WeeklyChartState extends State<WeeklyChart> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final numbers = widget.metrics.weekly;
    final days = widget.metrics.days;
    final names = MaterialLocalizations.of(context).narrowWeekdays;
    final maxY = math.max(30, numbers.reduce(math.max) * 1.25).toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              selected == null
                  ? '${shortMinutes(widget.metrics.weekTotal)} in the last 7 days'
                  : '${MaterialLocalizations.of(context).formatShortDate(days[selected!])} · ${numbers[selected!]} min',
              style: t.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 100,
              child: Semantics(
                label:
                    'Minutes focused in the last seven days: ${numbers.join(', ')}',
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    minY: 0,
                    alignment: BarChartAlignment.spaceAround,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      leftTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      topTitles: const AxisTitles(),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 20,
                          getTitlesWidget: (value, _) => Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              names[days[value.toInt()].weekday % 7],
                              style: t.textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      handleBuiltInTouches: false,
                      touchCallback: (event, response) {
                        final index = response?.spot?.touchedBarGroupIndex;
                        if (index != null && event is FlTapUpEvent)
                          setState(() => selected = index);
                      },
                    ),
                    barGroups: List.generate(
                      7,
                      (i) => BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: numbers[i].toDouble(),
                            width: 16,
                            color: selected == i ? c.tertiary : c.primary,
                            borderRadius: BorderRadius.circular(5),
                            backDrawRodData: BackgroundBarChartRodData(
                              show: true,
                              toY: maxY,
                              color: c.primaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.metrics, required this.onStart});
  final StudyMetrics metrics;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final progress = (metrics.today / metrics.target).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: ColoredBox(
        color: const Color(0xff8e331f),
        child: Stack(
          children: [
            const Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 131,
              child: IgnorePointer(child: CustomPaint(painter: _SunOnPaper())),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ChapterTag('Focus block', ink: Color(0xffffd7b6)),
                  const SizedBox(height: 4),
                  Text(
                    '${metrics.today} / ${metrics.target} min',
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'Manrope',
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 9),
                  SizedBox(
                    width: 129,
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: const Color(0x4dffdec2),
                      color: const Color(0xffffcb86),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  const SizedBox(height: 11),
                  FilledButton.icon(
                    onPressed: onStart,
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: const Text('Start focus'),
                    style: FilledButton.styleFrom(
                      foregroundColor: const Color(0xff64261b),
                      backgroundColor: const Color(0xffffe8ce),
                      minimumSize: const Size(0, 40),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SunOnPaper extends CustomPainter {
  const _SunOnPaper();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .64, size.height * .53);
    final r = math.min(size.height, size.width) * .29;
    canvas.drawCircle(center, r, Paint()..color = const Color(0xfff7bc82));
    final stroke = Paint()
      ..color = const Color(0xfff7bc82)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 18; i++) {
      final a = math.pi * 2 * i / 18;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        center + d * (r + 7),
        center + d * (r + (i.isEven ? 22 : 16)),
        stroke,
      );
    }
    final ruled = Paint()
      ..color = const Color(0xff8e331f)
      ..strokeWidth = 1.3;
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: r)),
    );
    for (var i = 0; i < 6; i++) {
      final y = center.dy + 1 + i * 6;
      canvas.drawLine(
        Offset(center.dx - r, y),
        Offset(center.dx + r, y),
        ruled,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SunOnPaper oldDelegate) => false;
}

class _DeskStats extends StatelessWidget {
  const _DeskStats({required this.metrics});
  final StudyMetrics metrics;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final items = [
      ('${metrics.streak} days', 'STREAK'),
      ('${metrics.done} done', 'TASKS'),
      (shortMinutes(metrics.weekTotal), 'THIS WEEK'),
    ];
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Container(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 10),
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : Border(left: BorderSide(color: c.outlineVariant)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      items[i].$1,
                      style: t.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      items[i].$2,
                      style: t.textTheme.labelSmall?.copyWith(
                        color: c.onSurfaceVariant,
                        letterSpacing: .65,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KitTile extends StatelessWidget {
  const _KitTile({
    required this.title,
    required this.icon,
    required this.tint,
    required this.ink,
    required this.action,
  });
  final String title;
  final IconData icon;
  final Color tint, ink;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) => Material(
    color: tint,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: action,
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: ink, size: 20),
            const SizedBox(height: 4),
            Text(
              title,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: ink, fontWeight: FontWeight.w800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final fg = t.brightness == Brightness.dark
        ? Color.lerp(color, Colors.white, .6)!
        : color;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: fg, size: 18),
            const SizedBox(height: 3),
            Text(
              value,
              style: t.textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              label,
              style: t.textTheme.labelSmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.action,
    required this.onTap,
  });
  final String title, action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      TextButton(onPressed: onTap, child: Text(action)),
    ],
  );
}
