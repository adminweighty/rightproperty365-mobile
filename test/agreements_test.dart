import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/features/notifications/notification_links.dart';
import 'package:rightproperty365/features/signing/agreements.dart';
import 'package:rightproperty365/features/signing/agreements_screens.dart';

import 'support.dart';
import 'tradesmen_test.dart' show pickInSheet, sent;
import 'work_test.dart' show bodyOf, failure, serve, settle;

Map<String, Object?> recipient(
  String id,
  String name, {
  String role = 'SIGNER',
  int order = 1,
  String status = 'WAITING',
}) => {
  'id': id,
  'order': order,
  'role': role,
  'name': name,
  'email': '${name.split(' ').first.toLowerCase()}@example.test',
  'label': null,
  'status': status,
  'decline_reason': null,
};

Map<String, Object?> field(
  String recipientId, {
  String type = 'SIGNATURE',
  double x = 100,
  double y = 700,
}) => {
  'id': 'f-$recipientId-$type',
  'recipient_id': recipientId,
  'type': type,
  'page': 1,
  'x': x,
  'y': y,
  'w': 180,
  'h': 40,
  'required': true,
  'label': null,
  'value': null,
};

Map<String, Object?> agreement({
  String status = 'DRAFT',
  String name = 'Offer to purchase',
  bool document = false,
  List<Object?> recipients = const [],
  List<Object?> fields = const [],
  bool canSend = false,
}) => {
  'agreement': agreementJson(
    status: status,
    name: name,
    document: document,
    recipients: recipients,
    fields: fields,
    canSend: canSend,
  ),
};

Map<String, Object?> agreementJson({
  String status = 'DRAFT',
  String name = 'Offer to purchase',
  bool document = false,
  List<Object?> recipients = const [],
  List<Object?> fields = const [],
  bool canSend = false,
}) => {
  'id': 'a1',
  'reference': 'AG-7K3M9QXD',
  'name': name,
  'message': null,
  'status': status,
  'source': 'UPLOAD',
  'lease_id': null,
  'sender': {
    'user_id': 'u1',
    'name': 'Tendai Ncube',
    'email': 't@example.test',
  },
  'organisation': {'id': 'org-1', 'name': 'Sample Estates'},
  'expires_at': '2027-01-24T21:59:00Z',
  'reminder_frequency': 'NONE',
  'document': document
      ? {
          'sha256': 'abc',
          'size_bytes': 1000,
          'file_name': 'offer.pdf',
          'pages': [
            {'width': 595, 'height': 842},
          ],
        }
      : null,
  'final_document': null,
  'recipients': recipients,
  'fields': fields,
  'waiting_for_you': false,
  'can_edit': status == 'DRAFT',
  'can_send': canSend,
  'can_cancel': status == 'OUT_FOR_SIGNATURE',
  'created_at': '2026-12-25T08:00:00Z',
  'updated_at': '2026-12-25T08:00:00Z',
  'sent_at': status == 'DRAFT' ? null : '2026-12-25T09:00:00Z',
  'completed_at': null,
  'cancel_reason': null,
};

final dashboard = {
  'organisations': [
    {
      'id': 'org-1',
      'name': 'Sample Estates',
      'kind': 'AGENCY',
      'market_code': 'ZW',
      'role': 'OWNER',
      'role_label': 'Agency Principal',
      'can_manage_listings': true,
    },
  ],
  'direct_owner': false,
  'capabilities': <String, Object>{},
  'counters': <Object>[],
};

const pdf = [37, 80, 68, 70, 45, 49, 46, 55];

