import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/store.dart';
import 'quiz_screen.dart';
import 'flashcard_screen.dart';
import 'tool_ui.dart';

export 'assistant_screen.dart';
export 'flashcard_screen.dart';
export 'quiz_screen.dart';

class StudyToolsScreen extends StatelessWidget {
  const StudyToolsScreen({super.key, required this.store});
  final StudyStore store;

  void _open(BuildContext context, Widget child) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => child));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Study tools')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
      children: [
        const ToolHero(
          eyebrow: 'ACTIVE LEARNING',
          title: 'Make it stick.',
          description: 'Turn your material into notes, quizzes, and flashcards you can revisit.',
          icon: Icons.science_outlined,
        ),
        const SizedBox(height: 12),
        ToolTile(
          icon: Icons.edit_note_rounded,
          title: 'Notes generator',
          description:
              'Structure your study material and save it to the library.',
          onTap: () => _open(context, NotesGeneratorScreen(store: store)),
        ),
        ToolTile(
          icon: Icons.quiz_outlined,
          title: 'Practice quizzes',
          description:
              'Answer questions, see explanations, and track your results.',
          onTap: () => _open(context, QuizScreen(store: store)),
        ),
        ToolTile(
          icon: Icons.style_outlined,
          title: 'Flashcards',
          description: 'Create decks and review cards when they’re due.',
          onTap: () => _open(context, FlashcardScreen(store: store)),
        ),
      ],
    ),
  );
}

class NotesGeneratorScreen extends StatefulWidget {
  const NotesGeneratorScreen({
    super.key,
    required this.store,
    this.initialText = '',
  });
  final StudyStore store;
  final String initialText;

  @override
  State<NotesGeneratorScreen> createState() => _NotesGeneratorScreenState();
}

class _NotesGeneratorScreenState extends State<NotesGeneratorScreen> {
  final _title = TextEditingController();
  final _subject = TextEditingController();
  late final _source = TextEditingController(text: widget.initialText);
  final _result = TextEditingController();
  final _form = GlobalKey<FormState>();
  String _format = 'Short summary';
  String? _noteId;
  bool _generating = false, _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _source.dispose();
    _result.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_generating ||
        !widget.store.aiAvailable ||
        !_form.currentState!.validate())
      return;
    final material = _source.text.trim();
    if (material.isEmpty) {
      notify(context, 'Paste your study material first.');
      return;
    }
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final result = await widget.store.ai(
        'notes',
        jsonEncode({
          'format': _format,
          'title': _title.text.trim(),
          'subject': _subject.text.trim(),
          'material': material,
        }),
      );
      if (mounted) {
        if (result.trim().isEmpty)
          throw StateError('No notes returned. Try again.');
        _result.text = result.length > 12000
            ? result.substring(0, 12000)
            : result;
      }
    } catch (e) {
      if (mounted) setState(() => _error = readableError(e));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final body = _result.text.trim().isNotEmpty
        ? _result.text.trim()
        : _source.text.trim();
    if (body.isEmpty) {
      notify(context, 'Enter some text to save.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final id = _noteId ?? rowId();
    final existing = widget.store
        .rows('notes')
        .where((row) => row['id'] == id)
        .firstOrNull;
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await widget.store.upsert('notes', {
        if (existing != null) ...existing,
        'id': id,
        'title': _title.text.trim(),
        'subject': _subject.text.trim(),
        'body': body,
        'favorite': existing?['favorite'] == true,
        'date': existing?['date'] ?? now,
        'updatedAt': now,
      });
      if (!mounted) return;
      _noteId = id;
      notify(context, 'Saved to your library.');
    } catch (e) {
      if (mounted) setState(() => _error = readableError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Notes generator')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
          children: [
            const ToolHero(
              eyebrow: 'MAKE REVISION EASIER',
              title: 'From text to notes.',
              description: 'Paste material, choose a format, and edit the result before saving.',
              icon: Icons.edit_note_rounded,
            ),
            const SizedBox(height: 15),
            if (!widget.store.aiAvailable) ...[
              const AiUnavailable(
                description: 'You can still write and save notes manually.',
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _title,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Note title',
                counterText: '',
              ),
              validator: (s) =>
                  (s ?? '').trim().isEmpty ? 'Enter a note title' : null,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _subject,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Subject (optional)',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _format,
              items:
                  const [
                        'Short summary',
                        'Detailed notes',
                        'Bullet points',
                        'Key formulas',
                        'Important definitions',
                        'Exam revision',
                      ]
                      .map(
                        (format) => DropdownMenuItem(
                          value: format,
                          child: Text(format),
                        ),
                      )
                      .toList(),
              onChanged: _generating
                  ? null
                  : (value) => setState(() => _format = value ?? _format),
              decoration: const InputDecoration(labelText: 'AI output format'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _source,
              minLines: 5,
              maxLines: 9,
              maxLength: 6000,
              decoration: const InputDecoration(
                labelText: 'Study material or manual note',
                alignLabelWithHint: true,
              ),
            ),
            FilledButton.icon(
              onPressed: widget.store.aiAvailable && !_generating && !_saving
                  ? _generate
                  : null,
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(_generating ? 'Generating…' : 'Generate notes'),
            ),
            if (_generating)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Generating notes',
                ),
              ),
            if (_error case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 14),
            TextField(
              controller: _result,
              minLines: 4,
              maxLines: 12,
              maxLength: 12000,
              decoration: const InputDecoration(
                labelText: 'Editable result',
                alignLabelWithHint: true,
              ),
            ),
            Wrap(
              spacing: 9,
              runSpacing: 5,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _generating || _saving ? null : _save,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: Text(_saving ? 'Saving…' : 'Save to library'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final text = _result.text.trim().isNotEmpty
                        ? _result.text
                        : _source.text;
                    if (text.trim().isEmpty) return;
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) notify(context, 'Notes copied.');
                  },
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('Copy'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
