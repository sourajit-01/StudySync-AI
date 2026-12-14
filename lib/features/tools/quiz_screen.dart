import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/store.dart';
import 'tool_ui.dart';

class _Question {
  const _Question(this.prompt, this.options, this.answer, this.explanation);
  final String prompt, answer, explanation;
  final List<String> options;

  static _Question? read(Map<String, dynamic> row) {
    final prompt = textOf(row, 'question').trim();
    var answer = textOf(row, 'answer').trim();
    final options = (row['options'] is List ? row['options'] as List : const [])
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .take(6)
        .toList();
    if (prompt.isEmpty || answer.isEmpty) return null;
    if (options.isNotEmpty &&
        !options.any((e) => _normalized(e) == _normalized(answer))) {
      final index = row['correctIndex'];
      if (index is! int || index < 0 || index >= options.length) return null;
      answer = options[index];
    }
    return _Question(prompt, options, answer, textOf(row, 'explanation'));
  }

  static String _normalized(String input) =>
      input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  bool correct(String? input) =>
      input != null && _normalized(input) == _normalized(answer);
}

List<Map<String, dynamic>> parseAiArray(String response, String key) {
  var json = response.trim();
  if (json.startsWith('```') && json.endsWith('```')) {
    json = json.replaceFirst(
      RegExp(r'^```(?:json)?\s*', caseSensitive: false),
      '',
    );
    json = json.substring(0, json.length - 3).trim();
  }
  final data = jsonDecode(json);
  return mapsOf(data is Map ? data[key] : data);
}

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key, required this.store});
  final StudyStore store;
  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final _topic = TextEditingController();
  final _material = TextEditingController();
  final _questions = <_Question>[];
  String _difficulty = 'Medium', _format = 'Mixed';
  int _count = 5;
  bool _timed = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _topic.dispose();
    _material.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topic.text.trim(), material = _material.text.trim();
    if (topic.isEmpty && material.isEmpty) {
      notify(context, 'Enter a topic or study material.');
      return;
    }
    if (_busy || !widget.store.aiAvailable) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.store.ai(
        'quiz',
        jsonEncode({
          'topic': topic,
          'material': material,
          'difficulty': _difficulty,
          'format': _format,
          'count': _count,
          'responseFormat':
              'JSON object with questions array; each question contains question, options, answer, explanation. '
              'Use exact option text for answer. Use options [] for typed answers.',
        }),
      );
      final questions = parseAiArray(
        result,
        'questions',
      ).map(_Question.read).whereType<_Question>().take(_count).toList();
      if (questions.isEmpty)
        throw const FormatException(
          'No valid quiz questions. Try a narrower topic.',
        );
      if (mounted)
        setState(() {
          _questions
            ..clear()
            ..addAll(questions);
        });
    } catch (e) {
      if (mounted)
        setState(
          () => _error = e is FormatException
              ? 'Couldn’t read the generated quiz. Try a narrower topic.'
              : readableError(e),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manual() async {
    final question = await showDialog<_Question>(
      context: context,
      builder: (_) => const _ManualQuestionDialog(),
    );
    if (mounted && question != null) setState(() => _questions.add(question));
  }

  void _start() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _QuizAttempt(
        store: widget.store,
        questions: List<_Question>.of(_questions),
        title: _topic.text.trim().isEmpty
            ? 'Practice quiz'
            : _topic.text.trim(),
        minutes: _timed ? (_questions.length / 2).ceil() : null,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Practice quizzes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          const ToolHero(
            eyebrow: 'TEST WHAT YOU KNOW',
            title: 'Practice smarter.',
            description: 'Make a quiz, attempt it, then review each answer.',
            icon: Icons.quiz_rounded,
          ),
          const SizedBox(height: 12),
          if (!widget.store.aiAvailable)
            const AiUnavailable(
              description: 'You can still build and attempt a manual quiz.',
            ),
          TextField(
            controller: _topic,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Topic or subject',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          if (widget.store.aiAvailable) ...[
            TextField(
              controller: _material,
              minLines: 2,
              maxLines: 5,
              maxLength: 4000,
              decoration: const InputDecoration(
                labelText: 'Study material (optional)',
                alignLabelWithHint: true,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _difficulty,
                    items: ['Easy', 'Medium', 'Hard']
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (s) => setState(() => _difficulty = s ?? _difficulty),
                    decoration: const InputDecoration(labelText: 'Difficulty'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _count,
                    items: [3, 5, 8, 10]
                        .map(
                          (v) => DropdownMenuItem(value: v, child: Text('$v')),
                        )
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (n) => setState(() => _count = n ?? _count),
                    decoration: const InputDecoration(labelText: 'Questions'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _format,
              items: [
                'Mixed',
                'Multiple choice',
                'True or false',
                'Short answer',
                'Fill in the blank',
              ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: _busy
                  ? null
                  : (s) => setState(() => _format = s ?? _format),
              decoration: const InputDecoration(labelText: 'Question type'),
            ),
            const SizedBox(height: 10),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Timed attempt'),
            subtitle: const Text('About one minute for every two questions'),
            value: _timed,
            onChanged: (v) => setState(() => _timed = v),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 5,
            children: [
              if (widget.store.aiAvailable)
                FilledButton.icon(
                  onPressed: _busy ? null : _generate,
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: Text(_busy ? 'Generating…' : 'Generate quiz'),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _manual,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add question'),
              ),
            ],
          ),
          if (_busy)
            const LinearProgressIndicator(semanticsLabel: 'Generating quiz'),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_questions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '${_questions.length} QUESTIONS READY',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            for (final (i, q) in _questions.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  q.prompt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'Remove question ${i + 1}',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _questions.removeAt(i)),
                ),
              ),
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start quiz'),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            'Previous attempts',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 5),
          if (widget.store.rows('quiz_attempts').isEmpty)
            const Text('No saved attempts yet.')
          else
            for (final row in recentRows(
              widget.store.rows('quiz_attempts'),
            ).take(20))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_circle_outline),
                title: Text(textOf(row, 'title', 'Practice quiz')),
                subtitle: Text(textOf(row, 'date').split('T').first),
                trailing: Text('${row['score']} / ${row['total']}'),
              ),
        ],
      ),
    ),
  );
}