void main() {
  group('agreement data', () {
    test('a field stays on the page and no smaller than its kind allows', () {
      const page = Size(595, 842);
      const f = AgreementField(
        recipientId: 'r1',
        type: FieldType.stamp,
        page: 1,
        x: 0,
        y: 0,
        w: 113,
        h: 113,
      );
      final moved = f.placed(page, x: 900, y: -40);
      expect((moved.x, moved.y), (482.0, 0.0));
      final small = f.placed(page, w: 10, h: 10);
      expect((small.w, small.h), (57.0, 57.0));
      expect(f.toJson().containsKey('required'), isFalse);
    });

    test('says what a draft still needs', () {
      final a = Agreement.fromJson(
        agreementJson(
          recipients: [
            recipient('r1', 'Rudo Moyo'),
            recipient('r2', 'Ben Dube', role: 'CC'),
          ],
        ),
      );
      expect(a.missing, [
        'Upload the PDF to sign.',
        'Place a signature field for Rudo Moyo.',
      ]);
      final ready = Agreement.fromJson(
        agreementJson(
          document: true,
          recipients: [recipient('r1', 'Rudo Moyo')],
          fields: [field('r1')],
        ),
      );
      expect(ready.missing, isEmpty);
      expect(ready.pages.single, const Size(595, 842));
    });
  });

  group('the agreements list', () {
    GoRouter router() => GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const AgreementsScreen()),
        GoRoute(
          path: '/agreements/:id',
          builder: (_, state) =>
              Text('agreement ${state.pathParameters['id']}'),
        ),
      ],
    );

    testWidgets('lists by view and starts a new one', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/agreements': (r) => {
          'items': r.url.queryParameters['view'] == 'DRAFTS'
              ? [
                  agreementJson(recipients: [recipient('r1', 'Rudo Moyo')]),
                ]
              : <Object>[],
          'total': 1,
        },
        'GET /v1/me/dashboard': (_) => dashboard,
        'POST /v1/me/agreements': (_) =>
            jsonResponse(201, agreement(name: 'Mandate')),
      });
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(appWith(test, router()));
      await settle(tester);
      expect(find.byKey(const Key('agreements-empty')), findsOneWidget);
      await tester.tap(find.byKey(const Key('agreements-view-DRAFTS')));
      await settle(tester);
      expect(find.text('Offer to purchase'), findsOneWidget);
      expect(find.textContaining('AG-7K3M9QXD · 1 person'), findsOneWidget);

      await tester.tap(find.byKey(const Key('agreement-new')));
      await settle(tester);
      // A name is needed.
      await tester.tap(find.byKey(const Key('agreement-create')));
      await settle(tester);
      expect(find.text('Give the agreement a name.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('agreement-name')),
        'Mandate',
      );
      await tester.tap(find.byKey(const Key('agreement-create')));
      await settle(tester);
      expect(bodyOf(sent(test, 'POST', '/v1/me/agreements').single), {
        'name': 'Mandate',
        'organisation_id': 'org-1',
      });
      expect(find.text('agreement a1'), findsOneWidget);
    });

    testWidgets('says so for an account that cannot send', (tester) async {
      final test = TestServices();
      serve(test, {'GET /v1/me/agreements': (_) => failure(403, 'FORBIDDEN')});
      await tester.pumpWidget(appWith(test, router()));
      await settle(tester);
      expect(find.byKey(const Key('agreements-not-allowed')), findsOneWidget);
    });
  });

  group('preparing an agreement', () {
    testWidgets('upload, add a person, place a field, send', (tester) async {
      final test = TestServices();
      var current = agreement();
      Map<String, Object?> now() => current;
      serve(test, {
        'GET /v1/me/agreements/a1': (_) => now(),
        'GET /v1/me/agreements/a1/events': (_) => {
          'items': [
            {
              'action': 'CREATED',
              'actor_name': 'Tendai Ncube',
              'at': '2026-12-25T08:00:00Z',
            },
          ],
        },
        'PUT /v1/me/agreements/a1/document': (_) =>
            current = agreement(document: true),
        'PATCH /v1/me/agreements/a1': (r) {
          final body = bodyOf(r);
          final people = body['recipients'] as List?;
          return current = agreement(
            document: true,
            recipients: people == null
                ? [recipient('r1', 'Rudo Moyo')]
                : [
                    for (final p in people)
                      recipient(
                        'r1',
                        (p as Map)['name'] as String,
                        role: p['role'] as String,
                      ),
                  ],
          );
        },
        'GET /v1/me/agreements/a1/pdf': (_) => http.Response.bytes(pdf, 200),
        'PUT /v1/me/agreements/a1/fields': (r) => current = agreement(
          document: true,
          recipients: [recipient('r1', 'Rudo Moyo')],
          fields: [
            for (final f in bodyOf(r)['fields'] as List)
              {...field('r1'), ...(f as Map<String, dynamic>)},
          ],
          canSend: true,
        ),
        'POST /v1/me/agreements/a1/send': (_) => current = agreement(
          status: 'OUT_FOR_SIGNATURE',
          document: true,
          recipients: [recipient('r1', 'Rudo Moyo', status: 'ACTIVE')],
          fields: [field('r1')],
        ),
      });
      await pumpInApp(
        tester,
        test,
        const AgreementScreen(id: 'a1'),
        size: const Size(390, 3600),
      );
      await settle(tester);
      expect(find.text('Draft'), findsOneWidget);
      expect(find.text('• Upload the PDF to sign.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('agreement-send')))
            .onPressed,
        isNull,
      );
      expect(find.textContaining('Created · Tendai Ncube · '), findsOneWidget);

      // Only a PDF is taken.
      test.pickedFile = (bytes: pdf, name: 'offer.docx');
      await tester.tap(find.byKey(const Key('agreement-upload')));
      await settle(tester);
      expect(find.text('Choose a PDF file.'), findsOneWidget);
      test.pickedFile = (bytes: pdf, name: 'offer.pdf');
      await tester.tap(find.byKey(const Key('agreement-upload')));
      await settle(tester);
      final upload = sent(test, 'PUT', '/v1/me/agreements/a1/document').single;
      expect(latin1.decode(upload.bodyBytes), contains('filename="offer.pdf"'));
      expect(find.text('offer.pdf · 1 page'), findsOneWidget);

      // A person, checked before saving.
      await tester.tap(find.byKey(const Key('recipient-add')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('recipient-name')),
        'Rudo Moyo',
      );
      await tester.enterText(find.byKey(const Key('recipient-email')), 'rudo');
      await tester.tap(find.byKey(const Key('recipient-save')));
      await settle(tester);
      expect(find.text('Type a full email address.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('recipient-email')),
        'rudo@example.test',
      );
      await tester.tap(find.byKey(const Key('recipient-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PATCH', '/v1/me/agreements/a1').single), {
        'recipients': [
          {
            'name': 'Rudo Moyo',
            'email': 'rudo@example.test',
            'role': 'SIGNER',
            'order': 1,
          },
        ],
      });
      expect(find.text('1. Rudo Moyo'), findsOneWidget);
      expect(
        find.text('• Place a signature field for Rudo Moyo.'),
        findsOneWidget,
      );

      // Place the signature by tapping the page, nudge it, save.
      await tester.tap(find.byKey(const Key('agreement-fields')));
      await settle(tester);
      expect(test.pdf.opened.single, pdf);
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('fields-page-1'))),
      );
      await settle(tester);
      expect(find.text('Signature for Rudo Moyo, page 1'), findsOneWidget);
      await tester.tap(find.byKey(const Key('field-right')));
      await tester.tap(find.byKey(const Key('fields-save')));
      await settle(tester);
      final placed =
          (bodyOf(
                        sent(test, 'PUT', '/v1/me/agreements/a1/fields').single,
                      )['fields']
                      as List)
                  .single
              as Map;
      expect(placed['recipient_id'], 'r1');
      expect(placed['type'], 'SIGNATURE');
      expect(placed['page'], 1);
      expect((placed['w'], placed['h']), (180, 40));
      // Centred on the tap, then 10 points to the right; on the page.
      expect(placed['x'], closeTo(595 / 2 - 90 + 10, 3));
      expect(placed['y'], closeTo(842 / 2 - 20, 3));
      expect(find.text('1 field placed.'), findsOneWidget);
      expect(find.text('Fields saved.'), findsOneWidget);

      // Send, after being told who gets it.
      await tester.tap(find.byKey(const Key('agreement-send')));
      await settle(tester);
      expect(
        find.textContaining('Rudo Moyo (rudo@example.test)'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('agreement-confirm')));
      await settle(tester);
      expect(sent(test, 'POST', '/v1/me/agreements/a1/send'), hasLength(1));
      expect(find.text('Out for signature'), findsOneWidget);
      expect(find.text('Sent for signature.'), findsOneWidget);
      // Sent: nothing to edit.
      expect(find.byKey(const Key('agreement-upload')), findsNothing);
      expect(find.byKey(const Key('recipient-remind-r1')), findsOneWidget);
    });

    testWidgets('an approver gets no signature field; fields can be removed', (
      tester,
    ) async {
      final test = TestServices();
      final a = Agreement.fromJson(
        agreementJson(
          document: true,
          recipients: [
            recipient('r1', 'Rudo Moyo'),
            recipient('r2', 'Ben Dube', role: 'APPROVER', order: 2),
            recipient('r3', 'Copy Clerk', role: 'CC', order: 3),
          ],
          fields: [field('r1')],
        ),
      );
      serve(test, {
        'GET /v1/me/agreements/a1/pdf': (_) => http.Response.bytes(pdf, 200),
        'PUT /v1/me/agreements/a1/fields': (_) => failure(
          422,
          'AGREEMENT_FIELDS_INCOMPLETE',
          fields: {
            'recipients[0]':
                'Rudo Moyo is a SIGNER and needs at least one SIGNATURE field',
          },
        ),
      });
      await pumpInApp(
        tester,
        test,
        AgreementFieldsScreen(agreement: a),
        size: const Size(390, 2400),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('fields-person')));
      await settle(tester);
      // A copy recipient fills in nothing.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.textContaining('Copy Clerk'),
        ),
        findsNothing,
      );
      await pickInSheet(tester, 'Ben Dube (Approves)');
      expect(find.byKey(const Key('fields-type-SIGNATURE')), findsNothing);
      expect(find.byKey(const Key('fields-type-STAMP')), findsNothing);
      expect(find.byKey(const Key('fields-type-NAME')), findsOneWidget);

      await tester.tap(find.byKey(const Key('field-0')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('field-remove')));
      await settle(tester);
      expect(find.byKey(const Key('field-0')), findsNothing);
      await tester.tap(find.byKey(const Key('fields-save')));
      await settle(tester);
      expect(bodyOf(sent(test, 'PUT', '/v1/me/agreements/a1/fields').single), {
        'fields': <Object>[],
      });
      expect(
        find.textContaining('needs at least one SIGNATURE field'),
        findsOneWidget,
      );
    });
  });

  group('after sending', () {
    testWidgets('remind, send to someone else, cancel', (tester) async {
      final test = TestServices();
      final sentOut = agreement(
        status: 'OUT_FOR_SIGNATURE',
        document: true,
        recipients: [
          recipient('r1', 'Rudo Moyo', status: 'SIGNED'),
          recipient('r2', 'Ben Dube', order: 2, status: 'ACTIVE'),
        ],
        fields: [field('r1'), field('r2')],
      );
      serve(test, {
        'GET /v1/me/agreements/a1': (_) => sentOut,
        'GET /v1/me/agreements/a1/events': (_) => {'items': <Object>[]},
        'POST /v1/me/agreements/a1/recipients/r2/remind': (_) => sentOut,
        'POST /v1/me/agreements/a1/recipients/r2/replace': (_) => sentOut,
        'POST /v1/me/agreements/a1/cancel': (_) =>
            agreement(status: 'CANCELLED', document: true),
      });
      await pumpInApp(
        tester,
        test,
        const AgreementScreen(id: 'a1'),
        size: const Size(390, 3000),
      );
      await settle(tester);
      expect(find.text('Signed'), findsOneWidget);
      expect(find.text('Asked'), findsOneWidget);
      // Only the person whose turn it is can be reminded.
      expect(find.byKey(const Key('recipient-remind-r1')), findsNothing);
      await tester.tap(find.byKey(const Key('recipient-remind-r2')));
      await settle(tester);
      expect(find.text('Reminder sent to Ben Dube.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('recipient-replace-r2')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('replace-email')), 'nope');
      await tester.tap(find.byKey(const Key('replace-confirm')));
      await settle(tester);
      expect(find.text('Type a full email address.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('replace-email')),
        'ben.new@example.test',
      );
      await tester.tap(find.byKey(const Key('replace-confirm')));
      await settle(tester);
      expect(
        bodyOf(
          sent(
            test,
            'POST',
            '/v1/me/agreements/a1/recipients/r2/replace',
          ).single,
        ),
        {'email': 'ben.new@example.test', 'name': 'Ben Dube'},
      );

      await tester.tap(find.byKey(const Key('agreement-cancel')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('agreement-cancel-reason')),
        'Buyer withdrew',
      );
      await tester.tap(find.byKey(const Key('agreement-cancel-confirm')));
      await settle(tester);
      expect(bodyOf(sent(test, 'POST', '/v1/me/agreements/a1/cancel').single), {
        'reason': 'Buyer withdrew',
      });
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.byKey(const Key('agreement-cancel')), findsNothing);
    });

    testWidgets('fits at 200% text', (tester) async {
      final test = TestServices();
      serve(test, {
        'GET /v1/me/agreements/a1': (_) => agreement(
          document: true,
          recipients: [recipient('r1', 'Rudo Moyo')],
        ),
        'GET /v1/me/agreements/a1/events': (_) => {'items': <Object>[]},
      });
      await pumpInApp(
        tester,
        test,
        const AgreementScreen(id: 'a1'),
        textScale: 2,
        size: const Size(360, 6000),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  });

  test("the website's agreement links open the app's pages", () async {
    final test = TestServices();
    Future<String?> to(String link) async =>
        switch (await resolveNotificationLink(link, test.services)) {
          InApp(:final location) => location,
          _ => null,
        };
    expect(await to('/agent/agreements'), Routes.agreements);
    expect(await to('/agent/agreements/a1'), Routes.agreement('a1'));
  });
}
