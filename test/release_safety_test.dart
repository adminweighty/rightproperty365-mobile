import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/config_problem_app.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/core/api/offline.dart';
import 'package:rightproperty365/core/config.dart';
import 'package:rightproperty365/features/legal/privacy_notice.dart';

import 'api_routes.dart';

void main() {
  group('a release build', () {
    test('refuses the emulator default and other local or plain addresses', () {
      String? problem(String url) =>
          AppConfig.releaseProblemFor(url, release: true);
      expect(problem(AppConfig.developmentApiBaseUrl), contains('not set'));
      expect(problem('http://10.0.2.2:8080'), contains('not set'));
      expect(problem('https://localhost:8443'), contains('not set'));
      expect(problem('http://127.0.0.1:8080'), contains('not set'));
      expect(problem(''), contains('not set'));
      expect(problem('not a url'), contains('not set'));
      expect(problem('http://api.rightproperty365.com'), contains('https'));
      expect(problem('https://api.rightproperty365.com'), isNull);
      expect(problem('https://staging-api.rightproperty365.com'), isNull);
    });

    test('a debug or profile build starts with any address', () {
      expect(
        AppConfig.releaseProblemFor(
          AppConfig.developmentApiBaseUrl,
          release: false,
        ),
        isNull,
      );
      // The tests themselves are not a release build.
      expect(AppConfig.releaseProblem, isNull);
    });

    testWidgets('shows a clear error screen instead of the app', (
      tester,
    ) async {
      await tester.pumpWidget(
        ConfigProblemApp(
          problem: AppConfig.releaseProblemFor(
            AppConfig.developmentApiBaseUrl,
            release: true,
          )!,
        ),
      );
      expect(find.text('This version of the app cannot start'), findsOneWidget);
      expect(find.byKey(const Key('config-problem')), findsOneWidget);
      expect(find.textContaining('API_BASE_URL is not set'), findsOneWidget);
      // The address itself is not shown.
      expect(find.textContaining('10.0.2.2'), findsNothing);
    });

    testWidgets('the error screen fits at 200% text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: ConfigProblemApp(problem: 'API_BASE_URL is not set.'),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the privacy notice version', () {
    setUp(PrivacyNotice.reset);
    tearDown(PrivacyNotice.reset);

    test('is the one the API publishes', () async {
      expect(PrivacyNotice.version, AppConfig.privacyNoticeFallback);
      final (:api, :requests) = routedApi({
        'GET /v1/legal/privacy': (_) => {
          'document': {'kind': 'PRIVACY', 'version': '2026-11-14'},
        },
      });
      await PrivacyNotice.refresh(api);
      expect(PrivacyNotice.version, '2026-11-14');
      expect(requests.single.url.path, '/v1/legal/privacy');
      expect(keptOffline('/v1/legal/privacy'), isTrue);
      // Other legal pages are not kept by this rule.
      expect(keptOffline('/v1/legal/terms'), isFalse);
    });

    test('stays as it was when the API fails or answers oddly', () async {
      for (final ApiClient api in [
        routedApi({}).api,
        routedApi({'GET /v1/legal/privacy': (_) => apiError(500, 'BOOM')}).api,
        routedApi({
          'GET /v1/legal/privacy': (_) => {'document': <String, Object>{}},
        }).api,
        routedApi({
          'GET /v1/legal/privacy': (_) => {
            'document': {'version': 'x' * 33},
          },
        }).api,
        routedApi({
          'GET /v1/legal/privacy': (_) => {
            'document': {'version': '  '},
          },
        }).api,
      ]) {
        await PrivacyNotice.refresh(api);
        expect(PrivacyNotice.version, AppConfig.privacyNoticeFallback);
      }
    });
  });
}
