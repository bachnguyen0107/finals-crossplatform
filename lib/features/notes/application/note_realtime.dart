import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/application/auth_providers.dart';
import '../domain/note.dart';

// Live updates for one note
final noteChangesProvider = StreamProvider.autoDispose.family<Note, String>((
  ref,
  noteId,
) {
  final client = ref.watch(supabaseClientProvider);
  final controller = StreamController<Note>();

  final channel = client
      .channel('note-changes-$noteId')
      .onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'notes',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: noteId,
        ),
        callback: (payload) {
          try {
            controller.add(Note.fromMap(payload.newRecord));
          } catch (_) {
          }
        },
      )
      .subscribe();

  ref.onDispose(() {
    unawaited(client.removeChannel(channel));
    unawaited(controller.close());
  });

  return controller.stream;
});