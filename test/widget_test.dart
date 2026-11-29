import 'dart:typed_data';

import 'package:finals/app/app.dart';
import 'package:finals/features/auth/application/auth_providers.dart';
import 'package:finals/features/auth/data/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeAuthRepository implements AuthRepository {
  @override
  User? get currentUser => null;

  @override
  Session? get currentSession => null;

  @override
  Stream<AuthState> authStateChanges() => const Stream.empty();

  @override
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    return AuthResponse();
  }

  @override
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    return AuthResponse();
  }

  @override
  Future<void> sendPasswordResetOtp({required String email}) async {}

  @override
  Future<AuthResponse> verifyRecoveryOtp({
    required String email,
    required String token,
  }) async {
    return AuthResponse();
  }

  @override
  Future<void> completePasswordReset({required String newPassword}) async {}

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}
  @override
  Future<UserResponse> updateDisplayName(String displayName) async {
    return UserResponse.fromJson(const {});
  }

  @override
  Future<String> uploadAvatar({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    return '';
  }

  @override
  Future<void> signOut() async {}
  
  @override
  Future<void> sendActivationEmail() async {}

  @override
  Future<void> activateAccount({String? tokenHash, String? code}) async {}

  @override
  Future<bool> isAccountActivated() async => true;
}

void main() {
  testWidgets(
    'Login screen displays email, password fields and validates input',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          ],
          child: const NoteApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Login'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Email'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Password'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);

      await tester.tap(find.text('Sign In'));
      await tester.pump();

      expect(find.text('Email is required.'), findsOneWidget);
      expect(find.text('Password is required.'), findsOneWidget);
    },
  );
}
