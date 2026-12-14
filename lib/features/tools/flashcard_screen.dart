import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/store.dart';
import 'quiz_screen.dart' show parseAiArray;
import 'tool_ui.dart';

bool _due(Map<String, dynamic> card) {
  final next = DateTime.tryParse(textOf(card, 'due'));
  return next == null || !next.isAfter(DateTime.now());
}

class FlashcardScreen extends StatelessWidget {
  const FlashcardScreen({super.key, required this.store});
  final StudyStore store;

  Future<void> _create(BuildContext context) async {
    final row = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _DeckDialog(),
    );
    if (!context.mounted || row == null) return;
    try {
      await store.upsert('flashcard_decks', row);
      if (context.mounted) _open(context, textOf(row, 'id'));
    } catch (e) {
      if (context.mounted) notify(context, readableError(e));
    }
  }

  Future<void> _open(BuildContext context, String id) => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => _DeckScreen(store: store, deckId: id),
        ),
      );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final decks = recentRows(store.rows('flashcard_decks'));
      return Scaffold(
        appBar: AppBar(title: const Text('Flashcards')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: [
            const ToolHero(
              eyebrow: 'SPACED REPETITION',
              title: 'Recall, then reveal.',
              description:
                  'Build decks by subject and revisit cards when they’re due.',
              icon: Icons.style_rounded,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => _create(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New deck'),
              ),
            ),
            const SizedBox(height: 13),
            Text('Your decks', style: Theme.of(context).textTheme.titleMedium),
            if (decks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Create your first deck to start active recall.'),
              ),
            for (final deck in decks)
              ToolTile(
                icon: Icons.layers_outlined,
                title: textOf(deck, 'title', 'Flashcards'),
                description:
                    '${textOf(deck, 'subject', 'General')} · '
                    '${mapsOf(deck['cards']).length} cards · ${mapsOf(deck['cards']).where(_due).length} due',
                onTap: () => _open(context, textOf(deck, 'id')),
              ),
          ],
        ),
      );
    },
  );
}

class _DeckDialog extends StatefulWidget {
  const _DeckDialog();

  @override
  State<_DeckDialog> createState() => _DeckDialogState();
}

class _DeckDialogState extends State<_DeckDialog> {
  final title = TextEditingController(), subject = TextEditingController();
  final form = GlobalKey<FormState>();

  @override
  void dispose() {
    title.dispose();
    subject.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New flashcard deck'),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: title,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Deck name'),
              validator: (s) =>
                  (s ?? '').trim().isEmpty ? 'Enter a deck name' : null,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: subject,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Subject (optional)',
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
          Navigator.pop(context, {
            'id': rowId(),
            'title': title.text.trim(),
            'subject': subject.text.trim().isEmpty
                ? 'General'
                : subject.text.trim(),
            'date': DateTime.now().toIso8601String(),
            'cards': <Map<String, dynamic>>[],
          });
        },
        child: const Text('Create'),
      ),
    ],
  );
}

class _DeckScreen extends StatefulWidget {
  const _DeckScreen({required this.store, required this.deckId});
  final StudyStore store;
  final String deckId;

  @override
  State<_DeckScreen> createState() => _DeckScreenState();
}

class _DeckScreenState extends State<_DeckScreen> {
  final _search = TextEditingController();
  bool _favorites = false, _busy = false;
  String? _error;
  static const _limit = 80;

