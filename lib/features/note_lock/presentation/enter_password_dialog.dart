import 'package:flutter/material.dart';

import '../data/note_lock_repository.dart';

/// Hiển thị hộp thoại nhập mật khẩu hiện tại cho các thao tác gỡ khóa,
/// đổi mật khẩu hoặc xóa ghi chú đang khóa.
/// Nếu [onSubmit] ném lỗi, thông báo hiển thị ngay trong hộp thoại và giữ hộp thoại mở.
Future<bool> showEnterPasswordDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required Future<void> Function(String password) onSubmit,
  String? message,
  bool isDestructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => EnterPasswordDialog(
      title: title,
      confirmLabel: confirmLabel,
      onSubmit: onSubmit,
      message: message,
      isDestructive: isDestructive,
    ),
  );
  return result ?? false;
}

class EnterPasswordDialog extends StatefulWidget {
  const EnterPasswordDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.onSubmit,
    this.message,
    this.isDestructive = false,
  });

  final String title;
  final String confirmLabel;
  final Future<void> Function(String password) onSubmit;
  final String? message;
  final bool isDestructive;

  @override
  State<EnterPasswordDialog> createState() => _EnterPasswordDialogState();
}

class _EnterPasswordDialogState extends State<EnterPasswordDialog> {
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_submitting) return;
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() {
        _errorText = 'Please enter the password.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.onSubmit(password);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on NoteLockFailure catch (error) {
      if (mounted) {
        setState(() {
          _errorText = error.message;
          _submitting = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorText = error.toString();
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(widget.title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.message != null) ...[
              Text(widget.message!, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _passwordController,
              autofocus: true,
              enabled: !_submitting,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _handleSubmit(),
              decoration: InputDecoration(
                labelText: 'Password',
                border: const OutlineInputBorder(),
                errorText: _errorText,
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: _submitting
                      ? null
                      : () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: widget.isDestructive
              ? FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                )
              : null,
          onPressed: _submitting ? null : _handleSubmit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.confirmLabel),
        ),
      ],
    );
  }
}