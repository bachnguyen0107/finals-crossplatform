import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sharing/application/sharing_providers.dart';
import '../../domain/note.dart';

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    this.compact = false,
    this.onTap,
  });

  final Note note;

  /// true in list view: the card sizes to its content.
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = note.title.trim().isEmpty ? 'Untitled' : note.title.trim();
    // Never show the content of a locked note in the list.
    final preview = note.isLocked ? 'Locked note' : note.content.trim();

    final previewText = Text(
      preview,
      maxLines: compact ? 2 : 6,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontStyle: note.isLocked ? FontStyle.italic : null,
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  NoteStatusIcons(note: note),
                ],
              ),
              const SizedBox(height: 6),
              if (compact) previewText else Expanded(child: previewText),
              const SizedBox(height: 8),
              Text(
                formatNoteDate(note.updatedAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Status indicators. A note can show several at once.
class NoteStatusIcons extends ConsumerWidget {
  const NoteStatusIcons({super.key, required this.note});

  final Note note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Theme.of(context).colorScheme.primary;
    final sharedIds =
        ref.watch(mySharedNoteIdsProvider).value ?? const <String>{};

    final icons = <Widget>[
      if (note.isPinned)
        _StatusIcon(icon: Icons.push_pin, label: 'Pinned', color: color),
      if (sharedIds.contains(note.id))
        _StatusIcon(
          icon: Icons.people_alt_outlined,
          label: 'Shared',
          color: color,
        ),
      if (note.isLocked)
        _StatusIcon(icon: Icons.lock, label: 'Locked', color: color),
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < icons.length; i++)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
            child: icons[i],
          ),
      ],
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Icon(icon, size: 18, color: color),
    );
  }
}

String formatNoteDate(DateTime time) {
  final t = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
}
