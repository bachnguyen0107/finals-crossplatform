import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ai/presentation/note_summary_sheet.dart';
import '../../attachments/presentation/note_attachments_section.dart';
import '../../labels/application/labels_providers.dart';
import '../../note_lock/application/note_lock_providers.dart';
import '../../note_lock/data/note_lock_repository.dart';
import '../../note_lock/presentation/enter_password_dialog.dart';
import '../../note_lock/presentation/set_password_dialog.dart';
import '../../note_lock/presentation/unlock_note_view.dart';
import '../../sharing/application/sharing_providers.dart';
import '../../sharing/domain/share_models.dart';
import '../../sharing/presentation/share_note_dialog.dart';
import '../application/auto_saver.dart';
import '../application/notes_providers.dart';
import '../application/note_realtime.dart';
import '../domain/note.dart';
import 'widgets/delete_note_dialog.dart';
import 'widgets/save_status_indicator.dart';
import '../../settings/application/settings_providers.dart';

enum _LockMenuAction { changePassword, removeLock }

/// One screen for both creating and editing a note.
class NoteEditorScreen extends ConsumerWidget {
  const NoteEditorScreen({super.key, this.noteId});

  final String? noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = noteId;
    if (id == null) return const _NoteEditorForm();

    return ref
        .watch(noteByIdProvider(id))
        .when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (error, _) => Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => _leave(context),
              ),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error.toString(), textAlign: TextAlign.center),
              ),
            ),
          ),
          data: (note) => _NoteEditorForm(note: note),
        );
  }
}

void _leave(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/home');
  }
}

class _NoteEditorForm extends ConsumerStatefulWidget {
  const _NoteEditorForm({this.note});

  final Note? note;

  @override
  ConsumerState<_NoteEditorForm> createState() => _NoteEditorFormState();
}

