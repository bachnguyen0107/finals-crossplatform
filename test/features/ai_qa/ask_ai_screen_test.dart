import 'package:finals/features/ai_qa/application/ask_ai_providers.dart';
import 'package:finals/features/ai_qa/domain/ai_answer.dart';
import 'package:finals/features/ai_qa/presentation/ask_ai_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _PresetAnswerController extends AskAiController {
  _PresetAnswerController(this._initial);

  final AiAnswer? _initial;

  @override
  AiAnswer? build() => _initial;
}

void main() {
  testWidgets('displays answer and source note titles', (tester) async {
    const answer = AiAnswer(
      answer: 'Meeting is on Friday at 3pm.',
      insufficient: false,
      sources: [
        AiSource(id: 'n-101', title: 'Meeting Notes'),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          askAiControllerProvider.overrideWith(
            () => _PresetAnswerController(answer),
          ),
        ],
        child: const MaterialApp(home: AskAiScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Meeting is on Friday at 3pm.'), findsOneWidget);
    expect(find.text('Sources'), findsOneWidget);
    expect(find.text('Meeting Notes'), findsOneWidget);
  });

  testWidgets('displays insufficient message when not enough information',
      (tester) async {
    const insufficient = AiAnswer(
      answer: null,
      insufficient: true,
      sources: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          askAiControllerProvider.overrideWith(
            () => _PresetAnswerController(insufficient),
          ),
        ],
        child: const MaterialApp(home: AskAiScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        "I couldn't find enough information in your notes to answer that.",
      ),
      findsOneWidget,
    );
  });
}