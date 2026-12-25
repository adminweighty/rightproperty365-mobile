import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';
import 'package:rightproperty365/features/onboarding/onboarding.dart';
import 'package:rightproperty365/features/onboarding/onboarding_screens.dart';

import 'support.dart';
import 'tradesmen_test.dart' show pickInSheet, sent;
import 'work_test.dart' show bodyOf, failure, serve, settle;

final requirements = {
  'roles': [
    {
      'role': 'SERVICE_PROVIDER',
      'label': 'Service Provider',
      'outcome': 'ORGANISATION',
      'fields': [
        {'name': 'business_name', 'required': true},
        {'name': 'country', 'required': true},
        {'name': 'city', 'required': true},
        {'name': 'city_name', 'required': false},
        {'name': 'trade', 'required': true},
        {'name': 'services', 'required': false},
        {'name': 'contact_phone', 'required': true},
      ],
      'documents': [
        {
          'code': 'PROOF_OF_IDENTITY',
          'label': 'Proof of identity',
          'description': 'National ID, passport or driver\'s licence.',
          'required': true,
        },
        {
          'code': 'LOGO',
          'label': 'Logo',
          'description': 'Shown publicly.',
          'required': false,
        },
      ],
    },
    {
      'role': 'AGENT',
      'label': 'Independent Agent',
      'outcome': 'AGENCY_MEMBER',
      'fields': [
        {'name': 'agency_slug', 'required': true},
        {'name': 'contact_phone', 'required': true},
      ],
      'documents': <Object>[],
    },
  ],
};

final reference = {
  'sets': {
    'cities': [
      {'code': 'harare', 'label': 'Harare', 'market_code': 'ZW'},
      {'code': 'bulawayo', 'label': 'Bulawayo', 'market_code': 'ZW'},
    ],
    'service_trades': [
      {'code': 'plumbing', 'label': 'Plumbing'},
      {'code': 'electrical', 'label': 'Electrical'},
    ],
  },
};

final countries = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe'},
    {'code': 'KE', 'name': 'Kenya'},
  ],
};

Map<String, Object?> application({
  String role = 'SERVICE_PROVIDER',
  String label = 'Service Provider',
  String status = 'DRAFT',
  Map<String, Object?> details = const {},
  List<Object?> documents = const [],
  List<String> missingFields = const [],
  List<String> missingDocuments = const [],
  bool canSubmit = false,
  bool canEdit = true,
  bool canReapply = false,
  String? reason,
}) => {
  'id': 'app-$role',
  'role': role,
  'role_label': label,
  'status': status,
  'status_label': null,
  'details': {
    'business_name': null,
    'country': null,
    'city': null,
    'city_name': null,
    'trade': null,
    'services': <String>[],
    'contact_phone': null,
    'agency_slug': null,
    ...details,
  },
  'documents': documents,
  'missing': {'fields': missingFields, 'documents': missingDocuments},
  'can_submit': canSubmit,
  'can_edit': canEdit,
  'can_reapply': canReapply,
  'decision': {'reason': reason, 'decided_at': null},
  'profile': null,
  'submitted_at': null,
  'updated_at': '2026-12-20T08:00:00Z',
};

const idDocument = {
  'id': 'doc-1',
  'type': {'code': 'PROOF_OF_IDENTITY', 'label': 'Proof of identity'},
  'file_name': 'id.pdf',
  'content_type': 'application/pdf',
  'size_bytes': 204800,
  'uploaded_at': '2026-12-20T08:00:00Z',
};

Map<String, Object Function(http.Request)> lists() => {
  'GET /v1/onboarding/requirements': (_) => requirements,
  'GET /v1/reference': (_) => reference,
  'GET /v1/countries': (_) => countries,
  'GET /v1/directory/agencies': (_) => {
    'profiles': [
      {'slug': 'sample-estates', 'name': 'Sample Estates', 'verified': true},
      {'slug': 'new-agency', 'name': 'New Agency', 'verified': false},
    ],
  },
};

