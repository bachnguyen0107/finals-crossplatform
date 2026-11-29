import 'package:finals/features/ai_qa/application/ask_ai_providers.dart';
import 'package:finals/features/ai_qa/data/ask_ai_repository.dart';
import 'package:finals/features/ai_qa/domain/ai_answer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class AskAiScreen extends ConsumerStatefulWidget {
  const AskAiScreen({super.key});

  @override
  ConsumerState<AskAiScreen> createState() => _AskAiScreenState();
}

class _AskAiScreenState extends ConsumerState<AskAiScreen> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit(bool isLoading) async {
    if (isLoading) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    await ref.read(askAiControllerProvider.notifier).ask(text);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event, bool isLoading) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _submit(isLoading);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(askAiControllerProvider);
    final isLoading = asyncState.isLoading;
    final hasText = _controller.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              Navigator.of(context).maybePop();
            }
          },
        ),
        title: const Text('Ask AI'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Focus(
                    onKeyEvent: (node, event) =>
                        _handleKeyEvent(node, event, isLoading),
                    child: TextField(
                      controller: _controller,
                      enabled: !isLoading,
                      minLines: 2,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        labelText: 'Ask a question about your notes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Locked notes are not searched.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: (!isLoading && hasText)
                          ? () => _submit(isLoading)
                          : null,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Ask'),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _ResultSection(
                    asyncState: asyncState,
                    onRetry: () =>
                        ref.read(askAiControllerProvider.notifier).retry(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultSection extends StatelessWidget {
  const _ResultSection({
    required this.asyncState,
    required this.onRetry,
  });

  final AsyncValue<AiAnswer?> asyncState;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (asyncState.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(width: 12),
            Text('Looking through your notes...'),
          ],
        ),
      );
    }

    if (asyncState.hasError) {
      final err = asyncState.error;
      final message = err is AskAiFailure
          ? err.message
          : 'Unable to reach the server. Check your connection and try again.';

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    final result = asyncState.value;
    if (result == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ask anything covered by your unlocked notes.',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              const Text('• "What do I need to buy?"'),
              const Text('• "When is the team meeting?"'),
              const Text('• "What did I note about project deadlines?"'),
            ],
          ),
        ),
      );
    }

    if (result.insufficient || result.answer == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            "I couldn't find enough information in your notes to answer that.",
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              result.answer!,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
        if (result.sources.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Sources',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final source in result.sources)
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(source.title),
                    onTap: () => context.push('/notes/${source.id}'),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}