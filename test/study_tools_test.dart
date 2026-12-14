import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/core/store.dart';
import '../lib/features/tools/study_tools_screen.dart';

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(440, 950);
  tester.view.devicePixelRatio = 1;

  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> pressFinder(WidgetTester tester, Finder item) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();

  await Scrollable.ensureVisible(tester.element(item), alignment: 0.5);

  await tester.pumpAndSettle();

  expect(item.hitTestable(), findsOneWidget);

  await tester.tap(item);
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, String text) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();

  final label = find.text(text);

  if (label.evaluate().isEmpty) {
    final scroll = find.byType(Scrollable).first;

    await tester.scrollUntilVisible(label, 100, scrollable: scroll);
  }

  await pressFinder(tester, label.last);
}

void main() {
  testWidgets('writes an offline note to the actual library collection', (
    tester,
  ) async {
    phone(tester);

    final store = StudyStore();
    addTearDown(store.dispose);

    await tester.pumpWidget(
      MaterialApp(home: NotesGeneratorScreen(store: store)),
    );

    expect(find.text('AI isn’t connected'), findsOneWidget);

    final fields = find.byType(TextField);

    await tester.enterText(fields.at(0), 'Network fundamentals');
    await tester.enterText(fields.at(1), 'Computer Networks');
    await tester.enterText(fields.at(2), 'A router forwards packets.');

    await press(tester, 'Save to library');

    final record = store.rows('notes').single;

    expect(record['title'], 'Network fundamentals');
    expect(record['body'], 'A router forwards packets.');
    expect(record['subject'], 'Computer Networks');
    expect(tester.takeException(), isNull);
  });

  testWidgets('scores and saves a manual quiz attempt', (tester) async {
    phone(tester);

    final store = StudyStore();
    addTearDown(store.dispose);

    await tester.pumpWidget(MaterialApp(home: QuizScreen(store: store)));

    await tester.enterText(find.byType(TextField).first, 'Networking');

    await press(tester, 'Add question');

    final dialog = find.byType(AlertDialog);

    final input = find.descendant(of: dialog, matching: find.byType(TextField));

    await tester.enterText(input.at(0), 'Which protocol resolves a hostname?');

    await tester.enterText(input.at(1), 'DNS\nTCP');
    await tester.enterText(input.at(2), 'DNS');

    await tester.enterText(input.at(3), 'DNS maps domain names to addresses.');

    await press(tester, 'Add');
    await press(tester, 'Start quiz');
    await press(tester, 'DNS');
    await press(tester, 'Submit quiz');

    expect(find.text('1 / 1 correct'), findsOneWidget);

    final record = store.rows('quiz_attempts').single;

    expect(record['score'], 1);
    expect(record['subject'], 'Networking');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sends only a preset skill through callback and saves the returned answer',
    (tester) async {
      phone(tester);

      var requests = 0;

      final store = StudyStore(
        requestStudySkill: (topic) async {
          expect(topic, 'active-recall');

          requests++;

          return 'A router forwards packets between networks.';
        },
      );

      addTearDown(store.dispose);

      await tester.pumpWidget(MaterialApp(home: AssistantScreen(store: store)));

      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);

      final dropdown = find.byType(DropdownButton<String>);

      expect(dropdown, findsOneWidget);

      await tester.tap(dropdown);
      await tester.pumpAndSettle();

      final option = find.text('Learn active recall').hitTestable();

      expect(option, findsOneWidget);

      await tester.tap(option);
      await tester.pumpAndSettle();

      expect(
        tester.widget<DropdownButton<String>>(dropdown).value,
        'active-recall',
      );

      final send = find.byTooltip('Ask about this skill');

      expect(send, findsOneWidget);

      await tester.tap(send);
      await tester.pumpAndSettle();

      expect(requests, 1);

      expect(
        find.text(
          'A router forwards packets between networks.',
          findRichText: true,
        ),
        findsOneWidget,
      );

      expect(
        jsonEncode(store.rows('ai_conversations').single['messages']),
        contains('forwards packets'),
      );

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rating a revealed card schedules a future review', (
    tester,
  ) async {
    phone(tester);

    final store = StudyStore();
    addTearDown(store.dispose);

    await store.upsert('flashcard_decks', {
      'id': 'test',
      'title': 'Testing',
      'subject': 'Engineering',
      'cards': [
        {
          'id': 'card1',
          'front': 'What is a route?',
          'back': 'The path to a destination.',
        },
      ],
    });

    await tester.pumpWidget(MaterialApp(home: FlashcardScreen(store: store)));

    await press(tester, 'Testing');
    await press(tester, 'Review due');
    await press(tester, 'Reveal answer');

    expect(find.text('The path to a destination.'), findsOneWidget);

    await press(tester, 'Good');

    expect(find.text('1 card reviewed'), findsOneWidget);

    final card =
        (store.rows('flashcard_decks').single['cards'] as List).single as Map;

    expect(card['lastRating'], 'Good');

    expect(
      DateTime.parse(card['due'] as String).isAfter(DateTime.now()),
      isTrue,
    );

    expect(tester.takeException(), isNull);
  });
}
