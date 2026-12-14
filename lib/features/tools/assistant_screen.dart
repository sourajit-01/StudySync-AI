import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/store.dart';
import 'study_ai_client.dart';
import 'tool_ui.dart';

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key, required this.store});
  final StudyStore store;

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  String? _selectedTopic;
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  String? _session;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _persist(List<Map<String, dynamic>> chat) async {
    final first = chat.firstWhere((m) => m['role'] == 'user', orElse: () => {});
    final seed = textOf(first, 'content', 'Study conversation').trim();
    await widget.store.upsert('ai_conversations', {
      'id': _session,
      'title': seed.length > 70 ? '${seed.substring(0, 67)}…' : seed,
      'date': DateTime.now().toIso8601String(),
      'messages': chat,
    });
  }

  Future<void> _generate({bool regenerate = false}) async {
    if (_busy || !widget.store.studySkillsAvailable) return;
    final topic = regenerate ? _lastTopic : _selectedTopic;
    if (topic == null || !studySkillTopics.containsKey(topic)) return;
    final beforeRetry = regenerate ? _messages : null;
    var contextMessages = List<Map<String, dynamic>>.from(_messages);
    if (regenerate) {
      if (contextMessages.last['role'] == 'assistant') {
        contextMessages.removeLast();
      }
    } else {
      contextMessages.add({
        'role': 'user',
        'topic': topic,
        'content': studySkillTopics[topic],
      });
    }
    // Keep a bounded transcript under the Firestore document size limit.
    // Retain the opening message for the history title, plus the recent turns.
    if (contextMessages.length > 34) {
      contextMessages = [
        contextMessages.first,
        ...contextMessages.sublist(contextMessages.length - 32),
      ];
    }
    _session ??= rowId();
    setState(() {
      _busy = true;
      _error = null;
      _messages = contextMessages;
    });
    _toLatest();
    try {
      if (!regenerate) await _persist(contextMessages);
      final result = (await widget.store.studySkill(topic)).trim();
      if (!mounted) return;
      if (result.isEmpty) throw StateError('No answer returned. Try again.');
      final reply = result.length > 10000 ? result.substring(0, 10000) : result;
      final chat = [
        ...contextMessages,
        {'role': 'assistant', 'content': reply},
      ];
      setState(() => _messages = chat);
      await _persist(chat);
      _toLatest();
    } catch (e) {
      if (mounted) {
        setState(() {
          if (beforeRetry != null) _messages = beforeRetry;
          _error = readableError(e);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? get _lastTopic {
    final last = _messages.lastWhere(
      (m) => m['role'] == 'user',
      orElse: () => const <String, dynamic>{},
    );
    final topic = last['topic'];
    return topic is String && studySkillTopics.containsKey(topic)
        ? topic
        : null;
  }

  void _newConversation() {
    if (_busy) return;
    setState(() {
      _session = null;
      _selectedTopic = null;
      _messages = [];
      _error = null;
    });
  }

  Future<void> _history() async {
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final list = recentRows(widget.store.rows('ai_conversations'));
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Conversation history',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('Your saved conversations will appear here.'),
                    )
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final row in list)
                            ToolTile(
                              icon: Icons.forum_outlined,
                              title: textOf(row, 'title'),
                              description: textOf(row, 'date').split('T').first,
                              onTap: () => Navigator.of(ctx).pop(row),
                              trailing: IconButton(
                                tooltip: 'Delete conversation',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (dialog) => AlertDialog(
                                      title: const Text('Delete conversation?'),
                                      content: const Text(
                                        'This removes its saved history.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dialog, false),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(dialog, true),
                                          child: const Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true) return;
                                  try {
                                    await widget.store.remove(
                                      'ai_conversations',
                                      textOf(row, 'id'),
                                    );
                                    if (mounted &&
                                        _session == textOf(row, 'id'))
                                      _newConversation();
                                  } catch (e) {
                                    if (context.mounted)
                                      notify(context, readableError(e));
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _session = textOf(selected, 'id');
      _messages = mapsOf(selected['messages']);
      _error = null;
    });
    _toLatest();
  }

  Widget _bubble(Map<String, dynamic> item) {
    final c = Theme.of(context).colorScheme;
    final student = item['role'] == 'user';
    final body = textOf(item, 'content');
    return Align(
      alignment: student ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: student ? .87 : 1,
        child: Card(
          color: student ? c.primaryContainer : c.surfaceContainerLow,
          elevation: 0,
          margin: const EdgeInsets.only(top: 10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      student
                          ? Icons.person_outline
                          : Icons.auto_awesome_rounded,
                      size: 17,
                      color: c.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        student ? 'YOU' : 'STUDY ASSISTANT',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: student ? c.onPrimaryContainer : c.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (!student)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Copy answer',
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: body));
                          if (mounted) notify(context, 'Answer copied.');
                        },
                        icon: const Icon(Icons.copy_rounded, size: 17),
                      ),
                  ],
                ),
                if (student)
                  SelectableText(
                    body,
                    style: TextStyle(color: c.onPrimaryContainer),
                  )
                else
                  GeneratedText(
                    body.replaceAllMapped(
                      RegExp(
                        r'^([ \t]*[-*+])[ \t]+\[[ xX]\][ \t]*',
                        multiLine: true,
                      ),
                      (match) => '${match[1]} ',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final ready = widget.store.studySkillsAvailable;
      final colors = Theme.of(context).colorScheme;
      return Scaffold(
        appBar: AppBar(
          title: const Text('AI Assistant'),
          actions: [
            IconButton(
              tooltip: 'New conversation',
              onPressed: _busy || _messages.isEmpty ? null : _newConversation,
              icon: const Icon(Icons.add_comment_outlined),
            ),
            IconButton(
              tooltip: 'Conversation history',
              onPressed: _busy ? null : _history,
              icon: const Icon(Icons.history_rounded),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(18, 7, 18, 15),
                children: [
                  const ToolHero(
                    eyebrow: 'YOUR STUDY COPILOT',
                    title: 'Build better study habits.',
                    description: 'Choose a public study skill to get practical guidance.',
                    icon: Icons.auto_awesome_rounded,
                  ),
                  if (!ready) ...[
                    const SizedBox(height: 9),
                    const AiUnavailable(),
                  ],
                  ..._messages.map(_bubble),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(top: 14),
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Generating response',
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  if (!_busy && ready && _lastTopic != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _generate(regenerate: true),
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(
                          _error == null ? 'Regenerate answer' : 'Retry answer',
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (ready)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Text(
                  'Questions and recent context go to Gemini. Don’t include private information.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            if (ready)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: DropdownButton<String>(
                          value: _selectedTopic,
                          isExpanded: true,
                          hint: const Text('Choose a study skill'),
                          items: [
                            for (final topic in studySkillTopics.entries)
                              DropdownMenuItem(
                                value: topic.key,
                                child: Text(topic.value),
                              ),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) =>
                                    setState(() => _selectedTopic = value),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Ask about this skill',
                        onPressed: !_busy && _selectedTopic != null
                            ? () => _generate()
                            : null,
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
