import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/auth_providers.dart';
import '../data/auth_repository.dart';

// Opened from the link in the activation email
class ActivateAccountScreen extends ConsumerStatefulWidget {
  const ActivateAccountScreen({super.key, this.tokenHash});

  final String? tokenHash;

  @override
  ConsumerState<ActivateAccountScreen> createState() =>
      _ActivateAccountScreenState();
}

class _ActivateAccountScreenState extends ConsumerState<ActivateAccountScreen> {
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final tokenHash = widget.tokenHash;
    if (tokenHash == null || tokenHash.isEmpty) {
      _loading = false;
      _error = 'This activation link is incomplete. '
          'Open the link from the email again.';
    } else {
      _activate(tokenHash);
    }
  }

  Future<void> _activate(String tokenHash) async {
    final repository = ref.read(authRepositoryProvider);
    String? error;
    try {
      await repository.activateAccount(tokenHash: tokenHash);
    } on AuthFailure catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    if (error == null) ref.invalidate(accountActivatedProvider);
    setState(() {
      _loading = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _error;

    final Widget content;
    if (_loading) {
      content = const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Activating your account...'),
        ],
      );
    } else {
      final success = error == null;
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            success ? Icons.check_circle_outline : Icons.error_outline,
            size: 56,
            color: success ? theme.colorScheme.primary : theme.colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            success ? 'Your account is activated' : 'Activation failed',
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          if (!success) ...[
            const SizedBox(height: 8),
            Text(error, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => context.go('/home'),
            child: const Text('Continue'),
          ),
        ],
      );
    }

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(padding: const EdgeInsets.all(24), child: content),
        ),
      ),
    );
  }
}