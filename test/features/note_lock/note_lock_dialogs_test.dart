import 'package:finals/features/note_lock/data/note_lock_repository.dart';
import 'package:finals/features/note_lock/presentation/enter_password_dialog.dart';
import 'package:finals/features/note_lock/presentation/set_password_dialog.dart';
import 'package:finals/features/note_lock/presentation/unlock_note_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SetPasswordDialog', () {
    testWidgets('validates minimum length and matching confirmation', (
      tester,
    ) async {
      String? result = 'unset';

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await showSetPasswordDialog(context);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '123');
      await tester.enterText(find.byType(TextField).at(1), '123');
      await tester.tap(find.text('Lock'));
      await tester.pump();
      expect(
        find.text('Password must be at least 4 characters.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).at(0), '1234');
      await tester.enterText(find.byType(TextField).at(1), '5678');
      await tester.tap(find.text('Lock'));
      await tester.pump();
      expect(find.text('Passwords do not match.'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(1), '1234');
      await tester.tap(find.text('Lock'));
      await tester.pumpAndSettle();
      expect(result, '1234');
    });
  });

  group('EnterPasswordDialog', () {
    testWidgets('shows Incorrect password inside dialog and stays open', (
      tester,
    ) async {
      var closedWithSuccess = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  closedWithSuccess = await showEnterPasswordDialog(
                    context,
                    title: 'Remove lock',
                    confirmLabel: 'Remove lock',
                    onSubmit: (password) async {
                      if (password != 'secret') {
                        throw const NoteLockFailure('Incorrect password');
                      }
                    },
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.widgetWithText(FilledButton, 'Remove lock'));
      await tester.pumpAndSettle();

      expect(find.text('Incorrect password'), findsOneWidget);
      expect(closedWithSuccess, isFalse);

      await tester.enterText(find.byType(TextField), 'secret');
      await tester.tap(find.widgetWithText(FilledButton, 'Remove lock'));
      await tester.pumpAndSettle();

      expect(closedWithSuccess, isTrue);
    });
  });

  group('UnlockNoteView', () {
    testWidgets('shows error on wrong password and succeeds on valid password', (
      tester,
    ) async {
      var unlocked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UnlockNoteView(
              onUnlock: (password) async {
                if (password != 'secret') {
                  throw const NoteLockFailure('Incorrect password');
                }
                unlocked = true;
              },
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), 'bad');
      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await tester.pumpAndSettle();

      expect(find.text('Incorrect password'), findsOneWidget);
      expect(unlocked, isFalse);

      await tester.enterText(find.byType(TextField), 'secret');
      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await tester.pumpAndSettle();

      expect(unlocked, isTrue);
    });
  });
}