  Map<String, dynamic>? get _deck {
    for (final item in widget.store.rows('flashcard_decks')) {
      if (item['id'] == widget.deckId) return item;
    }
    return null;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _replace(List<Map<String, dynamic>> cards) async {
    final deck = _deck;
    if (deck == null) return;
    await widget.store.upsert('flashcard_decks', {
      ...deck,
      'cards': cards,
      'date': DateTime.now().toIso8601String(),
    });
  }

  Map<String, dynamic> _make(String front, String back, {String? id}) => {
    'id': id ?? rowId(),
    'front': front,
    'back': back,
    'favorite': false,
    'stage': 0,
  };

  Future<void> _manual({Map<String, dynamic>? old}) async {
    final pair = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _FlashInputDialog(old: old),
    );
    final deck = _deck;
    if (pair == null || deck == null || !mounted) return;
    final cards = mapsOf(deck['cards']);
    if (old == null && cards.length >= _limit) {
      notify(context, 'This deck is full. Create a new deck.');
      return;
    }
    final rows = old == null
        ? [...cards, _make(pair.$1, pair.$2)]
        : [
            for (final card in cards)
              if (card['id'] == old['id'])
                {...card, 'front': pair.$1, 'back': pair.$2}
              else
                card,
          ];
    try {
      await _replace(rows);
    } catch (e) {
      if (mounted) notify(context, readableError(e));
    }
  }

