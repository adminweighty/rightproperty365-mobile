import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/leases/org_lease_templates_screen.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';

import 'support.dart';
import 'tradesmen_test.dart' show pickInSheet, sent;
import 'work_test.dart' show bodyOf, serve, settle;

const _base = '/v1/me/organisations/org-1/lease-templates';

Map<String, Object?> template(
  String id,
  String name, {
  String status = 'DRAFT',
  bool canEdit = true,
  String source = 'ORGANISATION',
}) => {
  'id': id,
  'family_id': 'fam-$id',
  'version': 1,
  'market_code': 'ZW',
  'organisation_id': source == 'SAMPLE' ? null : 'org-1',
  'source': source,
  'can_edit': canEdit,
  'name': name,
  'lease_kind': 'RESIDENTIAL',
  'description': null,
  'sections': [
    {'heading': 'Parties', 'text': 'Between {{landlord_name}} and the tenant.'},
  ],
  'optional_clauses': <Object>[],
  'status': status,
  'legal_review': null,
  'created_by_name': 'Tendai Ncube',
  'created_at': '2026-12-20T08:00:00Z',
  'updated_at': '2026-12-21T08:00:00Z',
};

const variables = [
  {'name': 'landlord_name', 'label': 'Landlord name', 'example': 'T. Ncube'},
];

Map<String, Object?> dashboard(String role) => {
  'organisations': [
    {
      'id': 'org-1',
      'name': 'Sample Estates',
      'kind': 'AGENCY',
      'market_code': 'ZW',
      'role': role,
      'role_label': role == 'AGENT' ? 'Agent' : 'Agency Manager',
      'can_manage_listings': true,
      'can_create_leases': true,
    },
  ],
  'direct_owner': false,
  'capabilities': <String, Object>{},
  'counters': <Object>[],
};

void main() {
  setUp(forgetAdminCountries);

  testWidgets('a manager copies a sample and publishes it', (tester) async {
    final test = TestServices();
    var status = 'DRAFT';
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard('MANAGER'),
      'GET $_base': (_) => {
        'items': [template('t1', 'House lease', status: 'APPROVED')],
        'variables': variables,
      },
      'GET /v1/me/lease-templates': (_) => {
        'items': [template('s1', 'Sample residential lease', source: 'SAMPLE')],
      },
      'POST $_base': (_) =>
          jsonResponse(201, {'template': template('t9', 'Copy of sample')}),
      'GET $_base/t9': (_) => {
        'template': template('t9', 'Copy of sample', status: status),
        'variables': variables,
      },
      'GET $_base/t9/events': (_) => {
        'items': [
          {
            'id': 'e1',
            'action': 'CREATED',
            'actor_name': 'Tendai Ncube',
            'at': '2026-12-25T08:00:00Z',
          },
        ],
      },
      'POST $_base/t9/publish': (_) {
        status = 'APPROVED';
        return {'template': template('t9', 'Copy of sample', status: status)};
      },
    });
    await pumpInApp(
      tester,
      test,
      const OrganisationLeaseTemplatesScreen(),
      size: const Size(390, 4000),
    );
    await settle(tester);
    // The organisation's own, in its own words: published, not approved.
    expect(find.text('House lease'), findsOneWidget);
    expect(find.text('Published'), findsWidgets);
    expect(find.text('Approved'), findsNothing);
    expect(find.textContaining('legal review'), findsNothing);
    expect(find.text('New template'), findsOneWidget);

    await tester.tap(find.byKey(const Key('template-copy')));
    await settle(tester);
    expect(
      sent(test, 'GET', '/v1/me/lease-templates').single.url.queryParameters,
      {'organisation_id': 'org-1'},
    );
    await pickInSheet(tester, 'Sample residential lease');
    expect(bodyOf(sent(test, 'POST', _base).single), {
      'copy_from_template_id': 's1',
    });
    // The copy opens as a draft of the organisation's.
    expect(find.text('Copy of sample'), findsWidgets);
    expect(find.text('Lease template'), findsOneWidget);
    expect(find.byKey(const Key('template-save')), findsOneWidget);

    await tester.tap(find.byKey(const Key('template-approve')));
    await settle(tester);
    expect(find.text('Publish this template?'), findsOneWidget);
    expect(find.textContaining('Nobody reviews the wording'), findsOneWidget);
    // No legal review is asked of an organisation.
    expect(find.byKey(const Key('approve-record')), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
    await settle(tester);
    expect(sent(test, 'POST', '$_base/t9/publish'), hasLength(1));
    expect(
      find.text('Published. It is now offered for new leases.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('template-retire')), findsOneWidget);
  });

  testWidgets('an agent reads the templates but changes nothing', (
    tester,
  ) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/me/dashboard': (_) => dashboard('AGENT'),
      'GET $_base': (_) => {
        'items': [
          template('t1', 'House lease', status: 'APPROVED', canEdit: false),
        ],
        'variables': variables,
      },
      'GET $_base/t1': (_) => {
        'template': template(
          't1',
          'House lease',
          status: 'APPROVED',
          canEdit: false,
        ),
        'variables': variables,
      },
      'GET $_base/t1/events': (_) => {'items': <Object>[]},
    });
    await pumpInApp(
      tester,
      test,
      const OrganisationLeaseTemplatesScreen(),
      size: const Size(390, 4000),
    );
    await settle(tester);
    expect(find.byKey(const Key('template-new')), findsNothing);
    expect(find.byKey(const Key('template-copy')), findsNothing);
    await tester.tap(find.byKey(const Key('template-open-t1')));
    await settle(tester);
    expect(
      find.text('You can read this template but not change it.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('The owner and managers of Sample Estates'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('template-save')), findsNothing);
    expect(find.byKey(const Key('template-retire')), findsNothing);
  });

  testWidgets('says so when there is no organisation to design for', (
    tester,
  ) async {
    final test = TestServices();
    serve(test, {
      'GET /v1/me/dashboard': (_) => {
        'organisations': <Object>[],
        'direct_owner': true,
        'capabilities': <String, Object>{},
        'counters': <Object>[],
      },
    });
    await pumpInApp(tester, test, const OrganisationLeaseTemplatesScreen());
    await settle(tester);
    expect(find.byKey(const Key('templates-none')), findsOneWidget);
  });

  test("the website's lease-template links open the app's page", () async {
    final test = TestServices();
    for (final link in [
      '/agent/lease-templates',
      '/agent/lease-templates/new',
      '/agent/lease-templates/t1',
    ]) {
      final to = await resolveNotificationLink(link, test.services);
      expect(to, isA<InApp>());
      expect((to as InApp).location, Routes.leaseTemplates);
    }
  });
}