class _NoteEditorFormState extends ConsumerState<_NoteEditorForm> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late final NotesController _notes;
  late final AutoSaver _saver;

  String? _noteId;
  // Latest text, kept as plain strings so a save can still run
  // after the text controllers are disposed.
  String _title = '';
  String _content = '';
  SaveStatus _status = SaveStatus.idle;
  bool _closing = false;
  bool _deleted = false;
  late bool _isPinned;
  bool _pinning = false;
  bool _isReadOnly = false;
  late bool _isLocked;
  // Kept strictly in memory for the current editor session; cleared on leave.
  String? _sessionPassword;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final note = widget.note;
    _noteId = note?.id;
    _title = note?.title ?? '';
    _content = note?.content ?? '';
    _titleController = TextEditingController(text: _title);
    _contentController = TextEditingController(text: _content);
    _notes = ref.read(notesControllerProvider.notifier);
    _saver = AutoSaver(
      save: _save,
      onStatusChanged: (status) {
        if (mounted) setState(() => _status = status);
      },
    );
    _isPinned = note?.isPinned ?? false;
    _isLocked = note?.isLocked ?? false;
    _isReadOnly = note != null && note.ownerId != ref.read(notesUserIdProvider);
    // Save right away when the app is paused, hidden or closed,
    // e.g. switching browser tabs or pressing Home on Android.
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed && !_isReadOnly) {
          unawaited(_saver.flush());
        }
      },
    );
  }

  @override
  void didUpdateWidget(covariant _NoteEditorForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    final updated = widget.note;
    if (updated != null && updated.isLocked != _isLocked) {
      _isLocked = updated.isLocked;
      if (!_isLocked) {
        _sessionPassword = null;
        _content = updated.content;
        _contentController.text = updated.content;
      }
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Save the last changes when the screen goes away.
    if (!_isReadOnly) {
      unawaited(_saver.flush());
    }
    _sessionPassword = null;
    _saver.dispose();
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_deleted || _isReadOnly) return;
    final title = _title.trim();
    final content = _content;
    final id = _noteId;

    if (_isLocked) {
      final sessionPassword = _sessionPassword;
      if (id == null || sessionPassword == null) return;
      await ref
          .read(noteLockRepositoryProvider)
          .save(noteId: id, password: sessionPassword, content: content);
      // Keep notes.content empty while locked so the DB trigger allows title updates.
      await _notes.saveNote(id, title: title, content: '');
      return;
    }

    if (id == null) {
      // Do not create empty notes.
      if (title.isEmpty && content.trim().isEmpty) return;
      final created = await _notes.create(title: title, content: content);
      _noteId = created.id;
      if (mounted) setState(() {}); // shows owner actions
    } else {
      await _notes.saveNote(id, title: title, content: content);
    }
  }

  void _onTitleChanged(String value) {
    if (_isReadOnly) return;
    _title = value;
    _saver.markChanged();
  }

  void _onContentChanged(String value) {
    if (_isReadOnly) return;
    _content = value;
    _saver.markChanged();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    if (_isReadOnly || (_isLocked && _sessionPassword == null)) {
      _sessionPassword = null;
      _leave(context);
      return;
    }

    await _saver.flush();
    if (!mounted) return;

    if (_saver.status == SaveStatus.failed) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Changes not saved'),
          content: const Text(
            'Your latest changes could not be saved. Leave anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Stay'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (leave != true) {
        _closing = false;
        return;
      }
    }
    _sessionPassword = null;
    _leave(context);
  }

  Future<void> _unlockSession(String password) async {
    final id = _noteId;
    if (id == null) return;
    final unlockedContent = await ref
        .read(noteLockRepositoryProvider)
        .open(noteId: id, password: password);
    if (!mounted) return;
    setState(() {
      _sessionPassword = password;
      _content = unlockedContent;
      _contentController.text = unlockedContent;
    });
  }

  Future<void> _lockNote() async {
    final id = _noteId;
    if (id == null || _isLocked) return;

    final messenger = ScaffoldMessenger.of(context);
    await _saver.flush();
    if (!mounted) return;

    if (_saver.status == SaveStatus.failed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Save your latest changes before locking this note.'),
        ),
      );
      return;
    }

    final password = await showSetPasswordDialog(
      context,
      title: 'Lock note',
      confirmLabel: 'Lock',
    );
    if (password == null || !mounted) return;

    try {
      await ref
          .read(noteLockRepositoryProvider)
          .lock(noteId: id, password: password);
    } on NoteLockFailure catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
      return;
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }

    if (!mounted) return;
    setState(() {
      _isLocked = true;
      _sessionPassword = null;
      _content = '';
      _contentController.clear();
      _status = SaveStatus.idle;
    });
    _notes.refresh();
    ref.invalidate(noteByIdProvider(id));
    messenger.showSnackBar(const SnackBar(content: Text('Note locked')));
  }

  Future<void> _changePassword() async {
    final id = _noteId;
    if (id == null || !_isLocked) return;

    final messenger = ScaffoldMessenger.of(context);
    final noteLock = ref.read(noteLockRepositoryProvider);
    String? verifiedCurrentPassword;

    final verified = await showEnterPasswordDialog(
      context,
      title: 'Change password',
      message: 'Enter the current password first.',
      confirmLabel: 'Next',
      onSubmit: (currentPassword) async {
        await noteLock.open(noteId: id, password: currentPassword);
        verifiedCurrentPassword = currentPassword;
      },
    );

    if (!verified || verifiedCurrentPassword == null || !mounted) return;

    final newPassword = await showSetPasswordDialog(
      context,
      title: 'New password',
      confirmLabel: 'Change password',
    );
    if (newPassword == null || !mounted) return;

    try {
      await noteLock.changePassword(
        noteId: id,
        password: verifiedCurrentPassword!,
        newPassword: newPassword,
      );
    } on NoteLockFailure catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
      return;
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }

    if (!mounted) return;
    if (_sessionPassword != null) {
      _sessionPassword = newPassword;
    }
    _notes.refresh();
    ref.invalidate(noteByIdProvider(id));
    messenger.showSnackBar(const SnackBar(content: Text('Password changed')));
  }

  Future<void> _removeLock() async {
    final id = _noteId;
    if (id == null || !_isLocked) return;

    final messenger = ScaffoldMessenger.of(context);
    String restoredContent = _content;

    final removed = await showEnterPasswordDialog(
      context,
      title: 'Remove lock',
      message: 'Enter the password to remove the lock from this note.',
      confirmLabel: 'Remove lock',
      onSubmit: (password) async {
        if (_sessionPassword != null) {
          await _saver.flush();
          if (_saver.status == SaveStatus.failed) {
            throw const NoteLockFailure(
              'Save your latest changes before removing the lock.',
            );
          }
        }
        restoredContent = await ref
            .read(noteLockRepositoryProvider)
            .unlock(noteId: id, password: password);
      },
    );

    if (!removed || !mounted) return;
    setState(() {
      _isLocked = false;
      _sessionPassword = null;
      _content = restoredContent;
      _contentController.text = restoredContent;
    });
    _notes.refresh();
    ref.invalidate(noteByIdProvider(id));
    messenger.showSnackBar(const SnackBar(content: Text('Lock removed')));
  }

  Future<void> _openShareDialog() async {
    final id = _noteId;
    if (id == null) return;
    final currentTitle = _title.trim().isEmpty ? 'Untitled' : _title.trim();
    await showDialog<void>(
      context: context,
      builder: (_) => ShareNoteDialog(noteId: id, noteTitle: currentTitle),
    );
  }

  Future<void> _openSummarySheet() async {
    final id = _noteId;
    if (id == null || _isLocked) return;
    if (!_isReadOnly) {
      await _saver.flush();
    }
    if (!mounted) return;
    await showNoteSummarySheet(context, id);
  }

  Future<void> _togglePin() async {
    if (_pinning) return;
    // Make sure the note exists on the server before pinning it.
    await _saver.flush();
    final id = _noteId;
    if (id == null || !mounted) return;

    setState(() => _pinning = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await _notes.setPinned(id, pinned: !_isPinned);
      if (mounted) setState(() => _isPinned = updated.isPinned);
      messenger.showSnackBar(
        SnackBar(
          content: Text(updated.isPinned ? 'Note pinned' : 'Note unpinned'),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  Future<void> _delete() async {
    final id = _noteId;
    if (id == null) return;
    final title = _title.trim().isEmpty ? 'Untitled' : _title.trim();
    final messenger = ScaffoldMessenger.of(context);

    if (_isLocked) {
      final deleted = await showEnterPasswordDialog(
        context,
        title: 'Delete locked note',
        message: 'Enter the password to permanently delete "$title".',
        confirmLabel: 'Delete',
        isDestructive: true,
        onSubmit: (password) async {
          _deleted = true;
          try {
            await ref
                .read(noteLockRepositoryProvider)
                .delete(noteId: id, password: password);
          } catch (_) {
            _deleted = false;
            rethrow;
          }
        },
      );
      if (!deleted || !mounted) return;
      _notes.refresh();
      _sessionPassword = null;
      _closing = true;
      _leave(context);
      messenger.showSnackBar(const SnackBar(content: Text('Note deleted')));
      return;
    }

    final confirmed = await confirmDeleteNote(context, title: title);
    if (!confirmed || !mounted) return;

    _deleted = true; // stop auto-save for this note
    try {
      await _notes.delete(id);
    } catch (error) {
      _deleted = false;
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (!mounted) return;
    _closing = true;
    _leave(context);
    messenger.showSnackBar(const SnackBar(content: Text('Note deleted')));
  }

  // Someone else changed the note (or the same user on another device).
  void _applyRemoteChange(Note remote) {
    if (!mounted || _deleted || _closing) return;
    // Lock state changed elsewhere: reload so the right view is shown.
    if (remote.isLocked != _isLocked) {
      ref.invalidate(noteByIdProvider(remote.id));
      return;
    }
    // Locked content never travels through realtime.
    if (_isLocked) return;
    if (_saver.hasUnsavedChanges) return;
    if (remote.title == _title && remote.content == _content) return;

    setState(() {
      _title = remote.title;
      _content = remote.content;
      _replaceText(_titleController, remote.title);
      _replaceText(_contentController, remote.content);
    });
    _notes.applyRemoteChange(remote);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('This note was updated by someone else.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  // Swap the text but keep the cursor where it was when possible.
  static void _replaceText(TextEditingController controller, String text) {
    if (controller.text == text) return;
    final offset = controller.selection.baseOffset;
    final safeOffset = offset < 0 || offset > text.length
        ? text.length
        : offset;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: safeOffset),
    );
  }

  NoteAccess _resolveAccess() {
    final note = widget.note;
    if (note == null) return NoteAccess.owner;
    if (note.ownerId == ref.watch(notesUserIdProvider)) return NoteAccess.owner;
    final accessAsync = ref.watch(
      noteAccessProvider((noteId: note.id, ownerId: note.ownerId)),
    );
    return accessAsync.when(
      data: (access) => access,
      loading: () => NoteAccess.read,
      error: (_, _) => NoteAccess.read,
    );
  }

  @override
  Widget build(BuildContext context) {
    final access = _resolveAccess();
    final isOwner = access == NoteAccess.owner;
    final isReadOnly = access == NoteAccess.read;
    _isReadOnly = isReadOnly;

    final showOwnerLockedView =
        _isLocked && isOwner && _sessionPassword == null;
    final showRecipientLockedView = _isLocked && !isOwner;
    // Live updates while the note is open.
    final liveNoteId = _noteId;
    if (liveNoteId != null) {
      ref.listen<AsyncValue<Note>>(noteChangesProvider(liveNoteId), (_, next) {
        final remote = next.value;
        if (remote != null) _applyRemoteChange(remote);
      });
    }

    return PopScope(
      // Handle system/browser back ourselves so pending changes are saved.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: _close,
          ),
          title: isReadOnly
              ? const Chip(
                  label: Text('View only'),
                  visualDensity: VisualDensity.compact,
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SaveStatusIndicator(
                      status: _status,
                      onRetry: () => _saver.flush(),
                    ),
                    if (access == NoteAccess.edit) ...[
                      const SizedBox(width: 8),
                      const Chip(
                        label: Text('Shared with you'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ],
                ),
          actions: [
            if (_noteId != null && !_isLocked)
              IconButton(
                tooltip: 'Summarize',
                icon: const Icon(Icons.auto_awesome_outlined),
                onPressed: _openSummarySheet,
              ),
            if (isOwner && _noteId != null && !_isLocked)
              IconButton(
                tooltip: 'Lock note',
                icon: const Icon(Icons.lock_open_outlined),
                onPressed: _lockNote,
              ),
            if (isOwner && _noteId != null && _isLocked)
              PopupMenuButton<_LockMenuAction>(
                tooltip: 'Lock options',
                icon: const Icon(Icons.lock),
                onSelected: (action) {
                  switch (action) {
                    case _LockMenuAction.changePassword:
                      _changePassword();
                    case _LockMenuAction.removeLock:
                      _removeLock();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: _LockMenuAction.changePassword,
                    child: Text('Change password'),
                  ),
                  PopupMenuItem(
                    value: _LockMenuAction.removeLock,
                    child: Text('Remove lock'),
                  ),
                ],
              ),
            if (isOwner && _noteId != null && !_isLocked)
              IconButton(
                tooltip: 'Share note',
                icon: const Icon(Icons.share_outlined),
                onPressed: _openShareDialog,
              ),
            if (isOwner && _noteId != null && !_isLocked)
              IconButton(
                tooltip: _isPinned ? 'Unpin note' : 'Pin note',
                icon: Icon(
                  _isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                ),
                onPressed: _pinning ? null : _togglePin,
              ),
            if (isOwner && _noteId != null)
              IconButton(
                tooltip: 'Delete note',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete,
              ),
          ],
        ),
        body: showRecipientLockedView
            ? const _OwnerLockedMessage()
            : showOwnerLockedView
            ? UnlockNoteView(onUnlock: _unlockSession)
            : _buildFields(context, access),
      ),
    );
  }

  Widget _buildFields(BuildContext context, NoteAccess access) {
    final theme = Theme.of(context);
    final savedNoteId = _noteId;
    final isOwner = access == NoteAccess.owner;
    final isReadOnly = access == NoteAccess.read;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            children: [
              TextField(
                controller: _titleController,
                readOnly: isReadOnly,
                autofocus: widget.note == null && !isReadOnly,
                textInputAction: TextInputAction.next,
                style: theme.textTheme.headlineSmall,
                decoration: const InputDecoration(
                  hintText: 'Title',
                  border: InputBorder.none,
                ),
                onChanged: _onTitleChanged,
              ),
              const Divider(height: 1),
              Expanded(
                child: TextField(
                  controller: _contentController,
                  readOnly: isReadOnly,
                  expands: true,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textAlignVertical: TextAlignVertical.top,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontSize: ref.watch(noteFontSizeValueProvider),
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Start typing your note...',
                    border: InputBorder.none,
                  ),
                  onChanged: _onContentChanged,
                ),
              ),
              if (savedNoteId != null) ...[
                if (isOwner) _NoteLabelsSelector(noteId: savedNoteId),
                NoteAttachmentsSection(
                  noteId: savedNoteId,
                  readOnly: isReadOnly,
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Save the note first to add files',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteLabelsSelector extends ConsumerWidget {
  const _NoteLabelsSelector({required this.noteId});

  final String noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allLabelsAsync = ref.watch(labelsControllerProvider);
    final attachedIdsAsync = ref.watch(noteLabelIdsProvider(noteId));
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 20),
        Text('Labels', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        allLabelsAsync.when(
          loading: () => const SizedBox(
            height: 32,
            child: Align(
              alignment: Alignment.centerLeft,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (err, _) => Text(
            'Could not load labels: $err',
            style: TextStyle(color: theme.colorScheme.error),
          ),
          data: (labels) {
            if (labels.isEmpty) {
              return Text(
                'No labels created yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              );
            }

            final attachedIds = attachedIdsAsync.value ?? const <String>{};

            return Wrap(
              spacing: 8,
              runSpacing: 6,
              children: labels.map<Widget>((label) {
                final selected = attachedIds.contains(label.id);
                return FilterChip(
                  label: Text(label.name),
                  selected: selected,
                  onSelected: (_) async {
                    try {
                      await ref
                          .read(noteLabelIdsProvider(noteId).notifier)
                          .toggleLabel(label.id);
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text('$e')));
                    }
                  },
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

class _OwnerLockedMessage extends StatelessWidget {
  const _OwnerLockedMessage();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 48),
            SizedBox(height: 12),
            Text(
              'This note is locked by its owner.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
