import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/widgets/website_link.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';
import 'package:rightproperty365/features/portal/portal_nav.dart';
import 'package:rightproperty365/features/workspace/workspace.dart';

import 'portal_test.dart' show dashboardJson, organisationJson;
import 'support.dart';
import 'work_test.dart' show serve, settle;

void main() {
  group('what only the website does (FR-043)', () {
    test('the portal menu names it, for the people it concerns', () {
      final owner = portalGroups(
        Workspace.fromJson(dashboardJson()),
        testUser,
      ).last;
      expect(owner.label, websiteGroupLabel);
      expect(owner.pages, isNotEmpty);
      expect(owner.pages.every((p) => p.external), isTrue);
      expect(
        owner.pages.map((p) => p.id),
        containsAll(['web-funnel', 'web-pipeline', 'web-books-reports']),
      );
      // Nothing is offered to someone with no work here.
      expect(
        portalGroups(
          Workspace.fromJson(const {}),
          testUser,
        ).where((g) => g.label == websiteGroupLabel),
        isEmpty,
      );
      // No page of the app is marked as the website's.
      for (final g in portalGroups(
        Workspace.fromJson(dashboardJson()),
        testUser,
      )) {
        if (g.label == websiteGroupLabel) continue;
        expect(g.pages.any((p) => p.external), isFalse, reason: g.label);
      }
    });

    testWidgets('each of its pages opens the website', (tester) async {
      final test = TestServices();
      final pages = portalGroups(
        Workspace.fromJson(dashboardJson()),
        testUser,
      ).last.pages;
      await pumpInApp(
        tester,
        test,
        Scaffold(
          body: Builder(
            builder: (context) => ListView(
              children: [
                for (final p in pages)
                  ListTile(
                    key: Key(p.id),
                    title: Text(p.label),
                    onTap: () => p.open(context),
                  ),
              ],
            ),
          ),
        ),
      );
      for (final p in pages) {
        await tester.tap(find.byKey(Key(p.id)));
        await settle(tester);
      }
      expect(test.opened.length, pages.length);
      for (final url in test.opened) {
        expect(url.host, 'rightproperty365.com');
        expect(url.path, startsWith('/agent/'));
      }
      expect(test.opened.first.path, '/agent/requests/funnel');
    });

    testWidgets('a website link says where it goes and opens it', (
      tester,
    ) async {
      final test = TestServices();
      await pumpInApp(
        tester,
        test,
        const Scaffold(
          body: WebsiteLink('Open the books on the website', '/agent/books'),
        ),
        textScale: 2,
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
      // A finger-sized target.
      expect(
        tester.getSize(find.byType(TextButton)).height,
        greaterThanOrEqualTo(48),
      );
      await tester.tap(find.text('Open the books on the website'));
      await settle(tester);
      expect(
        test.opened.single.toString(),
        'https://rightproperty365.com/agent/books',
      );
    });

    test('a link to the team opens the team in the app', () async {
      final test = TestServices();
      serve(test, {'GET /v1/me/dashboard': (_) => dashboardJson()});
      await test.auth.signIn('tendai@example.test', 'pw');
      final target = await resolveNotificationLink(
        '/agent/team',
        test.services,
      );
      expect((target as InApp).location, Routes.team('org-1'));

      final agent = TestServices();
      serve(agent, {
        'GET /v1/me/dashboard': (_) => {
          'organisations': [organisationJson(role: 'AGENT')],
        },
      });
      await agent.auth.signIn('tendai@example.test', 'pw');
      expect(
        await resolveNotificationLink('/agent/team', agent.services),
        isA<OnWebsite>(),
      );
    });
  });
}
