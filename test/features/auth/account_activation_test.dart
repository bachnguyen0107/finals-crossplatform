import 'package:finals/features/auth/application/auth_providers.dart';
import 'package:finals/features/auth/data/auth_repository.dart';
import 'package:finals/features/auth/presentation/activate_account_screen.dart';
import 'package:finals/features/auth/presentation/activation_code_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthRepository extends Fake implements AuthRepository {
  FakeAuthRepository({this.fail = false});

  final bool fail;
  final calls = <String?>[];

  @override
  Future<void> activateAccount({String? tokenHash, String? code}) async {
    calls.add(tokenHash ?? code);
    if (fail) {
      throw const AuthFailure(
        'This activation code is invalid or has expired. '
        'Please request a new email.',
      );
    }
  }
}

Widget wrap(Widget child, FakeAuthRepository repository) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      accountActivatedProvider.overrideWith((ref) async => false),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('activation link: shows success', (tester) async {
    final repository = FakeAuthRepository();
    await tester.pumpWidget(
      wrap(const ActivateAccountScreen(tokenHash: 'abc'), repository),
    );
    await tester.pumpAndSettle();

    expect(repository.calls, ['abc']);
    expect(find.text('Your account is activated'), findsOneWidget);
  });

  testWidgets('activation link: invalid link shows the error', (tester) async {
    final repository = FakeAuthRepository(fail: true);
    await tester.pumpWidget(
      wrap(const ActivateAccountScreen(tokenHash: 'abc'), repository),
    );
    await tester.pumpAndSettle();

    expect(find.text('Activation failed'), findsOneWidget);
    expect(find.textContaining('invalid or has expired'), findsOneWidget);
  });

  testWidgets('activation link without a token is not sent', (tester) async {
    final repository = FakeAuthRepository();
    await tester.pumpWidget(wrap(const ActivateAccountScreen(), repository));
    await tester.pumpAndSettle();

    expect(repository.calls, isEmpty);
    expect(find.textContaining('incomplete'), findsOneWidget);
  });

  testWidgets('code dialog rejects letters without calling the server', (
    tester,
  ) async {
    final repository = FakeAuthRepository();
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showDialog<bool>(
                  context: context,
                  builder: (_) => const ActivationCodeDialog(),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
        repository,
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(repository.calls, isEmpty);
    expect(find.text('Enter the code from the activation email.'), findsOneWidget);
  });
}