  Future<void> _ai() async {
    if (_busy || !widget.store.aiAvailable) return;
    final deck = _deck;
    if (deck == null) return;
    final data = await showDialog<String>(
      context: context,
      builder: (_) => _FlashGenerateDialog(deckTitle: textOf(deck, 'title')),
    );
    if (data == null || !mounted || _deck == null) return;
    final left = _limit - mapsOf(_deck!['cards']).length;
    if (left <= 0) {
      notify(context, 'This deck is full. Create a new deck.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.store.ai(
        'flashcards',
        jsonEncode({
          'topic': textOf(deck, 'title'),
          'subject': textOf(deck, 'subject'),
          'source': data,
          'count': math.min(left, 8),
          'responseFormat': 'JSON object with flashcards array of objects containing front and back',
        }),
      );
      if (!mounted) return;
      final deckNow = _deck;
      if (deckNow == null) return;
      final cards = mapsOf(deckNow['cards']);
      final additions = <Map<String, dynamic>>[];
      for (final item in parseAiArray(result, 'flashcards')) {
        final front = textOf(item, 'front').trim(),
            back = textOf(item, 'back').trim();
        if (front.isNotEmpty &&
            back.isNotEmpty &&
            front.length <= 400 &&
            back.length <= 1000) {
          additions.add(
            _make(front, back, id: '${rowId()}-${additions.length}'),
          );
        }
        if (cards.length + additions.length >= _limit || additions.length == 8)
          break;
      }
      if (additions.isEmpty)
        throw const FormatException('No valid cards returned.');
      await _replace([...cards, ...additions]);
      if (mounted) notify(context, 'Added ${additions.length} cards.');
    } catch (e) {
      if (mounted) setState(() => _error = readableError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(String id) async {
    final deck = _deck;
    if (deck == null) return;
    try {
      await _replace([
        for (final card in mapsOf(deck['cards']))
          if (card['id'] == id)
            {...card, 'favorite': card['favorite'] != true}
          else
            card,
      ]);
    } catch (e) {
      if (mounted) notify(context, readableError(e));
    }
  }

  Future<void> _deleteCard(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this flashcard?'),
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
    final deck = _deck;
    if (confirmed != true || deck == null || !mounted) return;
    try {
      await _replace(
        mapsOf(deck['cards']).where((row) => row['id'] != id).toList(),
      );
    } catch (e) {
      if (mounted) notify(context, readableError(e));
    }
  }

  Future<void> _deleteDeck() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this deck?'),
        content: const Text(
          'All its flashcards and review progress will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete deck'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.store.remove('flashcard_decks', widget.deckId);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) notify(context, readableError(e));
    }
  }

  Future<void> _review(
    List<Map<String, dynamic>> cards, {
    required bool dueOnly,
  }) async {
    final chosen = (dueOnly ? cards.where(_due) : cards).toList();
    if (chosen.isEmpty) {
      notify(
        context,
        'Nothing is due right now. You can still review all cards.',
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _ReviewScreen(
          cards: chosen,
          onRated: (id, rating) async {
            final current = _deck;
            if (current == null) throw StateError('This deck is unavailable.');
            final review = mapsOf(current['cards']);
            final now = DateTime.now();
            await _replace([
              for (final card in review)
                if (card['id'] == id) _next(card, rating, now) else card,
            ]);
          },
        ),
      ),
    );
  }

  Map<String, dynamic> _next(
    Map<String, dynamic> card,
    String rating,
    DateTime now,
  ) {
    final old = (card['stage'] as num?)?.toInt() ?? 0;
    final stage = switch (rating) {
      'Again' => 0,
      'Hard' => old,
      'Good' => old + 1,
      _ => old + 2,
    };
    final wait = switch (rating) {
      'Again' => const Duration(minutes: 10),
      'Hard' => const Duration(days: 1),
      _ => Duration(days: math.min(30, 1 << math.min(stage, 5))),
    };
    return {
      ...card,
      'stage': stage,
      'due': now.add(wait).toIso8601String(),
      'lastRating': rating,
    };
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final deck = _deck;
      if (deck == null)
        return Scaffold(
          appBar: AppBar(title: const Text('Flashcards')),
          body: const Center(child: Text('This deck is unavailable.')),
        );
      final cards = mapsOf(deck['cards']);
      final query = _search.text.trim().toLowerCase();
      final shown = cards
          .where(
            (row) =>
                (!_favorites || row['favorite'] == true) &&
                ('${row['front']} ${row['back']}').toLowerCase().contains(
                  query,
                ),
          )
          .toList();
      final due = cards.where(_due).length,
          mastered = cards
              .where((c) => ((c['stage'] as num?) ?? 0) >= 4)
              .length;
      return Scaffold(
        appBar: AppBar(
          title: Text(textOf(deck, 'title')),
          actions: [
            IconButton(
              tooltip: 'Delete deck',
              onPressed: _busy ? null : _deleteDeck,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 25),
          children: [
            ToolHero(
              eyebrow: textOf(deck, 'subject', 'GENERAL').toUpperCase(),
              title: '$due cards due',
              description: '${cards.length} cards · $mastered mastered',
              icon: Icons.flip_rounded,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 5,
              children: [
                FilledButton.icon(
                  onPressed: due == 0
                      ? null
                      : () => _review(cards, dueOnly: true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Review due'),
                ),
                if (cards.isNotEmpty)
                  OutlinedButton(
                    onPressed: () => _review(cards, dueOnly: false),
                    child: const Text('Review all'),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _manual(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add card'),
                ),
                if (widget.store.aiAvailable)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _ai,
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(_busy ? 'Generating…' : 'Generate with AI'),
                  ),
              ],
            ),
            if (_busy)
              const LinearProgressIndicator(
                semanticsLabel: 'Generating flashcards',
              ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                labelText: 'Search this deck',
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Favourites'),
                selected: _favorites,
                onSelected: (v) => setState(() => _favorites = v),
              ),
            ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  cards.isEmpty
                      ? 'Add a card to start reviewing.'
                      : 'No cards match your filters.',
                ),
              ),
            for (final card in shown)
              ToolTile(
                icon: Icons.style_outlined,
                title: textOf(card, 'front'),
                description: textOf(card, 'back'),
                onTap: () => _manual(old: card),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Card options',
                  onSelected: (choice) {
                    if (choice == 'favourite') _toggle(textOf(card, 'id'));
                    if (choice == 'delete') _deleteCard(textOf(card, 'id'));
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'favourite',
                      child: Text(
                        card['favorite'] == true
                            ? 'Remove favourite'
                            : 'Favourite',
                      ),
                    ),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _FlashInputDialog extends StatefulWidget {
  const _FlashInputDialog({this.old});
  final Map<String, dynamic>? old;

  @override
  State<_FlashInputDialog> createState() => _FlashInputDialogState();
}

class _FlashInputDialogState extends State<_FlashInputDialog> {
  late final front = TextEditingController(
    text: widget.old?['front'] as String?,
  );
  late final back = TextEditingController(text: widget.old?['back'] as String?);
  final form = GlobalKey<FormState>();

  @override
  void dispose() {
    front.dispose();
    back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.old == null ? 'New flashcard' : 'Edit flashcard'),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: front,
              minLines: 1,
              maxLines: 3,
              maxLength: 400,
              decoration: const InputDecoration(labelText: 'Prompt'),
              validator: (s) =>
                  (s ?? '').trim().isEmpty ? 'Enter a prompt' : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: back,
              minLines: 2,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Answer',
                alignLabelWithHint: true,
              ),
              validator: (s) =>
                  (s ?? '').trim().isEmpty ? 'Enter an answer' : null,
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
          if (form.currentState!.validate())
            Navigator.pop(context, (front.text.trim(), back.text.trim()));
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _FlashGenerateDialog extends StatefulWidget {
  const _FlashGenerateDialog({required this.deckTitle});
  final String deckTitle;
  @override
  State<_FlashGenerateDialog> createState() => _FlashGenerateDialogState();
}

class _FlashGenerateDialogState extends State<_FlashGenerateDialog> {
  final source = TextEditingController();
  @override
  void dispose() {
    source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Generate up to 8 cards'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Use the deck topic “${widget.deckTitle}”, or add supporting material.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: source,
            maxLength: 4500,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Study material (optional)',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, source.text.trim()),
        child: const Text('Generate'),
      ),
    ],
  );
}

class _ReviewScreen extends StatefulWidget {
  const _ReviewScreen({required this.cards, required this.onRated});
  final List<Map<String, dynamic>> cards;
  final Future<void> Function(String id, String rating) onRated;

  @override
  State<_ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<_ReviewScreen> {
  int _index = 0;
  bool _revealed = false, _busy = false;

  Future<void> _rate(String choice) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRated(textOf(widget.cards[_index], 'id'), choice);
      if (mounted)
        setState(() {
          _index++;
          _revealed = false;
        });
    } catch (e) {
      if (mounted) notify(context, readableError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _index >= widget.cards.length;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Review flashcards')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
        children: [
          LinearProgressIndicator(
            value: _index / widget.cards.length,
            semanticsLabel: 'Flashcards reviewed',
          ),
          const SizedBox(height: 14),
          if (done) ...[
            ToolHero(
              eyebrow: 'SESSION COMPLETE',
              title: widget.cards.length == 1
                  ? '1 card reviewed'
                  : '${widget.cards.length} cards reviewed',
              description: 'Your ratings set the next review dates.',
              icon: Icons.check_circle_outline_rounded,
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back to deck'),
            ),
          ] else ...[
            Text(
              'CARD ${_index + 1} OF ${widget.cards.length}',
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 10),
            Card(
              color: theme.colorScheme.primaryContainer,
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                transitionBuilder: (child, animation) => AnimatedBuilder(
                  animation: animation,
                  child: child,
                  builder: (context, face) => Opacity(
                    opacity: animation.value,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .002)
                        ..rotateY((1 - animation.value) * math.pi / 2),
                      child: face,
                    ),
                  ),
                ),
                child: Container(
                  key: ValueKey('$_index-$_revealed'),
                  constraints: const BoxConstraints(minHeight: 210),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(21),
                  child: Text(
                    textOf(widget.cards[_index], _revealed ? 'back' : 'front'),
                    textAlign: TextAlign.center,
                    style:
                        (_revealed
                                ? theme.textTheme.bodyLarge
                                : theme.textTheme.headlineSmall)
                            ?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: _busy
                  ? null
                  : () => setState(() => _revealed = !_revealed),
              icon: const Icon(Icons.flip_rounded),
              label: Text(_revealed ? 'Show prompt' : 'Reveal answer'),
            ),
            if (_revealed) ...[
              const SizedBox(height: 12),
              Text(
                'How well did you remember it?',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  for (final rating in ['Again', 'Hard', 'Good', 'Easy'])
                    OutlinedButton(
                      onPressed: _busy ? null : () => _rate(rating),
                      child: Text(rating),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
