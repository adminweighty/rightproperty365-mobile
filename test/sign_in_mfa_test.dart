import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/admin/admin_auth.dart';
import 'package:rightproperty365/features/auth/data/auth_models.dart';
import 'package:rightproperty365/features/auth/data/auth_repository.dart';
import 'package:rightproperty365/features/auth/presentation/sign_in_screen.dart';

import 'sign_in_test.dart' show expired, failure, sessionJson, toCodeStep;
import 'support.dart';

const locked = ApiFailure(
  status: 429,
  code: 'SIGN_IN_LOCKED',
  message:
      'Too many wrong passwords. Sign-in for this address is locked for 14 '
      'more minutes.',
);

Future<TestServices> toMfaStep(WidgetTester tester) async {
  final test = await toCodeStep(tester);
  test.authRepository.requireMfa = true;
  await tester.enterText(find.byKey(const Key('sign-in-code')), '123456');
  await tester.pumpAndSettle();
  return test;
}

void main() {
  group('a locked address (API 0.71.0)', () {
    test('the API\'s own message is kept, for both sign-ins', () async {
      final (:api, requests: _) = mockApi(
        (_) async =>
            failure(429, 'SIGN_IN_LOCKED', headers: {'retry-after': '840'}),
      );
      await expectLater(
        ApiAuthRepository(api).login('a@example.test', 'pw'),
        throwsA(
          isA<ApiFailure>()
              .having((f) => f.code, 'code', 'SIGN_IN_LOCKED')
              .having((f) => f.message, 'message', 'raw'),
        ),
      );
      await expectLater(
        ApiAdminAuthRepository(api).login('a@example.test', 'pw'),
        throwsA(isA<ApiFailure>().having((f) => f.message, 'message', 'raw')),
      );
      // Any other 429 keeps the plain "wait a minute".
      final (api: busy, requests: _) = mockApi(
        (_) async => failure(429, 'RATE_LIMITED'),
      );
      await expectLater(
        ApiAuthRepository(busy).login('a@example.test', 'pw'),
        throwsA(
          isA<ApiFailure>().having(
            (f) => f.message,
            'message',
            contains('wait a minute'),
          ),
        ),
      );
    });

    testWidgets('says how long, and offers the password reset', (tester) async {
      final test = TestServices();
      test.authRepository.loginFailure = locked;
      await pumpInApp(tester, test, const SignInScreen());
      await tester.enterText(
        find.byKey(const Key('sign-in-email')),
        'casey@example.test',
      );
      await tester.enterText(find.byKey(const Key('sign-in-password')), 'x');
      await tester.tap(find.byKey(const Key('sign-in-submit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('locked for 14 more minutes'), findsOneWidget);
      expect(find.textContaining('do not match'), findsNothing);
      expect(find.byKey(const Key('sign-in-locked-reset')), findsOneWidget);
      expect(test.auth.signedIn, isFalse);
    });
  });

  group('two-step sign-in (API 0.79.0)', () {
    test('the emailed code can lead to the authenticator step', () async {
      final (:api, :requests) = mockApi(
        (r) async => r.url.path.endsWith('/verify')
            ? jsonResponse(200, {
                'status': 'MFA_REQUIRED',
                'challenge_id': 'mfa-9',
                'methods': ['totp', 'recovery_code'],
                'expires_at': '2026-12-25T10:10:00Z',
                'code_length': 6,
              })
            : jsonResponse(200, sessionJson),
      );
      final repo = ApiAuthRepository(api);
      await expectLater(
        repo.verifySignInCode('ch-1', '123456'),
        throwsA(
          isA<SecondFactorRequired>()
              .having((s) => s.challengeId, 'challenge', 'mfa-9')
              .having((s) => s.recoveryCodes, 'recovery', isTrue),
        ),
      );
      final session = await repo.verifySignInMfa('mfa-9', code: ' 654321 ');
      expect(session.token, 'token-xyz');
      expect(requests.last.url.path, '/v1/auth/login/mfa');
      expect(jsonDecode(requests.last.body), {
        'challenge_id': 'mfa-9',
        'code': '654321',
      });
      await repo.verifySignInMfa('mfa-9', recoveryCode: 'abcd-efgh');
      expect(jsonDecode(requests.last.body), {
        'challenge_id': 'mfa-9',
        'recovery_code': 'abcd-efgh',
      });
    });

    testWidgets('the authenticator code signs in', (tester) async {
      final test = await toMfaStep(tester);
      expect(test.auth.signedIn, isFalse);
      expect(find.text('Confirm it is you'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('sign-in-mfa-code')),
        '654321',
      );
      await tester.pumpAndSettle();
      expect(test.authRepository.mfaAnswer, (
        code: '654321',
        recoveryCode: null,
      ));
      expect(test.auth.signedIn, isTrue);
    });

    testWidgets('a wrong code is said under the boxes; a recovery code works', (
      tester,
    ) async {
      final test = await toMfaStep(tester);
      test.authRepository.mfaFailure = const ApiFailure(
        status: 400,
        code: 'VALIDATION_FAILED',
        message: 'Some fields need your attention.',
        fields: {'code': 'That code is not right.'},
      );
      await tester.enterText(
        find.byKey(const Key('sign-in-mfa-code')),
        '000000',
      );
      await tester.pumpAndSettle();
      expect(find.text('That code is not right.'), findsOneWidget);
      expect(test.auth.signedIn, isFalse);

      test.authRepository.mfaFailure = null;
      await tester.tap(find.byKey(const Key('sign-in-use-recovery')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('sign-in-recovery')),
        'abcd-efgh',
      );
      await tester.tap(find.byKey(const Key('sign-in-mfa-submit')));
      await tester.pumpAndSettle();
      expect(test.authRepository.mfaAnswer, (
        code: null,
        recoveryCode: 'abcd-efgh',
      ));
      expect(test.auth.signedIn, isTrue);
    });

    testWidgets('too many wrong answers start the sign-in again', (
      tester,
    ) async {
      final test = await toMfaStep(tester);
      test.authRepository.mfaFailure = expired;
      await tester.enterText(
        find.byKey(const Key('sign-in-mfa-code')),
        '000000',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign-in-password')), findsOneWidget);
      expect(find.textContaining('Sign in again'), findsOneWidget);
    });

    testWidgets('holds at 200% text on a small phone', (tester) async {
      final test = TestServices();
      test.authRepository
        ..requireCode = true
        ..requireMfa = true;
      await pumpInApp(
        tester,
        test,
        const SignInScreen(),
        textScale: 2,
        size: const Size(320, 3000),
      );
      await tester.enterText(
        find.byKey(const Key('sign-in-email')),
        'casey@example.test',
      );
      await tester.enterText(find.byKey(const Key('sign-in-password')), 'pw');
      await tester.tap(find.byKey(const Key('sign-in-submit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('sign-in-code')), '123456');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final key in ['sign-in-mfa-submit', 'sign-in-use-recovery']) {
        expect(
          tester.getSize(find.byKey(Key(key))).height,
          greaterThanOrEqualTo(48),
        );
      }
    });
  });
}