class _ManualQuestionDialog extends StatefulWidget {
  const _ManualQuestionDialog();
  @override
  State<_ManualQuestionDialog> createState() => _ManualQuestionDialogState();
}

class _ManualQuestionDialogState extends State<_ManualQuestionDialog> {
  final prompt = TextEditingController(),
      options = TextEditingController(),
      answer = TextEditingController(),
      explanation = TextEditingController();
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    prompt.dispose();
    options.dispose();
    answer.dispose();
    explanation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New quiz question'),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: prompt,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Question'),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Enter a question' : null,
            ),
            TextFormField(
              controller: options,
              maxLines: 4,
              minLines: 2,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Options (one per line)',
                helperText: 'Leave blank for a typed answer.',
              ),
            ),
            TextFormField(
              controller: answer,
              maxLength: 160,
              decoration: const InputDecoration(labelText: 'Correct answer'),
              validator: (v) {
                final text = (v ?? '').trim();
                if (text.isEmpty) return 'Enter the correct answer';
                final choices = options.text
                    .split('\n')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toSet()
                    .toList();
                if (choices.length == 1 || choices.length > 6)
                  return 'Enter 2 to 6 distinct options';
                return choices.isNotEmpty && !choices.contains(text)
                    ? 'Match one option exactly'
                    : null;
              },
            ),
            TextFormField(
              controller: explanation,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Explanation (optional)',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          final choices = options.text
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList();
          Navigator.pop(
            context,
            _Question(
              prompt.text.trim(),
              choices,
              answer.text.trim(),
              explanation.text.trim(),
            ),
          );
        },
        child: const Text('Add'),
      ),
    ],
  );
}

class _QuizAttempt extends StatefulWidget {
  const _QuizAttempt({
    required this.store,
    required this.title,
    required this.questions,
    this.minutes,
  });
  final StudyStore store;
  final String title;
  final List<_Question> questions;
  final int? minutes;
  @override
  State<_QuizAttempt> createState() => _QuizAttemptState();
}

