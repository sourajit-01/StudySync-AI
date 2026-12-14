import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studysync/core/store.dart';
import 'package:studysync/features/planner/focus_screen.dart';
import 'package:studysync/features/planner/planner_screen.dart';

void main() {
  testWidgets('planner completes a weekly item and schedules next week once', (
    tester,
  ) async {
    final store = StudyStore();
    final due = DateTime.now().add(const Duration(days: 1));
    await store.upsert('tasks', {
      'id': 'slot',
      'kind': 'Study',
      'title': 'Algorithms lab',
      'subject': 'Algorithms',
      'due': due.toIso8601String(),
      'recurrence': 'Weekly',
    });
    await tester.pumpWidget(MaterialApp(home: PlannerScreen(store: store)));
    await tester.pumpAndSettle();
    final complete = find.byTooltip('Mark complete');
    await tester.ensureVisible(complete);
    await tester.tap(complete);
    await tester.pumpAndSettle();
    expect(store.rows('tasks').length, 2);
    expect(
      store.rows('tasks').firstWhere((r) => r['id'] == 'slot')['done'],
      true,
    );
    final next = store.rows('tasks').firstWhere((r) => r['id'] != 'slot');
    expect(
      DateTime.parse(next['due'] as String).toLocal(),
      DateTime(due.year, due.month, due.day + 7, due.hour, due.minute),
    );
    final undo = find.byTooltip('Mark incomplete');
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    final again = find.byTooltip('Mark complete').first;
    await tester.ensureVisible(again);
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(store.rows('tasks').length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expired focus timer records one session on open', (
    tester,
  ) async {
    final store = StudyStore();
    final now = DateTime.now();
    await store.upsert('localFocusState', {
      'id': 'pomodoro',
      'mode': 0,
      'minutes': [1, 5, 15],
      'subject': 'Mathematics',
      'started': now.subtract(const Duration(minutes: 2)).toIso8601String(),
      'deadline': now.subtract(const Duration(minutes: 1)).toIso8601String(),
    });
    await tester.pumpWidget(MaterialApp(home: FocusScreen(store: store)));
    await tester.pumpAndSettle();
    expect(store.rows('sessions'), hasLength(1));
    expect(store.rows('sessions').single['minutes'], 1);
    expect(store.rows('sessions').single['subject'], 'Mathematics');
    expect(store.rows('localFocusState').single['deadline'], isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(home: FocusScreen(store: store)));
    await tester.pumpAndSettle();
    expect(store.rows('sessions'), hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
