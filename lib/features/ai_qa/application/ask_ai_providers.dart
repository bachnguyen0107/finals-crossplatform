import 'package:finals/features/ai_qa/data/ask_ai_repository.dart';
import 'package:finals/features/ai_qa/domain/ai_answer.dart';
import 'package:finals/features/auth/application/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final askAiRepositoryProvider = Provider<AskAiRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return AskAiRepository(client);
});

final askAiControllerProvider =
    AsyncNotifierProvider<AskAiController, AiAnswer?>(AskAiController.new);

class AskAiController extends AsyncNotifier<AiAnswer?> {
  String? _lastQuestion;

  String? get lastQuestion => _lastQuestion;

  @override
  AiAnswer? build() => null;

  Future<void> ask(String question) async {
    final trimmed = question.trim();
    _lastQuestion = trimmed;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(askAiRepositoryProvider);
      return repo.ask(trimmed);
    });
  }

  Future<void> retry() async {
    final q = _lastQuestion;
    if (q == null || q.isEmpty) return;
    await ask(q);
  }
}