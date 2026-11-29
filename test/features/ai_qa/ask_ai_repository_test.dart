import 'dart:io';

import 'package:finals/features/ai_qa/data/ask_ai_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeSupabaseClient extends Fake implements SupabaseClient {}

void main() {
  group('AskAiRepository', () {
    test('returns AiAnswer with sources on success', () async {
      final repo = AskAiRepository(
        _FakeSupabaseClient(),
        invoker: (name, {headers, body}) async {
          expect(name, 'ai-ask');
          expect(body, {'question': 'When is the meeting?'});
          return FunctionResponse(
            status: 200,
            data: {
              'answer': 'Friday at 3pm in room B2.',
              'insufficient': false,
              'sources': [
                {'id': 'note-1', 'title': 'Team Sync'},
              ],
            },
          );
        },
      );

      final res = await repo.ask('  When is the meeting?  ');
      expect(res.insufficient, isFalse);
      expect(res.answer, 'Friday at 3pm in room B2.');
      expect(res.sources.length, 1);
      expect(res.sources.first.id, 'note-1');
      expect(res.sources.first.title, 'Team Sync');
    });

    test('returns insufficient answer when backend reports insufficient',
        () async {
      final repo = AskAiRepository(
        _FakeSupabaseClient(),
        invoker: (name, {headers, body}) async => FunctionResponse(
          status: 200,
          data: {
            'answer': null,
            'insufficient': true,
            'sources': [],
          },
        ),
      );

      final res = await repo.ask('What is my passport number?');
      expect(res.insufficient, isTrue);
      expect(res.answer, isNull);
      expect(res.sources, isEmpty);
    });

    test('maps ai_busy error to AskAiFailure', () async {
      final repo = AskAiRepository(
        _FakeSupabaseClient(),
        invoker: (name, {headers, body}) async => throw FunctionException(
          status: 503,
          details: {'error': 'ai_busy'},
          reasonPhrase: 'Service Unavailable',
        ),
      );

      await expectLater(
        () => repo.ask('What do I need to buy?'),
        throwsA(
          isA<AskAiFailure>()
              .having((e) => e.code, 'code', 'ai_busy')
              .having(
                (e) => e.message,
                'message',
                'The AI is busy right now. Please try again in a moment.',
              ),
        ),
      );
    });

    test('maps network error to AskAiFailure', () async {
      final repo = AskAiRepository(
        _FakeSupabaseClient(),
        invoker: (name, {headers, body}) async =>
            throw const SocketException('No internet'),
      );

      await expectLater(
        () => repo.ask('What do I need to buy?'),
        throwsA(
          isA<AskAiFailure>().having(
            (e) => e.message,
            'message',
            'Unable to reach the server. Check your connection and try again.',
          ),
        ),
      );
    });
  });
}