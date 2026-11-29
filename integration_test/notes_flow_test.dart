import 'package:finals/app/app.dart';
import 'package:finals/features/auth/application/auth_providers.dart';
import 'package:finals/features/auth/data/auth_repository.dart';
import 'package:finals/features/notes/application/notes_providers.dart';
import 'package:finals/features/notes/data/notes_repository.dart';
import 'package:finals/features/notes/domain/note.dart';
import 'package:finals/features/settings/application/settings_providers.dart';
import 'package:finals/features/sharing/application/sharing_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Fake user who is already logged in and activated.
final _testUser = User(
  id: 'user-1',
  appMetadata: const {},
  userMetadata: const {'display_name': 'Tester'},
  aud: 'authenticated',
  email: 'tester@example.com',
  createdAt: DateTime.utc(2026, 11, 1).toIso8601String(),
);

final _testSession = Session(
  accessToken: 'test-token',
  tokenType: 'bearer',
  user: _testUser,
);

class FakeAuthRepository extends Fake implements AuthRepository {
  @override
  User? get currentUser => _testUser;

  @override
  Session? get currentSession => _testSession;

  @override
  Stream<AuthState> authStateChanges() => const Stream.empty();

  @override
  Future<bool> isAccountActivated() async => true;
}

// Keeps notes in memory so the test doesn't need Supabase.
class InMemoryNotesRepository extends Fake implements NotesRepository {
  final notes = <String, Note>{};
  var _nextId = 0;
  var _clock = DateTime.utc(2026, 11, 1);

  DateTime _tick() => _clock = _clock.add(const Duration(minutes: 1));

  Note _copy(
    Note old, {
    String? title,
    String? content,
    bool? isPinned,
    DateTime? pinnedAt,
    bool clearPinnedAt = false,
  }) {
    return Note(
      id: old.id,
      ownerId: old.ownerId,
      title: title ?? old.title,
      content: content ?? old.content,
      isPinned: isPinned ?? old.isPinned,
      pinnedAt: clearPinnedAt ? null : (pinnedAt ?? old.pinnedAt),
      isLocked: old.isLocked,
      version: old.version + 1,
      createdAt: old.createdAt,
      updatedAt: _tick(),
    );
  }

  @override
  Future<List<Note>> fetchNotes() async => sortNotes(notes.values);

  @override
  Future<Note> fetchNote(String id) async => notes[id]!;

  @override
  Future<Note> createNote({
    String? id,
    required String title,
    String content = '',
  }) async {
    final now = _tick();
    final note = Note(
      id: id ?? 'note-${_nextId++}',
      ownerId: 'user-1',
      title: title,
      content: content,
      isPinned: false,
      pinnedAt: null,
      isLocked: false,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    notes[note.id] = note;
    return note;
  }

  @override
  Future<Note> updateNote(String id, {String? title, String? content}) async {
    final updated = _copy(notes[id]!, title: title, content: content);
    notes[id] = updated;
    return updated;
  }

  @override
  Future<Note> setPinned(String id, {required bool pinned}) async {
    final updated = _copy(
      notes[id]!,
      isPinned: pinned,
      pinnedAt: pinned ? _tick() : null,
      clearPinnedAt: !pinned,
    );
    notes[id] = updated;
    return updated;
  }

  @override
  Future<void> deleteNote(String id) async => notes.remove(id);
}


Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $finder');
}

Finder textFieldWithHint(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
// Fake Supabase setup. Notes come from the in-memory repository, and
// other calls (labels, attachments, realtime) just fail without breaking the test.
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-key',
    );
  });

  testWidgets('create a note, see it on Home, then pin it', (tester) async {
    final repository = InMemoryNotesRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          notesRepositoryProvider.overrideWithValue(repository),
          notesLocalStoreProvider.overrideWith((ref) async => null),
          accountActivatedProvider.overrideWith((ref) async => true),
          mySharedNoteIdsProvider.overrideWith((ref) async => <String>{}),
        ],
        child: const NoteApp(),
      ),
    );

    // 1.  Start logged in with no notes yet.
    await pumpUntilFound(tester, find.text('No notes yet'));

    // 2. Create a note.
    await tester.tap(find.text('New note'));
    await pumpUntilFound(tester, textFieldWithHint('Title'));
    await tester.enterText(textFieldWithHint('Title'), 'Groceries');
    await tester.enterText(
      textFieldWithHint('Start typing your note...'),
      'Milk and eggs',
    );

    // 3. Going back saves it, and it shows up on Home.
    await tester.tap(find.byTooltip('Back'));
    await pumpUntilFound(tester, find.text('Groceries'));
    expect(find.text('Milk and eggs'), findsOneWidget);
    expect(repository.notes, hasLength(1));
    expect(repository.notes.values.single.content, 'Milk and eggs');

    // 4.  Open the note again and pin it.
    await tester.tap(find.text('Groceries'));
    await pumpUntilFound(tester, find.byTooltip('Pin note'));
    await tester.tap(find.byTooltip('Pin note'));
    await pumpUntilFound(tester, find.byTooltip('Unpin note'));

    // 5. Back on Home, the card has the pin icon..
    await tester.tap(find.byTooltip('Back'));
    await pumpUntilFound(tester, find.byTooltip('Pinned'));
    expect(repository.notes.values.single.isPinned, isTrue);
  });
}