class _QuizAttemptState extends State<_QuizAttempt> {
  final _typed = TextEditingController();
  final _answers = <int, String>{};
  late final String _attemptId = rowId();
  Timer? _timer;
  DateTime? _deadline;
  int _index = 0;
  bool _submitted = false, _saving = false, _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.minutes case final m?) {
      _deadline = DateTime.now().add(Duration(minutes: m));
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_deadline!.difference(DateTime.now()).inMilliseconds <= 0) {
          _finish();
        } else {
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _typed.dispose();
    super.dispose();
  }

  int get _score => widget.questions.indexed
      .where((pair) => pair.$2.correct(_answers[pair.$1]))
      .length;

  void _go(int index) {
    setState(() {
      _index = index;
      _typed.text = _answers[index] ?? '';
    });
  }

  Future<void> _finish() async {
    if (_saving || _saved) return;
    _timer?.cancel();
    setState(() {
      _submitted = true;
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.upsert('quiz_attempts', {
        'id': _attemptId,
        'title': widget.title,
        'subject': widget.title,
        'score': _score,
        'total': widget.questions.length,
        'date': DateTime.now().toIso8601String(),
      });
      if (mounted) setState(() => _saved = true);
    } catch (e) {
      if (mounted) setState(() => _error = readableError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.questions[_index], total = widget.questions.length;
    final theme = Theme.of(context);
    final remaining = _deadline
        ?.difference(DateTime.now())
        .inSeconds
        .clamp(0, 99999);
    return Scaffold(
      appBar: AppBar(
        title: Text(_submitted ? 'Quiz results' : widget.title),
        actions: [
          if (!_submitted && remaining != null)
            Padding(
              padding: const EdgeInsets.only(right: 17),
              child: Center(
                child: Text(
                  '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          if (_submitted) ...[
            ToolHero(
              eyebrow: 'PRACTICE COMPLETE',
              title: '$_score / $total correct',
              description: _saving
                  ? 'Saving your attempt…'
                  : _saved
                  ? 'Saved to your practice history.'
                  : 'Your result is ready.',
              icon: Icons.emoji_events_outlined,
            ),
            if (_error case final err?) ...[
              Text(err, style: TextStyle(color: theme.colorScheme.error)),
              TextButton(
                onPressed: _finish,
                child: const Text('Retry saving result'),
              ),
            ],
            const SizedBox(height: 10),
            for (final (i, item) in widget.questions.indexed)
              Card(
                child: ListTile(
                  leading: Icon(
                    item.correct(_answers[i])
                        ? Icons.check_circle_outline
                        : Icons.cancel_outlined,
                  ),
                  title: Text(item.prompt),
                  subtitle: Text(
                    'Your answer: ${_answers[i]?.trim().isNotEmpty == true ? _answers[i] : 'Not answered'}'
                    '\nCorrect: ${item.answer}${item.explanation.isEmpty ? '' : '\n${item.explanation}'}',
                  ),
                ),
              ),
          ] else ...[
            LinearProgressIndicator(
              value: (_index + 1) / total,
              semanticsLabel: 'Quiz question progress',
            ),
            const SizedBox(height: 15),
            Text(
              'QUESTION ${_index + 1} OF $total',
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 7),
            Text(q.prompt, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 16),
            if (q.options.isEmpty)
              TextField(
                controller: _typed,
                onChanged: (v) => _answers[_index] = v,
                maxLength: 300,
                decoration: const InputDecoration(labelText: 'Your answer'),
              )
            else
              for (final option in q.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ChoiceChip(
                    label: Text(option),
                    selected: _answers[_index] == option,
                    onSelected: (_) =>
                        setState(() => _answers[_index] = option),
                  ),
                ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (_index > 0)
                  OutlinedButton(
                    onPressed: () => _go(_index - 1),
                    child: const Text('Back'),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: _index + 1 == total
                      ? _finish
                      : () => _go(_index + 1),
                  child: Text(
                    _index + 1 == total ? 'Submit quiz' : 'Next question',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
