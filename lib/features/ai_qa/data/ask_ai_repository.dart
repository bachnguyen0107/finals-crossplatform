import 'dart:async';
import 'dart:io';

import 'package:finals/features/ai_qa/domain/ai_answer.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef AskAiInvoker = Future<FunctionResponse> Function(
  String functionName, {
  Map<String, String>? headers,
  Object? body,
});

class AskAiFailure implements Exception {
  const AskAiFailure({
    required this.message,
    this.code,
  });

  final String message;
  final String? code;

  @override
  String toString() => 'AskAiFailure(code: $code, message: $message)';
}

class AskAiRepository {
  AskAiRepository(
    SupabaseClient client, {
    AskAiInvoker? invoker,
  }) : _invoker = invoker ?? client.functions.invoke;

  final AskAiInvoker _invoker;

  Future<AiAnswer> ask(String question) async {
    final trimmed = question.trim();
    if (trimmed.length < 3 || trimmed.length > 500) {
      throw const AskAiFailure(
        message: 'Please ask a longer question.',
        code: 'bad_question',
      );
    }

    try {
      final response = await _invoker(
        'ai-ask',
        body: <String, dynamic>{'question': trimmed},
      );

      final data = response.data;
      if (data is Map<String, dynamic>) {
        if (data['error'] is String && (data['error'] as String).isNotEmpty) {
          throw _failureFromCode(data['error'] as String);
        }
        return AiAnswer.fromMap(data);
      }
      if (data is Map) {
        final normalized = data.map((k, v) => MapEntry(k.toString(), v));
        if (normalized['error'] is String &&
            (normalized['error'] as String).isNotEmpty) {
          throw _failureFromCode(normalized['error'] as String);
        }
        return AiAnswer.fromMap(normalized);
      }

      throw _failureFromCode('ai_failed');
    } on AskAiFailure {
      rethrow;
    } on FunctionException catch (e) {
      final code = _extractErrorCode(e.details);
      throw _failureFromCode(code);
    } on SocketException {
      throw _failureFromCode(null);
    } on TimeoutException {
      throw _failureFromCode(null);
    } catch (_) {
      throw _failureFromCode(null);
    }
  }

  String? _extractErrorCode(dynamic details) {
    if (details is Map) {
      final raw = details['error'] ?? details['code'];
      if (raw is String && raw.isNotEmpty) {
        return raw;
      }
    }
    return null;
  }

  AskAiFailure _failureFromCode(String? code) {
    switch (code) {
      case 'bad_question':
        return const AskAiFailure(
          message: 'Please ask a longer question.',
          code: 'bad_question',
        );
      case 'ai_busy':
        return const AskAiFailure(
          message: 'The AI is busy right now. Please try again in a moment.',
          code: 'ai_busy',
        );
      case 'ai_failed':
        return const AskAiFailure(
          message: 'The AI could not answer right now. Please try again.',
          code: 'ai_failed',
        );
      case 'db_error':
        return const AskAiFailure(
          message: 'Could not load your notes. Please try again.',
          code: 'db_error',
        );
      default:
        return AskAiFailure(
          message:
              'Unable to reach the server. Check your connection and try again.',
          code: code ?? 'network_error',
        );
    }
  }
}