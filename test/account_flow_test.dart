import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:studysync/core/store.dart';
import 'package:studysync/features/account/account_screen.dart';
import 'package:studysync/features/account/sign_in_screen.dart';

void main() {
  testWidgets('unconfigured cloud offers functional device-only entry', (
    tester,
  ) async {
    var guest = false;

    await tester.pumpWidget(
      MaterialApp(
        home: SignInScreen(onGuest: () => guest = true, firebaseReady: false),
      ),
    );

    expect(find.text('StudySync AI'), findsOneWidget);

    final submit = find.ancestor(
      of: find.text('Sign in'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );

    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    expect(find.byKey(const ValueKey('account-email')), findsOneWidget);
    expect(find.textContaining('Firebase Email/Password'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue on this device'));
    await tester.tap(find.text('Continue on this device'));

    expect(guest, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recovery form validates before reaching Firebase', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SignInScreen(onGuest: () {}, firebaseReady: true)),
    );

    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset password'), findsOneWidget);
    expect(find.text('Password'), findsNothing);

    await tester.ensureVisible(find.text('Send reset link'));
    await tester.tap(find.text('Send reset link'));
    await tester.pump();

    expect(find.text('Enter a valid email.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-up form validates and returns to the sign-in form', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SignInScreen(onGuest: () {}, firebaseReady: true)),
    );

    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-name')), findsOneWidget);

    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);

    await tester.ensureVisible(find.text('Back to sign in'));
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-name')), findsNothing);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('device profile fields are saved through StudyStore', (
    tester,
  ) async {
    final store = StudyStore();
    addTearDown(store.dispose);

    await tester.pumpWidget(
      MaterialApp(home: AccountScreen(store: store, firebaseReady: false)),
    );

    await tester.tap(find.text('Study preferences'));
    await tester.pumpAndSettle();

    final nameField = find.widgetWithText(TextFormField, 'Full name');

    await tester.enterText(nameField, 'Asha');

    final scrollState = Scrollable.of(
      tester.element(nameField),
      axis: Axis.vertical,
    );

    final scrollable = find.byElementPredicate(
      (element) => identical(element, scrollState.context),
    );

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final save = find.text('Save preferences');

    await tester.scrollUntilVisible(
      save,
      150,
      scrollable: scrollable,
      maxScrolls: 50,
    );

    await tester.pumpAndSettle();

    await Scrollable.ensureVisible(tester.element(save), alignment: 0.5);

    await tester.pumpAndSettle();

    expect(save.hitTestable(), findsOneWidget);

    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(store.rows('profile').single['name'], 'Asha');
    expect(store.rows('profile').single['targetMinutes'], 45);
    expect(find.text('Asha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
