import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'admin_test.dart' show adminUser, sessionJson;
import 'support.dart';
import 'work_test.dart' show serve, settle;

/// Services with an administrator signed in (holding [roles]) and the API
/// answering [routes] (`'GET /v1/admin/users'` → answer).
Future<TestServices> adminSignedIn(
  Map<String, Object Function(http.Request request)> routes, {
  List<String> roles = const ['SUPER_ADMIN'],
}) async {
  final test = TestServices();
  serve(test, {
    'POST /v1/admin/auth/login/verify': (_) => {
      ...sessionJson(),
      'user': adminUser(roles: roles),
    },
    ...routes,
  });
  await test.auth.adminVerifyCode('ch-1', '123456');
  return test;
}

/// Pumps [screen] as an administrator page and lets it load.
Future<void> pumpAdmin(
  WidgetTester tester,
  TestServices test,
  Widget screen, {
  double textScale = 1,
  Size size = const Size(390, 2600),
}) async {
  await pumpInApp(tester, test, screen, textScale: textScale, size: size);
  await settle(tester);
}

/// Scrolls [finder] into view and taps it.
Future<void> tapShown(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await settle(tester);
}

/// The requests sent to [path] with [method].
List<http.Request> sent(TestServices test, String method, String path) => [
  for (final r in test.workRequests)
    if (r.method == method && r.url.path == path) r,
];

/// Closes the top page, whether or not it has a back button.
Future<void> goBack(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).last).pop();
  await settle(tester);
}