void main() {
  test('values are sent as the API expects them', () {
    expect(fieldValue('services', ' Geysers, drains ,, '), [
      'Geysers',
      'drains',
    ]);
    expect(fieldValue('contact_phone', '+263 77 123-4567'), '+263771234567');
    expect(fieldValue('business_name', '   '), isNull);
    expect(fieldSpec('vat_number').label, 'Vat number');
    expect(roleSlug('SERVICE_PROVIDER'), 'service-provider');
    expect(roleOfSlug('service-provider'), 'SERVICE_PROVIDER');
  });

  testWidgets('the hub lists each application, what is missing and why', (
    tester,
  ) async {
    final test = TestServices();
    serve(test, {
      ...lists(),
      'GET /v1/me/onboarding': (_) => {
        'applications': [
          application(
            missingFields: ['business_name', 'trade'],
            missingDocuments: ['PROOF_OF_IDENTITY'],
          ),
          application(
            role: 'AGENT',
            label: 'Independent Agent',
            status: 'CHANGES_REQUESTED',
            details: {'agency_slug': 'sample-estates'},
            reason: 'The certificate has expired.',
          ),
          application(
            role: 'LANDLORD',
            label: 'Landlord',
            status: 'SUBMITTED',
            canEdit: false,
            details: {'contact_phone': '+2637'},
          ),
        ],
      },
    });
    await pumpInApp(tester, test, const VerificationScreen());
    await settle(tester);
    expect(find.text('Pending Verification'), findsOneWidget);
    expect(
      find.text('Details still needed: business name and trade.'),
      findsOneWidget,
    );
    expect(
      find.text('Documents still needed: proof of identity.'),
      findsOneWidget,
    );
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Changes Requested'), findsOneWidget);
    expect(
      find.text('Our team asked: The certificate has expired.'),
      findsOneWidget,
    );
    expect(find.text('Fix and resubmit'), findsOneWidget);
    expect(find.text('Under Review'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
  });

  testWidgets('says so when no role needs verification', (tester) async {
    final test = TestServices();
    serve(test, {
      ...lists(),
      'GET /v1/me/onboarding': (_) => {'applications': <Object>[]},
    });
    await pumpInApp(tester, test, const VerificationScreen());
    await settle(tester);
    expect(find.byKey(const Key('verification-none')), findsOneWidget);
  });

  testWidgets('the form asks what the role needs, with the city by country', (
    tester,
  ) async {
    final test = TestServices();
    Map<String, Object?> saved = application();
    serve(test, {
      ...lists(),
      'GET /v1/me/onboarding': (_) => {
        'applications': [saved],
      },
      'PUT /v1/me/onboarding/SERVICE_PROVIDER': (r) {
        final body = bodyOf(r);
        if (body['business_name'] == null) {
          return failure(
            400,
            'VALIDATION_FAILED',
            fields: {'details.business_name': 'is required'},
          );
        }
        saved = application(details: body);
        return {'application': saved};
      },
    });
    await pumpInApp(
      tester,
      test,
      const VerificationFormScreen(role: 'SERVICE_PROVIDER'),
      size: const Size(390, 3600),
    );
    await settle(tester);
    expect(find.text('Service Provider'), findsOneWidget);
    // No city until a country is chosen.
    expect(
      find.text('Choose the country first; the city comes next.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('verification-city_name')), findsNothing);
    expect(find.text('City or town'), findsNothing);

    await tester.tap(find.text('Country'));
    await settle(tester);
    await pickInSheet(tester, 'Kenya');
    // Kenya has no reference cities: the name is typed.
    expect(find.byKey(const Key('verification-city_name')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('verification-city_name')),
      'Nairobi',
    );

    await tester.tap(find.text('Country'));
    await settle(tester);
    await pickInSheet(tester, 'Zimbabwe');
    expect(find.byKey(const Key('verification-city_name')), findsNothing);
    await tester.tap(find.text('City or town'));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Harare'),
      ),
      findsOneWidget,
    );
    await pickInSheet(tester, 'Bulawayo');
    await tester.tap(find.text('Trade'));
    await settle(tester);
    await pickInSheet(tester, 'Plumbing');
    await tester.enterText(
      find.byKey(const Key('verification-services')),
      'Geysers, Drains',
    );
    await tester.enterText(
      find.byKey(const Key('verification-contact_phone')),
      '+263 77 123 4567',
    );

    // The API's field error lands on the field.
    await tester.tap(find.byKey(const Key('verification-save')));
    await settle(tester);
    expect(find.text('is required'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('verification-business_name')),
      'Moyo Plumbing',
    );
    await tester.tap(find.byKey(const Key('verification-save')));
    await settle(tester);
    expect(
      bodyOf(sent(test, 'PUT', '/v1/me/onboarding/SERVICE_PROVIDER').last),
      {
        'business_name': 'Moyo Plumbing',
        'country': 'ZW',
        'city': 'bulawayo',
        'city_name': null,
        'trade': 'plumbing',
        'services': ['Geysers', 'Drains'],
        'contact_phone': '+263771234567',
      },
    );
    expect(find.text('Saved.'), findsOneWidget);
    // The private number says who sees it.
    expect(find.textContaining('never shown publicly'), findsOneWidget);
  });

  testWidgets('documents: upload with its kind, save a copy, remove', (
    tester,
  ) async {
    final test = TestServices();
    var documents = <Object?>[];
    serve(test, {
      ...lists(),
      'GET /v1/me/onboarding': (_) => {
        'applications': [application(documents: documents)],
      },
      'POST /v1/me/onboarding/SERVICE_PROVIDER/documents': (_) {
        documents = [idDocument];
        return jsonResponse(201, {'document': idDocument});
      },
      'GET /v1/me/onboarding/SERVICE_PROVIDER/documents/doc-1/file': (_) =>
          http.Response.bytes([37, 80, 68, 70], 200),
      'DELETE /v1/me/onboarding/SERVICE_PROVIDER/documents/doc-1': (_) {
        documents = [];
        return http.Response('', 204);
      },
    });
    await pumpInApp(
      tester,
      test,
      const VerificationFormScreen(role: 'SERVICE_PROVIDER'),
      size: const Size(390, 3600),
    );
    await settle(tester);
    expect(find.text('Needed'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);

    // A wrong kind of file is refused on the phone.
    test.pickedFile = (bytes: [1, 2, 3], name: 'id.docx');
    await tester.tap(
      find.byKey(const Key('document-choose-PROOF_OF_IDENTITY')),
    );
    await settle(tester);
    expect(find.text('Choose a PDF, or a JPEG or PNG photo.'), findsOneWidget);
    expect(
      sent(test, 'POST', '/v1/me/onboarding/SERVICE_PROVIDER/documents'),
      isEmpty,
    );

    test.pickedFile = (bytes: [37, 80, 68, 70], name: 'id.pdf');
    await tester.tap(
      find.byKey(const Key('document-choose-PROOF_OF_IDENTITY')),
    );
    await settle(tester);
    final upload = sent(
      test,
      'POST',
      '/v1/me/onboarding/SERVICE_PROVIDER/documents',
    ).single;
    final sentBody = latin1.decode(upload.bodyBytes);
    expect(sentBody, contains('name="type"'));
    expect(sentBody, contains('PROOF_OF_IDENTITY'));
    expect(sentBody, contains('filename="id.pdf"'));
    expect(find.text('id.pdf · 200 KB'), findsOneWidget);
    expect(find.text('Added'), findsOneWidget);
    expect(find.text('Proof of identity added.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('document-save-PROOF_OF_IDENTITY')));
    await settle(tester);
    expect(test.savedFiles.single.name, 'id.pdf');
    expect(test.savedFiles.single.mimeType, 'application/pdf');

    await tester.tap(
      find.byKey(const Key('document-remove-PROOF_OF_IDENTITY')),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('document-remove-confirm')));
    await settle(tester);
    expect(
      find.byKey(const Key('document-file-PROOF_OF_IDENTITY')),
      findsNothing,
    );
    expect(find.text('Needed'), findsOneWidget);
  });

  testWidgets(
    'submits after saving and shows what is missing where it belongs',
    (tester) async {
      final test = TestServices();
      var complete = false;
      serve(test, {
        ...lists(),
        'GET /v1/me/onboarding': (_) => {
          'applications': [
            application(
              details: {'business_name': 'Moyo Plumbing', 'country': 'ZW'},
            ),
          ],
        },
        'PUT /v1/me/onboarding/SERVICE_PROVIDER': (r) => {
          'application': application(details: bodyOf(r)),
        },
        'POST /v1/me/onboarding/SERVICE_PROVIDER/submit': (_) => complete
            ? {
                'application': application(
                  status: 'SUBMITTED',
                  canEdit: false,
                  details: {'business_name': 'Moyo Plumbing', 'country': 'ZW'},
                ),
              }
            : failure(
                422,
                'VALIDATION_FAILED',
                fields: {
                  'details.trade': 'Choose your trade.',
                  'documents.PROOF_OF_IDENTITY': 'Add your proof of identity.',
                },
              ),
      });
      await pumpInApp(
        tester,
        test,
        const VerificationFormScreen(role: 'SERVICE_PROVIDER'),
        size: const Size(390, 3600),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('verification-submit')));
      await settle(tester);
      expect(
        sent(test, 'PUT', '/v1/me/onboarding/SERVICE_PROVIDER'),
        hasLength(1),
      );
      expect(find.text('Choose your trade.'), findsOneWidget);
      expect(
        find.byKey(const Key('document-error-PROOF_OF_IDENTITY')),
        findsOneWidget,
      );

      complete = true;
      await tester.tap(find.byKey(const Key('verification-submit')));
      await settle(tester);
      expect(find.textContaining('Submitted.'), findsOneWidget);
      expect(find.text('Under Review'), findsOneWidget);
      // Read-only while it is checked.
      expect(find.byKey(const Key('verification-read-only')), findsOneWidget);
      expect(find.byKey(const Key('verification-submit')), findsNothing);
      expect(find.byKey(const Key('verification-save')), findsNothing);
    },
  );

  testWidgets(
    'an agency member picks a verified agency only; fits at 200% text',
    (tester) async {
      final test = TestServices();
      serve(test, {
        ...lists(),
        'GET /v1/me/onboarding': (_) => {
          'applications': [
            application(
              role: 'AGENT',
              label: 'Independent Agent',
              status: 'REJECTED',
              canEdit: false,
              canReapply: true,
              reason: 'Wrong agency.',
            ),
          ],
        },
      });
      await pumpInApp(
        tester,
        test,
        const VerificationFormScreen(role: 'AGENT'),
        textScale: 2,
        size: const Size(360, 4200),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Not approved: Wrong agency.'), findsOneWidget);
      await tester.tap(find.text('Agency you work for'));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Sample Estates'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('New Agency'),
        ),
        findsNothing,
      );
    },
  );

  test("the website's onboarding links open the app's pages", () async {
    final test = TestServices();
    Future<String?> to(String link) async =>
        switch (await resolveNotificationLink(link, test.services)) {
          InApp(:final location) => location,
          _ => null,
        };
    expect(await to('/onboarding'), Routes.verification);
    expect(
      await to('/onboarding/service-provider'),
      '/verification/service-provider',
    );
  });
}
