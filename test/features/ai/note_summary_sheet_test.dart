import 'package:finals/features/ai/application/ai_providers.dart';
import 'package:finals/features/ai/data/ai_repository.dart';
import 'package:finals/features/ai/presentation/note_summary_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NoteSummarySheet', () {
    testWidgets('displays summary text and Regenerate calls provider again', (
      tester,
    ) async {
      var callCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            noteSummaryProvider.overrideWith((ref, noteId) async {
              callCount++;
              return '- Summary point $callCount for $noteId';
            }),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showNoteSummarySheet(context, 'note-42'),
                  child: const Text('Summarize'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Summarize'));
      await tester.pumpAndSettle();

      expect(callCount, 1);
      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('- Summary point 1 for note-42'), findsOneWidget);
      expect(
        find.text('The summary is not saved into your note.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Regenerate'));
      await tester.pumpAndSettle();

      expect(callCount, 2);
      expect(find.text('- Summary point 2 for note-42'), findsOneWidget);
    });

    testWidgets('displays AiFailure message and Try again button', (
      tester,
    ) async {
      var attempts = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            noteSummaryProvider.overrideWith((ref, noteId) async {
              attempts++;
              if (attempts == 1) {
                throw const AiFailure('This note is too short to summarize.');
              }
              return '- Recovered summary';
            }),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showNoteSummarySheet(context, 'note-99'),
                  child: const Text('Summarize'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Summarize'));
      await tester.pumpAndSettle();

      expect(attempts, 1);
      expect(
        find.text('This note is too short to summarize.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('- Recovered summary'), findsOneWidget);
    });
  });
}