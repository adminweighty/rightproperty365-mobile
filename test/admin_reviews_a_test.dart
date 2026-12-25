import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/api/scan.dart';
import 'package:rightproperty365/features/admin/accounts/users_screens.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';
import 'package:rightproperty365/features/admin/reviews/development_reviews_data.dart';
import 'package:rightproperty365/features/admin/reviews/development_reviews_screens.dart';
import 'package:rightproperty365/features/admin/reviews/routing_exceptions_data.dart';
import 'package:rightproperty365/features/admin/reviews/routing_exceptions_screen.dart';
import 'package:rightproperty365/features/admin/reviews/verifications_data.dart';
import 'package:rightproperty365/features/admin/reviews/verifications_screens.dart';

import 'admin_pages_support.dart';
import 'support.dart' show jsonResponse;
import 'work_test.dart' show bodyOf, failure, serve, settle;

// ---------------------------------------------------------------- fixtures

Map<String, dynamic> itemJson({
  String id = 'app-1',
  String status = 'SUBMITTED',
  String? business = 'Avondale Homes',
  Map<String, String>? agency,
  String? submitted = '2026-11-20T08:00:00Z',
  int documents = 2,
}) => {
  'id': id,
  'role': 'AGENCY_OWNER',
  'role_label': 'Agency Principal',
  'status': status,
  'status_label': null,
  'applicant': {'name': 'Tariro Moyo', 'email': 'tariro@example.test'},
  'business_name': business,
  'agency': agency,
  'submitted_at': submitted,
  'updated_at': '2026-11-21T08:00:00Z',
  'document_count': documents,
};

Map<String, dynamic> queueJson({
  List<Map<String, dynamic>>? items,
  int total = 1,
  int page = 1,
}) => {
  'items': items ?? [itemJson()],
  'page': page,
  'page_size': 20,
  'total': total,
  'total_pages': (total + 19) ~/ 20,
  'counts': {
    'SUBMITTED': 3,
    'CHANGES_REQUESTED': 1,
    'APPROVED': 7,
    'REJECTED': 0,
    'DRAFT': 2,
  },
};

Map<String, dynamic> applicationJson({
  String status = 'SUBMITTED',
  String outcome = 'ORGANISATION',
  String? scan = 'CLEAN',
  bool missing = false,
  List<Map<String, dynamic>>? history,
  Map<String, String>? profile,
  String? decidedAt,
  String? reason,
}) => {
  'id': 'app-1',
  'role': 'AGENCY_OWNER',
  'role_label': 'Agency Principal',
  'status': status,
  'status_label': null,
  'outcome': outcome,
  'market_code': 'ZW',
  'applicant': {
    'id': 'u-1',
    'name': 'Tariro Moyo',
    'email': 'tariro@example.test',
    'email_verified': true,
    'created_at': '2026-10-01T08:00:00Z',
  },
  'details': {
    'business_name': 'Avondale Homes',
    'tagline': null,
    'description': 'We sell houses.',
    'country': 'ZW',
    'city': 'HARARE',
    'city_name': null,
    'areas': ['Avondale', 'Borrowdale'],
    'services': <String>[],
    'trade': null,
    'registration_number': '12345',
    'contact_phone': null,
    'agency_slug': 'sample-estates',
    'job_title': null,
    'bio': null,
  },
  'agency': {'slug': 'sample-estates', 'name': 'Sample Estates'},
  'documents': [
    {
      'id': 'doc-1',
      'type': {'code': 'REGISTRATION', 'label': 'Registration certificate'},
      'file_name': 'certificate.pdf',
      'content_type': 'application/pdf',
      'size_bytes': 204800,
      'uploaded_at': '2026-11-19T08:00:00Z',
      'scan_status': scan,
    },
    {
      'id': 'doc-2',
      'type': {'code': 'EXTRA', 'label': 'Something else'},
      'file_name': 'extra.png',
      'content_type': 'image/png',
      'size_bytes': 900,
      'uploaded_at': '2026-11-19T08:00:00Z',
    },
  ],
  'requirements': {
    'fields': [
      {'name': 'business_name', 'required': true, 'provided': true},
      {'name': 'tagline', 'required': false, 'provided': false},
      {'name': 'country', 'required': true, 'provided': true},
      {'name': 'city', 'required': true, 'provided': true},
      {'name': 'city_name', 'required': false, 'provided': false},
      {'name': 'areas', 'required': false, 'provided': true},
      {'name': 'registration_number', 'required': true, 'provided': true},
      {'name': 'contact_phone', 'required': missing, 'provided': false},
      {'name': 'agency_slug', 'required': false, 'provided': true},
    ],
    'documents': [
      {
        'code': 'REGISTRATION',
        'label': 'Registration certificate',
        'description': 'From the companies registry.',
        'required': true,
        'provided': true,
      },
      {
        'code': 'TAX',
        'label': 'Tax clearance',
        'description': '',
        'required': false,
        'provided': false,
      },
    ],
  },
  'history':
      history ??
      [
        {
          'from': 'DRAFT',
          'from_label': null,
          'to': 'SUBMITTED',
          'to_label': null,
          'actor_name': '',
          'reason': 'Ready',
          'at': '2026-11-20T08:00:00Z',
        },
      ],
  'decision': {'reason': reason, 'decided_at': decidedAt},
  'profile': profile,
  'submitted_at': '2026-11-20T08:00:00Z',
  'created_at': '2026-11-01T08:00:00Z',
  'updated_at': '2026-11-20T08:00:00Z',
};

Map<String, dynamic> requirementsJson() => {
  'roles': [
    {
      'role': 'AGENCY_OWNER',
      'label': 'Agency Principal',
      'outcome': 'ORGANISATION',
      'organisation_kind': 'REAL_ESTATE_AGENCY',
      'directory_kind': 'ESTATE_AGENTS',
      'fields': <Object>[],
      'documents': <Object>[],
    },
    {
      'role': 'LAWYER',
      'label': 'Lawyer',
      'outcome': 'ORGANISATION',
      'organisation_kind': null,
      'directory_kind': null,
    },
  ],
};

Map<String, dynamic> requestJson({
  String id = 'rq-1',
  String state = 'OPEN',
  bool listing = true,
  bool stay = true,
  String? phone = '+263 77 123 4567',
}) => {
  'request_id': id,
  'reference': 'RQ-1001',
  'listing_id': 'l-1',
  'listing': listing
      ? {
          'slug': 'house-in-avondale',
          'title': 'House in Avondale',
          'reference': 'RP-1',
        }
      : null,
  'request_type': 'VIEWING_REQUEST',
  'message': 'Can I see it on Saturday?',
  'preferred_contact_method': 'WHATSAPP',
  'contact': {'name': 'Rudo', 'email': 'rudo@example.test', 'phone': phone},
  'stay': stay
      ? {
          'check_in': '2026-11-17',
          'check_out': '2026-11-20',
          'nights': 3,
          'guests': 1,
        }
      : null,
  'created_at': '2026-11-16T08:00:00Z',
  'state': state,
  'resolved_at': state == 'RESOLVED' ? '2026-11-18T08:00:00Z' : null,
  'resolution_note': state == 'RESOLVED' ? 'Phoned the owner' : null,
};

Map<String, dynamic> requestsJson(
  List<Map<String, dynamic>> items, {
  int total = -1,
  int page = 1,
}) => {
  'items': items,
  'page': page,
  'page_size': 20,
  'total': total < 0 ? items.length : total,
};

Map<String, dynamic> candidatesJson() => {
  'organisations': [
    {
      'organisation_id': 'org-1',
      'name': 'Sample Estates',
      'kind': 'REAL_ESTATE_AGENCY',
      'members': [
        {'user_id': 'u-7', 'name': 'Chipo Agent', 'role': 'AGENT'},
      ],
    },
  ],
};

Map<String, dynamic> developmentJson({
  String id = 'dev-1',
  String status = 'PENDING_REVIEW',
  String name = 'Avondale Heights',
  String? reason,
  List<Map<String, dynamic>>? photos,
}) => {
  'id': id,
  'organisation_id': 'org-1',
  'developer': {
    'kind': 'DEVELOPER',
    'slug': 'acme',
    'name': 'Acme Developers',
    'verified': true,
    'logo': null,
  },
  'market': {'code': 'ZW', 'name': 'Zimbabwe'},
  'slug': 'avondale-heights',
  'name': name,
  'summary': 'Flats near the shops.',
  'description': '',
  'status': {'code': 'SELLING', 'label': 'Selling'},
  'completion': {'kind': 'QUARTER', 'value': '2027-Q3', 'label': ''},
  'moderation_status': status,
  'review_reason': reason,
  'public_url_path': null,
  'location': {
    'country': {'code': 'ZW', 'name': 'Zimbabwe'},
    'region': {'code': null, 'label': 'Harare Province'},
    'city': {'code': 'HARARE', 'label': 'Harare'},
    'suburb': {'code': null, 'label': 'Avondale'},
    'coordinates': {
      'latitude': -17.8,
      'longitude': 31.05,
      'precision': 'APPROXIMATE',
    },
  },
  'city_name': null,
  'amenities': [
    {'code': 'POOL', 'label': 'Pool'},
  ],
  'investment_highlights': {
    'stated_by': 'DEVELOPER',
    'disclaimer': 'Figures from the developer.',
    'items': [
      {'label': 'Rental yield', 'value': '8%'},
    ],
  },
  'youtube_url': null,
  'video': {
    'provider': 'YOUTUBE',
    'id': 'abc',
    'start_seconds': null,
    'embed_url': 'https://www.youtube-nocookie.com/embed/abc',
    'watch_url': 'https://www.youtube.com/watch?v=abc',
    'thumbnail_url': '',
  },
  'photos':
      photos ??
      [
        {
          'url': '/v1/admin/developments/dev-1/photos/p-2',
          'alt': '',
          'width': 800,
          'height': 600,
          'id': 'p-2',
          'approved': false,
          'position': 2,
        },
        {
          'url': '/v1/admin/developments/dev-1/photos/p-1',
          'alt': 'The front',
          'width': 800,
          'height': 600,
          'id': 'p-1',
          'approved': true,
          'position': 1,
        },
      ],
  'phases': [
    {
      'id': 'ph-1',
      'name': 'Phase 1',
      'status': {'code': 'COMPLETED', 'label': ''},
      'completion': null,
      'position': 1,
      'unit_types': [
        {
          'id': 'ut-1',
          'name': 'Two-bed flat',
          'bedrooms': 2,
          'bathrooms': 1,
          'size_m2': {'min': 80, 'max': 95.5},
          'price': {
            'on_request': false,
            'from': '85000',
            'to': '120000.50',
            'currency': 'USD',
          },
          'units_total': 12,
          'units_available': 3,
          'available_listing_count': 1,
          'phase_id': 'ph-1',
          'position': 1,
        },
      ],
    },
    {
      'id': 'ph-2',
      'name': 'Phase 2',
      'status': {'code': 'PLANNED', 'label': 'Planned'},
      'completion': {'kind': 'DATE', 'value': '2028-06-30', 'label': ''},
      'position': 2,
      'unit_types': <Object>[],
    },
  ],
  'linked_listings': [
    {
      'listing_id': 'l-1',
      'unit_type_id': null,
      'title': 'Flat 4',
      'slug': 'flat-4',
      'reference': 'RP-ZW-1',
      'status': 'PUBLISHED',
      'public': true,
    },
  ],
  'actions': <String>[],
  'submitted_at': '2026-11-20T08:00:00Z',
  'reviewed_at': status == 'PENDING_REVIEW' ? null : '2026-11-21T08:00:00Z',
  'published_at': null,
  'created_at': '2026-11-01T08:00:00Z',
  'updated_at': '2026-11-20T08:00:00Z',
};

Map<String, dynamic> developmentsJson(
  List<Map<String, dynamic>> items, {
  int total = -1,
}) => {
  'items': items,
  'page': 1,
  'page_size': 20,
  'total': total < 0 ? items.length : total,
  'total_pages': 1,
};

const countriesJson = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
    {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
  ],
};

Finder key(String k) => find.byKey(Key(k));

Future<void> enter(WidgetTester tester, String k, String text) async {
  await tester.ensureVisible(key(k));
  await tester.enterText(key(k), text);
  await tester.pump();
}

Future<void> pick(WidgetTester tester, String field, String option) async {
  await tapShown(tester, key(field));
  await tester.tap(find.text(option).last);
  await settle(tester);
}

// ------------------------------------------------------------------- tests

void main() {
  setUp(forgetAdminCountries);

  group('verification models', () {
    test('read the queue and an application, and survive missing fields', () {
      final page = OnboardingPage.fromJson(queueJson());
      expect(page.page.items.single.businessName, 'Avondale Homes');
      expect(page.counts['APPROVED'], 7);
      final empty = OnboardingItem.fromJson(const {});
      expect(empty.applicantName, '');
      expect(empty.agency, isNull);
      expect(empty.documentCount, 0);

      final app = OnboardingApplication.fromJson(applicationJson());
      expect(app.applicant.emailVerified, isTrue);
      expect(app.documents.first.scan, ScanStatus.clean);
      expect(app.documents.first.openable, isTrue);
      expect(app.documents.last.scan, ScanStatus.none);
      expect(app.detailText('areas'), 'Avondale, Borrowdale');
      expect(app.detailText('tagline'), '');
      expect(app.shownFields.map((f) => f.name), isNot(contains('city_name')));
      expect(app.missingRequired, isFalse);
      expect(
        OnboardingApplication.fromJson(applicationJson(missing: true))
            .missingRequired,
        isTrue,
      );
      final bare = OnboardingApplication.fromJson(const {});
      expect(bare.outcome, 'NONE');
      expect(bare.profile, isNull);
      expect(bare.fields, isEmpty);

      final typed = OnboardingApplication.fromJson({
        ...applicationJson(),
        'details': {'city_name': 'Kariba'},
      });
      expect(typed.shownFields.map((f) => f.name), contains('city_name'));
      expect(typed.shownFields.map((f) => f.name), isNot(contains('city')));
    });

    test('words and colours', () {
      expect(onboardingStatusLabel('SUBMITTED'), 'Under Review');
      expect(onboardingStatusLabel('SUBMITTED', 'Waiting'), 'Waiting');
      expect(onboardingStatusLabel('ODD_ONE'), 'Odd one');
      expect(onboardingStatusTone('APPROVED'), Tone.success);
      expect(onboardingStatusTone('REJECTED'), Tone.danger);
      expect(onboardingStatusTone('CHANGES_REQUESTED'), Tone.warning);
      expect(onboardingStatusTone('DRAFT'), Tone.neutral);
      expect(onboardingFieldSpec('contact_phone').private, isTrue);
      expect(onboardingFieldSpec('shoe_size').label, 'Shoe size');
      expect(fileSizeText(900), '900 bytes');
      expect(fileSizeText(204800), '200 KB');
      expect(fileSizeText(3 * 1024 * 1024 ~/ 2), '1.5 MB');
    });
  });

  group('verifications queue', () {
    testWidgets('lists applications with counts, filters and pages', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/onboarding/requirements': (_) => requirementsJson(),
          'GET /v1/admin/onboarding': (req) {
            final q = req.url.queryParameters;
            if (q['page'] == '2') {
              return queueJson(
                items: [itemJson(id: 'app-2', business: null, submitted: null)],
                total: 21,
                page: 2,
              );
            }
            if (q['status'] == 'REJECTED' || q['q'] == 'nobody') {
              return queueJson(items: [], total: 0);
            }
            return queueJson(
              items: [
                itemJson(),
                itemJson(
                  id: 'app-3',
                  business: null,
                  agency: {'slug': 's', 'name': 'Sample Estates'},
                  documents: 1,
                ),
              ],
              total: 21,
            );
          },
        },
        roles: ['SUPPORT'],
      );
      await pumpAdmin(tester, test, const AdminVerificationsScreen());

      expect(find.text('Under Review (3)'), findsOneWidget);
      expect(find.text('Approved (7)'), findsOneWidget);
      expect(find.text('21 applications · page 1 of 2'), findsOneWidget);
      expect(key('verification-app-1'), findsOneWidget);
      expect(find.text('Avondale Homes'), findsOneWidget);
      expect(find.text('Joining Sample Estates'), findsOneWidget);
      expect(find.text('2 documents'), findsOneWidget);
      expect(find.text('1 document'), findsOneWidget);
      var last = sent(test, 'GET', '/v1/admin/onboarding').last;
      expect(last.url.queryParameters['status'], 'SUBMITTED');

      await tapShown(tester, key('page-next'));
      expect(find.text('No business or agency'), findsOneWidget);
      expect(find.textContaining('Updated '), findsOneWidget);

      await tapShown(tester, key('verification-status-REJECTED'));
      expect(find.text('No applications have been rejected.'), findsOneWidget);

      await tapShown(tester, key('verification-status-SUBMITTED'));
      await pick(tester, 'verification-role-0', 'Lawyer');
      await enter(tester, 'verification-search', 'nobody');
      await tapShown(tester, key('verification-search-go'));
      last = sent(test, 'GET', '/v1/admin/onboarding').last;
      expect(last.url.queryParameters['role'], 'LAWYER');
      expect(last.url.queryParameters['q'], 'nobody');
      expect(find.text('No applications match those filters'), findsOneWidget);

      await tapShown(tester, find.text('Clear filters'));
      last = sent(test, 'GET', '/v1/admin/onboarding').last;
      expect(last.url.queryParameters.containsKey('role'), isFalse);
      expect(last.url.queryParameters.containsKey('q'), isFalse);
      expect(key('verification-app-1'), findsOneWidget);
    });

    testWidgets('shows a failure with a retry, and opens an application', (
      tester,
    ) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/onboarding/requirements': (_) => failure(500, 'BOOM'),
        'GET /v1/admin/onboarding': (_) =>
            fail ? failure(500, 'BOOM') : queueJson(),
        'GET /v1/admin/onboarding/app-1': (_) => {
          'application': applicationJson(),
        },
      });
      await pumpAdmin(tester, test, const AdminVerificationsScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      fail = false;
      await tapShown(tester, key('admin-retry'));
      await tapShown(tester, key('verification-app-1'));
      expect(find.text('Applicant'), findsOneWidget);
      await goBack(tester);
      expect(key('verification-app-1'), findsOneWidget);
    });

    testWidgets('empty states per status', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/onboarding': (_) => queueJson(items: [], total: 0),
      });
      await pumpAdmin(tester, test, const AdminVerificationsScreen());
      expect(find.text('No applications are waiting for review.'), findsOne);
      await tapShown(tester, key('verification-status-DRAFT'));
      expect(find.text('No applications are still being filled in.'), findsOne);
    });
  });

  group('verification detail', () {
    Map<String, Object Function(http.Request)> routes({
      required Map<String, dynamic> Function() app,
      Object Function(http.Request)? approve,
      Object Function(http.Request)? reject,
      Object Function(http.Request)? changes,
    }) => {
      'GET /v1/onboarding/requirements': (_) => requirementsJson(),
      'GET /v1/admin/onboarding/app-1': (_) => {'application': app()},
      'POST /v1/admin/onboarding/app-1/approve': ?approve,
      'POST /v1/admin/onboarding/app-1/reject': ?reject,
      'POST /v1/admin/onboarding/app-1/request-changes': ?changes,
    };

    testWidgets('shows the applicant, details, files and history', (
      tester,
    ) async {
      final test = await adminSignedIn({
        ...routes(app: applicationJson),
        'GET /v1/admin/users/u-1': (_) => failure(404, 'NOT_FOUND'),
      });
      await pumpAdmin(tester, test, const AdminVerificationScreen(id: 'app-1'));
      expect(find.text('Tariro Moyo'), findsWidgets);
      expect(find.text('tariro@example.test · Confirmed'), findsOneWidget);
      expect(find.text('Zimbabwe'), findsWidgets);
      expect(
        find.textContaining(
          'a new organisation of the kind Real estate agency “Avondale '
          'Homes”, with the applicant as its principal and a public profile '
          'under Professionals, in “Estate agents”',
        ),
        findsOneWidget,
      );
      expect(find.text('Business registration number'), findsOneWidget);
      expect(find.text('Private'), findsNWidgets(2));
      expect(find.text('Sample Estates'), findsOneWidget);
      expect(find.text('Not given'), findsWidgets);
      expect(find.text('Avondale, Borrowdale'), findsOneWidget);
      expect(find.text('Attached'), findsNWidgets(2));
      expect(find.text('Tax clearance (optional)'), findsOneWidget);
      expect(find.text('Not attached'), findsOneWidget);
      expect(find.text('certificate.pdf'), findsOneWidget);
      expect(find.textContaining('200 KB · uploaded'), findsOneWidget);
      expect(find.text('Under Review (was Pending Verification)'), findsOne);
      expect(
        find.textContaining('An account that no longer exists'),
        findsOneWidget,
      );
      expect(find.text('Tagline: not provided (optional)'), findsOneWidget);

      await tapShown(tester, key('verification-open-web'));
      expect(test.opened.last.path, '/admin/verifications/app-1');

      await tapShown(tester, key('verification-applicant'));
      expect(find.byType(AdminUserScreen), findsOneWidget);
    });

    testWidgets('approves with and without a note', (tester) async {
      final test = await adminSignedIn(
        routes(
          app: applicationJson,
          approve: (_) => {
            'application': applicationJson(
              status: 'APPROVED',
              decidedAt: '2026-11-22T08:00:00Z',
              profile: {'kind': 'agencies', 'slug': 'avondale-homes'},
            ),
            'created': {
              'organisation_id': 'org-9',
              'profile': {'kind': 'agencies', 'slug': 'avondale-homes'},
              'membership_role': 'OWNER',
            },
          },
        ),
      );
      await pumpAdmin(tester, test, const AdminVerificationScreen(id: 'app-1'));
      await tapShown(tester, key('verification-approve'));
      expect(find.text('Approve this application'), findsOneWidget);
      expect(find.textContaining('Approving creates a new'), findsOneWidget);
      await tapShown(tester, key('verification-cancel'));
      await tapShown(tester, key('verification-approve'));
      await tapShown(tester, key('verification-confirm'));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/onboarding/app-1/approve').single),
        <String, dynamic>{},
      );
      expect(find.text('Application approved.'), findsOneWidget);
      expect(
        find.textContaining('An organisation was created for the applicant.'),
        findsOneWidget,
      );
      expect(find.textContaining('with the role Owner.'), findsOneWidget);
      expect(find.textContaining('A verified public profile'), findsOneWidget);
      expect(
        find.textContaining(
          'This application was approved on',
          skipOffstage: false,
        ),
        findsOne,
      );
      await tapShown(tester, key('verification-profile'));
      expect(test.opened.last.path, '/directory/agencies/avondale-homes');
    });

    testWidgets('approve with a note, and the bullets without a profile', (
      tester,
    ) async {
      final test = await adminSignedIn(
        routes(
          app: () => applicationJson(outcome: 'NONE', missing: true),
          approve: (_) => {
            'application': applicationJson(status: 'APPROVED'),
            'created': {
              'organisation_id': null,
              'profile': null,
              'membership_role': null,
            },
          },
        ),
      );
      await pumpAdmin(tester, test, const AdminVerificationScreen(id: 'app-1'));
      expect(
        find.text('Something required is missing. Check before approving.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('nothing new. The role becomes active'),
        findsOneWidget,
      );
      await tapShown(tester, key('verification-approve'));
      await enter(tester, 'verification-text', '  Welcome aboard ');
      await tapShown(tester, key('verification-confirm'));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/onboarding/app-1/approve').single),
        {'note': 'Welcome aboard'},
      );
      expect(
        find.textContaining('No public profile was created for this role.'),
        findsOneWidget,
      );
    });

    testWidgets('rejects and requests changes with a checked reason', (
      tester,
    ) async {
      final test = await adminSignedIn(
        routes(
          app: () => applicationJson(outcome: 'AGENCY_MEMBER'),
          reject: (_) => {
            'application': applicationJson(
              status: 'REJECTED',
              decidedAt: '2026-11-22T08:00:00Z',
              reason: 'Not a real business',
            ),
          },
          changes: (_) => {
            'application': applicationJson(status: 'CHANGES_REQUESTED'),
          },
        ),
      );
      await pumpAdmin(tester, test, const AdminVerificationScreen(id: 'app-1'));
      expect(
        find.textContaining('a membership for the applicant in Sample Estates'),
        findsOneWidget,
      );
      await tapShown(tester, key('verification-changes'));
      expect(find.text('Ask the applicant for changes'), findsOneWidget);
      await tapShown(tester, key('verification-confirm'));
      expect(find.text('Write the reason.'), findsOneWidget);
      await enter(tester, 'verification-text', 'abc');
      await tapShown(tester, key('verification-confirm'));
      expect(find.text('Use at least 5 characters.'), findsOneWidget);
      await enter(tester, 'verification-text', 'Add the tax clearance');
      await tapShown(tester, key('verification-confirm'));
      expect(
        bodyOf(
          sent(
            test,
            'POST',
            '/v1/admin/onboarding/app-1/request-changes',
          ).single,
        ),
        {'reason': 'Add the tax clearance'},
      );
      expect(
        find.text(
          'Changes requested. The applicant has been told what to change.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Changes were requested.'), findsOneWidget);
    });

    testWidgets('rejects', (tester) async {
      final test = await adminSignedIn(
        routes(
          app: applicationJson,
          reject: (_) => {
            'application': applicationJson(
              status: 'REJECTED',
              decidedAt: '2026-11-22T08:00:00Z',
              reason: 'Not a real business',
            ),
          },
        ),
      );
      await pumpAdmin(tester, test, const AdminVerificationScreen(id: 'app-1'));
      await tapShown(tester, key('verification-reject'));
      expect(find.text('Reject this application'), findsOneWidget);
      await enter(tester, 'verification-text', 'Not a real business');
      await tapShown(tester, key('verification-confirm'));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/onboarding/app-1/reject').single),
        {'reason': 'Not a real business'},
      );
      expect(
        find.text('Application rejected. The applicant has been told why.'),
        findsOneWidget,
      );
      expect(find.textContaining('was rejected on'), findsOneWidget);
      expect(find.text('Reason: Not a real business'), findsOneWidget);
    });

    testWidgets('explains conflicts, field errors and other failures', (
      tester,
    ) async {
      var answer = failure(409, 'AGENCY_NOT_VERIFIED');
      var status = 'SUBMITTED';
      final test = await adminSignedIn(
        routes(
          app: () => applicationJson(status: status),
          reject: (_) => answer,
        ),
      );
      await pumpAdmin(tester, test, const AdminVerificationScreen(id: 'app-1'));
      Future<void> rejectIt() async {
        await tapShown(tester, key('verification-reject'));
        await enter(tester, 'verification-text', 'Not a real business');
        await tapShown(tester, key('verification-confirm'));
      }

      await rejectIt();
      expect(find.text(agencyNotVerifiedText), findsOneWidget);
      expect(sent(test, 'GET', '/v1/admin/onboarding/app-1'), hasLength(2));

      answer = failure(422, 'VALIDATION', fields: {'reason': 'Too vague.'});
      await rejectIt();
      expect(find.text('Too vague.'), findsOneWidget);
      await tapShown(tester, key('verification-cancel'));

      answer = failure(500, 'BOOM');
      await rejectIt();
      expect(find.text('API says BOOM'), findsOneWidget);
      expect(find.text('Reference: trace-1'), findsOneWidget);
      await tapShown(tester, key('verification-cancel'));

      answer = failure(409, 'APPLICATION_STATE_CONFLICT');
      status = 'DRAFT';
      await rejectIt();
      expect(find.text(decidedElsewhereText), findsOneWidget);
      expect(
        find.textContaining('The applicant has not submitted this yet'),
        findsOneWidget,
      );
    });

    testWidgets('not found, load failures and virus checks', (tester) async {
      var answer = failure(404, 'NOT_FOUND');
      final test = await adminSignedIn({
        'GET /v1/admin/onboarding/app-1': (_) => answer,
      });
      await pumpAdmin(tester, test, const AdminVerificationScreen(id: 'app-1'));
      expect(find.text('Application not found'), findsOneWidget);

      answer = failure(500, 'BOOM');
      await pumpAdmin(
        tester,
        test,
        AdminVerificationScreen(key: UniqueKey(), id: 'app-1'),
      );
      expect(find.text('API says BOOM'), findsOneWidget);

      var scan = 'PENDING';
      serve(test, {
        'GET /v1/admin/onboarding/app-1': (_) => {
          'application': applicationJson(
            scan: scan,
            history: [],
            outcome: 'AGENCY_MEMBER',
          ),
        },
      });
      await tapShown(tester, key('admin-retry'));
      expect(find.text('Being checked for viruses'), findsOneWidget);
      expect(find.textContaining('Nothing has happened yet.'), findsOneWidget);
      expect(find.textContaining('the agency they named'), findsNothing);
      scan = 'INFECTED';
      await tester.pump(const Duration(seconds: 12));
      await settle(tester);
      expect(find.text('Removed: this file looked unsafe'), findsOneWidget);
    });
  });

  group('routing exception models', () {
    test('read a request and its stay, and survive missing fields', () {
      final r = RoutingException.fromJson(requestJson());
      expect(r.open, isTrue);
      expect(r.listing!.title, 'House in Avondale');
      expect(r.stayText, '17–20 Nov 2026 · 3 nights · 1 guest');
      final across = RoutingException.fromJson({
        ...requestJson(),
        'stay': {
          'check_in': '2026-11-30',
          'check_out': '2026-12-02',
          'nights': 2,
          'guests': 3,
        },
      });
      expect(across.stayText, '30 Nov 2026 – 2 Dec 2026 · 2 nights · 3 guests');
      final empty = RoutingException.fromJson(const {});
      expect(empty.state, 'OPEN');
      expect(empty.stayText, isNull);
      expect(empty.listing, isNull);
      expect(titleCaseCode('VIEWING_REQUEST'), 'Viewing Request');
    });
  });

  group('routing exceptions', () {
    testWidgets('lists requests by state, with links', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/routing-exceptions': (req) {
            final q = req.url.queryParameters;
            if (q['state'] == 'RESOLVED') {
              return requestsJson([requestJson(id: 'rq-2', state: 'RESOLVED')]);
            }
            if (q['state'] == 'ALL') return requestsJson([]);
            return requestsJson([
              requestJson(),
              requestJson(id: 'rq-3', listing: false, stay: false, phone: null),
            ]);
          },
        },
        roles: ['MODERATOR'],
      );
      await pumpAdmin(tester, test, const AdminRoutingExceptionsScreen());
      final first = sent(test, 'GET', '/v1/admin/routing-exceptions').first;
      expect(first.url.queryParameters, {
        'state': 'OPEN',
        'page': '1',
        'page_size': '20',
      });
      expect(find.text('2 requests'), findsOneWidget);
      expect(find.text('Rudo about House in Avondale'), findsOneWidget);
      expect(
        find.text('Rudo about a listing with no public page'),
        findsOneWidget,
      );
      expect(
        find.text('Asks to stay 17–20 Nov 2026 · 3 nights · 1 guest'),
        findsOneWidget,
      );
      expect(find.text('Viewing Request'), findsNWidgets(2));
      expect(find.text('Prefers whatsapp'), findsNWidgets(2));
      await tapShown(tester, key('routing-listing-rq-1'));
      expect(test.opened.last.path, '/listings/house-in-avondale');
      await tapShown(tester, key('routing-email-rq-1'));
      expect(test.opened.last.toString(), 'mailto:rudo@example.test');
      await tapShown(tester, key('routing-phone-rq-1'));
      expect(test.opened.last.toString(), 'tel:+263771234567');

      await tapShown(tester, key('routing-state-RESOLVED'));
      expect(find.textContaining('Dealt with 18 Nov 2026'), findsOneWidget);
      expect(find.text('Phoned the owner'), findsOneWidget);
      expect(key('routing-assign-rq-2'), findsNothing);

      await tapShown(tester, key('routing-state-ALL'));
      expect(find.text('No requests here'), findsOneWidget);
    });

    testWidgets('empty, and a page out of range', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/routing-exceptions': (_) {
          calls++;
          if (calls == 1) return requestsJson([]);
          if (calls == 2) return requestsJson([], total: 9);
          return requestsJson([requestJson()], total: 21);
        },
      });
      await pumpAdmin(tester, test, const AdminRoutingExceptionsScreen());
      expect(find.text('Every request has a recipient'), findsOneWidget);
      expect(find.text('Nothing is waiting to be passed on.'), findsOneWidget);

      await pumpAdmin(
        tester,
        test,
        AdminRoutingExceptionsScreen(key: UniqueKey()),
      );
      expect(find.text('There is no page 1 of these requests'), findsOne);
      await tapShown(tester, find.text('Go to page 1'));
      expect(find.text('21 requests · page 1 of 2'), findsOneWidget);
    });

    testWidgets('a list failure has a retry', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/routing-exceptions': (_) => failure(500, 'BOOM'),
      });
      await pumpAdmin(tester, test, const AdminRoutingExceptionsScreen());
      expect(find.text('API says BOOM'), findsOneWidget);
      expect(key('admin-retry'), findsOneWidget);
    });

    testWidgets('sends a request to an organisation', (tester) async {
      Object assign(dynamic _) => {'request': requestJson(state: 'RESOLVED')};
      var answer = assign;
      final test = await adminSignedIn({
        'GET /v1/admin/routing-exceptions': (_) =>
            requestsJson([requestJson()]),
        'GET /v1/admin/routing-exceptions/rq-1/candidates': (_) =>
            candidatesJson(),
        'POST /v1/admin/routing-exceptions/rq-1/assign': (r) => answer(r),
      });
      await pumpAdmin(tester, test, const AdminRoutingExceptionsScreen());
      await tapShown(tester, key('routing-assign-rq-1'));
      expect(find.text('Send RQ-1001 to an organisation'), findsOneWidget);
      await tapShown(tester, key('routing-send'));
      expect(find.text('Choose the organisation.'), findsOneWidget);
      expect(
        sent(test, 'POST', '/v1/admin/routing-exceptions/rq-1/assign'),
        isEmpty,
      );

      await pick(
        tester,
        'routing-organisation',
        'Sample Estates · Real Estate Agency',
      );
      await pick(tester, 'routing-person-org-1', 'Chipo Agent · Agent');
      await enter(tester, 'routing-note', ' Called them first ');

      answer = (_) => failure(
        422,
        'VALIDATION',
        fields: {'note': 'Too long.', 'other': 'x'},
      );
      await tapShown(tester, key('routing-send'));
      expect(find.text('Too long.'), findsOneWidget);

      answer = (_) => failure(500, 'BOOM');
      await tapShown(tester, key('routing-send'));
      expect(find.text('API says BOOM'), findsOneWidget);

      answer = assign;
      await tapShown(tester, key('routing-send'));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/routing-exceptions/rq-1/assign').last,
        ),
        {
          'organisation_id': 'org-1',
          'user_id': 'u-7',
          'note': 'Called them first',
        },
      );
      expect(
        find.text('RQ-1001 was sent to Chipo Agent. They have been notified.'),
        findsOneWidget,
      );
    });

    testWidgets('sends to the inbox, and handles a conflict', (tester) async {
      var conflict = false;
      final test = await adminSignedIn({
        'GET /v1/admin/routing-exceptions': (_) =>
            requestsJson([requestJson()]),
        'GET /v1/admin/routing-exceptions/rq-1/candidates': (_) =>
            candidatesJson(),
        'POST /v1/admin/routing-exceptions/rq-1/assign': (_) => conflict
            ? failure(409, 'ALREADY_RESOLVED')
            : {'request': requestJson()},
      });
      await pumpAdmin(tester, test, const AdminRoutingExceptionsScreen());
      await tapShown(tester, key('routing-assign-rq-1'));
      await pick(
        tester,
        'routing-organisation',
        'Sample Estates · Real Estate Agency',
      );
      await tapShown(tester, key('routing-send'));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/routing-exceptions/rq-1/assign').last,
        ),
        {'organisation_id': 'org-1', 'user_id': null, 'note': ''},
      );
      expect(
        find.text(
          'RQ-1001 was sent to Sample Estates. They have been notified.',
        ),
        findsOneWidget,
      );
      conflict = true;
      await tapShown(tester, key('routing-assign-rq-1'));
      await pick(
        tester,
        'routing-organisation',
        'Sample Estates · Real Estate Agency',
      );
      await tapShown(tester, key('routing-send'));
      expect(
        find.text(
          'Another administrator already dealt with RQ-1001. The list has '
          'been refreshed.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no candidates, a candidate failure, and cancel', (
      tester,
    ) async {
      var empty = true;
      final test = await adminSignedIn({
        'GET /v1/admin/routing-exceptions': (_) =>
            requestsJson([requestJson()]),
        'GET /v1/admin/routing-exceptions/rq-1/candidates': (_) =>
            empty ? {'organisations': <Object>[]} : failure(500, 'BOOM'),
      });
      await pumpAdmin(tester, test, const AdminRoutingExceptionsScreen());
      await tapShown(tester, key('routing-assign-rq-1'));
      expect(
        find.text('No organisation in this country can receive it.'),
        findsOneWidget,
      );
      expect(key('routing-send'), findsNothing);
      await tapShown(tester, key('routing-cancel'));
      empty = false;
      await tapShown(tester, key('routing-assign-rq-1'));
      expect(find.text('API says BOOM'), findsOneWidget);
      await tapShown(tester, key('routing-cancel'));
      expect(key('routing-assign-rq-1'), findsOneWidget);
    });

    testWidgets('marks a request as dealt with', (tester) async {
      Object Function() answer = () => {'request': requestJson()};
      final test = await adminSignedIn({
        'GET /v1/admin/routing-exceptions': (_) =>
            requestsJson([requestJson()]),
        'POST /v1/admin/routing-exceptions/rq-1/resolve': (_) => answer(),
      });
      await pumpAdmin(tester, test, const AdminRoutingExceptionsScreen());
      await tapShown(tester, key('routing-resolve-rq-1'));
      expect(find.text('Mark RQ-1001 as dealt with'), findsOneWidget);
      await tapShown(tester, key('routing-keep-open'));
      await tapShown(tester, key('routing-resolve-rq-1'));
      await tapShown(tester, key('routing-resolve-confirm'));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/routing-exceptions/rq-1/resolve').last,
        ),
        <String, dynamic>{},
      );
      expect(find.text('RQ-1001 is marked as dealt with.'), findsOneWidget);

      await tapShown(tester, key('routing-resolve-rq-1'));
      await enter(tester, 'routing-resolve-note', 'Passed on by phone');
      answer = () => failure(422, 'VALIDATION', fields: {'note': 'Bad note.'});
      await tapShown(tester, key('routing-resolve-confirm'));
      expect(find.text('Bad note.'), findsOneWidget);
      answer = () => failure(500, 'BOOM');
      await tapShown(tester, key('routing-resolve-confirm'));
      expect(find.text('API says BOOM'), findsOneWidget);
      answer = () => failure(409, 'ALREADY_RESOLVED');
      await tapShown(tester, key('routing-resolve-confirm'));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/routing-exceptions/rq-1/resolve').last,
        ),
        {'note': 'Passed on by phone'},
      );
      expect(
        find.textContaining('Another administrator already dealt with'),
        findsOneWidget,
      );
    });
  });

  group('development models', () {
    test('read a project, and survive missing fields', () {
      final d = ManagedDevelopment.fromJson(developmentJson());
      expect(d.title, 'Avondale Heights');
      expect(d.developerText, 'Acme Developers (Verified)');
      expect(d.photos.first.id, 'p-1');
      expect(d.photos.last.approved, isFalse);
      expect(d.placeText, 'Avondale, Harare');
      expect(d.fullPlaceText, 'Avondale, Harare, Harare Province, Zimbabwe');
      expect(d.unitTypeCount, 1);
      expect(d.exact, isFalse);
      expect(d.latitude, -17.8);
      expect(d.videoUrl, 'https://www.youtube.com/watch?v=abc');

      final empty = ManagedDevelopment.fromJson(const {});
      expect(empty.title, 'Untitled project');
      expect(empty.moderationStatus, 'DRAFT');
      expect(empty.placeText, '');
      expect(empty.fullPlaceText, '');
      expect(empty.latitude, isNull);

      final cityOnly = ManagedDevelopment.fromJson({
        ...developmentJson(),
        'location': {
          'country': {'code': 'ZW', 'name': 'Zimbabwe'},
          'city': {'code': null, 'label': 'Harare'},
        },
      });
      expect(cityOnly.placeText, 'Harare, Zimbabwe');
      final typed = ManagedDevelopment.fromJson({
        ...developmentJson(),
        'location': {
          'country': {'code': 'ZW', 'name': 'Zimbabwe'},
        },
        'city_name': 'Kariba',
      });
      expect(typed.placeText, 'Kariba');
      expect(typed.fullPlaceText, 'Kariba');
    });

    test('words for status, completion, price, size and units', () {
      expect(moderationLabel('PENDING_REVIEW'), 'Waiting for review');
      expect(moderationLabel('ODD'), 'Odd');
      expect(moderationTone('PUBLISHED'), Tone.success);
      expect(moderationTone('PENDING_REVIEW'), Tone.info);
      expect(moderationTone('REJECTED'), Tone.danger);
      expect(moderationTone('DRAFT'), Tone.neutral);
      expect(constructionLabel((code: 'SOLD_OUT', label: '')), 'Sold out');
      expect(constructionLabel((code: 'X_Y', label: '')), 'X y');
      expect(constructionLabel((code: 'SELLING', label: 'On sale')), 'On sale');
      expect(constructionTone('SELLING'), Tone.success);
      expect(constructionTone('UNDER_CONSTRUCTION'), Tone.info);
      expect(constructionTone('COMPLETED'), Tone.primary);
      expect(constructionTone('SOLD_OUT'), Tone.neutral);
      expect(constructionTone('PLANNED'), Tone.accent);

      const q = (kind: 'QUARTER', value: '2027-Q3', label: '');
      const day = (kind: 'DATE', value: '2027-06-30', label: '');
      const odd = (kind: 'DATE', value: 'soon', label: '');
      const given = (kind: 'DATE', value: 'x', label: 'Mid 2027');
      expect(completionText('SELLING', q), 'Completion expected Q3 2027');
      expect(completionText('COMPLETED', day), 'Completed 30 June 2027');
      expect(completionText('COMPLETED', null), 'Completed');
      expect(completionText('SELLING', null), isNull);
      expect(completionLabel(odd), 'soon');
      expect(completionLabel(given), 'Mid 2027');

      expect(groupAmount('1234567.50'), '1,234,567.50');
      expect(groupAmount('abc'), 'abc');
      UnitType unit(Map<String, dynamic> json) =>
          UnitType.fromJson({'name': 'Flat', ...json});
      expect(unit({}).priceText, 'Price on request');
      expect(
        unit({
          'price': {'on_request': true, 'from': '1'},
        }).priceText,
        'Price on request',
      );
      expect(
        unit({
          'price': {'from': '85000', 'currency': 'USD'},
        }).priceText,
        'From USD 85,000',
      );
      expect(
        unit({
          'price': {'from': '85000', 'to': '85000', 'currency': 'USD'},
        }).priceText,
        'USD 85,000',
      );
      expect(
        unit({
          'price': {'from': '85000', 'to': '120000'},
        }).priceText,
        '85,000 – 120,000',
      );
      expect(unit({'bedrooms': 0}).bedroomsText, 'Studio');
      expect(unit({'bedrooms': 1}).bedroomsText, '1 bedroom');
      expect(unit({}).bedroomsText, isNull);
      expect(
        unit({
          'size_m2': {'min': 180, 'max': 210},
        }).sizeText,
        '180–210 m²',
      );
      expect(
        unit({
          'size_m2': {'min': 180, 'max': 180},
        }).sizeText,
        '180 m²',
      );
      expect(
        unit({
          'size_m2': {'min': 180},
        }).sizeText,
        'From 180 m²',
      );
      expect(
        unit({
          'size_m2': {'max': 210.5},
        }).sizeText,
        'Up to 210.5 m²',
      );
      expect(unit({}).sizeText, isNull);
      expect(
        unit({'units_available': 0, 'units_total': 12}).availabilityText,
        'All 12 units sold',
      );
      expect(unit({'units_available': 0}).availabilityText, 'All units sold');
      expect(
        unit({'units_available': 3, 'units_total': 12}).availabilityText,
        '3 of 12 available',
      );
      expect(unit({'units_available': 3}).availabilityText, '3 available');
      expect(unit({'units_total': 1}).availabilityText, '1 unit');
      expect(unit({}).availabilityText, isNull);
      expect(unit({}).line, 'Flat: Price on request');
    });
  });

  group('development reviews queue', () {
    testWidgets('lists projects and filters by status and country', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/countries': (_) => countriesJson,
          'GET /v1/admin/developments': (req) {
            final q = req.url.queryParameters;
            if (q['market'] == 'BW') return developmentsJson([]);
            if (q['status'] == 'PUBLISHED') return developmentsJson([]);
            return developmentsJson([
              developmentJson(),
              {
                ...developmentJson(id: 'dev-2', name: ''),
                'submitted_at': null,
                'location': {
                  'country': {'code': 'ZW', 'name': 'Zimbabwe'},
                },
              },
            ]);
          },
          'GET /v1/admin/developments/dev-1': (_) => {
            'development': developmentJson(),
          },
        },
        roles: ['MODERATOR'],
      );
      await pumpAdmin(tester, test, const AdminDevelopmentReviewsScreen());
      final first = sent(test, 'GET', '/v1/admin/developments').first;
      expect(first.url.queryParameters, {
        'page_size': '20',
        'status': 'PENDING_REVIEW',
      });
      expect(find.text('2 projects'), findsOneWidget);
      expect(find.text('Avondale Heights'), findsOneWidget);
      expect(find.text('Untitled project'), findsOneWidget);
      expect(find.text('Avondale, Harare'), findsOneWidget);
      expect(find.text('Acme Developers (Verified)'), findsNWidgets(2));
      expect(find.text('2 phases, 1 unit type'), findsNWidgets(2));
      expect(find.text('2 photos'), findsNWidgets(2));
      expect(find.textContaining('Updated '), findsOneWidget);

      await pick(tester, 'development-market-0', 'Botswana');
      await tapShown(tester, key('development-filter'));
      final last = sent(test, 'GET', '/v1/admin/developments').last;
      expect(last.url.queryParameters['market'], 'BW');
      expect(find.text('No projects match those filters'), findsOneWidget);
      await tapShown(tester, find.text('Clear filters'));
      expect(find.text('2 projects'), findsOneWidget);

      await pick(tester, 'development-status-1', 'Published');
      await tapShown(tester, key('development-filter'));
      expect(find.text('No projects are published'), findsOneWidget);

      await pick(tester, 'development-status-1', 'Waiting for review');
      await tapShown(tester, key('development-filter'));
      await tapShown(tester, key('development-dev-1'));
      expect(find.text('Summary and description'), findsOneWidget);
      await goBack(tester);
    });

    testWidgets('empty queue, and roles that do not review', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/developments': (_) => developmentsJson([]),
      });
      await pumpAdmin(tester, test, const AdminDevelopmentReviewsScreen());
      expect(find.text('No projects are waiting for review'), findsOneWidget);

      final finance = await adminSignedIn({}, roles: ['FINANCE_ADMIN']);
      await pumpAdmin(
        tester,
        finance,
        AdminDevelopmentReviewsScreen(key: UniqueKey()),
      );
      expect(
        find.text('Your role does not review development projects'),
        findsOneWidget,
      );
      expect(sent(finance, 'GET', '/v1/admin/developments'), isEmpty);
    });

    testWidgets('a 403 from the API shows the not-a-reviewer state', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {'GET /v1/admin/developments': (_) => failure(403, 'FORBIDDEN')},
        roles: ['MARKET_ADMIN'],
      );
      await pumpAdmin(tester, test, const AdminDevelopmentReviewsScreen());
      expect(
        find.text('Your role does not review development projects'),
        findsOneWidget,
      );
    });
  });

  group('development review detail', () {
    testWidgets('shows every section and its links', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/developments/dev-1': (_) => {
          'development': developmentJson(status: 'PUBLISHED'),
        },
      });
      await pumpAdmin(
        tester,
        test,
        const AdminDevelopmentReviewScreen(id: 'dev-1'),
      );
      expect(find.text('Published'), findsOneWidget);
      expect(find.text('Zimbabwe'), findsOneWidget);
      expect(find.textContaining('By Acme Developers (Verified)'), findsOne);
      expect(find.textContaining('Last reviewed'), findsOneWidget);
      expect(find.text('Flats near the shops.'), findsOneWidget);
      expect(find.text('No description.'), findsOneWidget);
      expect(
        find.text('Avondale, Harare, Harare Province, Zimbabwe'),
        findsOneWidget,
      );
      expect(
        find.text('-17.8, 31.05 · Shown publicly as an area of about 1 km'),
        findsOneWidget,
      );
      expect(find.text('Selling · Completion expected Q3 2027'), findsOne);
      expect(find.text('Photos (2)'), findsOneWidget);
      expect(find.text('No description'), findsOneWidget);
      expect(find.text('The front'), findsOneWidget);
      expect(find.text('Pool'), findsOneWidget);
      expect(find.text('Shown with: Figures from the developer.'), findsOne);
      expect(find.text('8%'), findsOneWidget);
      expect(find.text('Completed'), findsWidgets);
      expect(find.text('Completion expected 30 June 2028'), findsOneWidget);
      expect(
        find.text(
          'Two-bed flat: USD 85,000 – 120,000.50 · 2 bedrooms · 80–95.5 m² · '
          '3 of 12 available',
        ),
        findsOneWidget,
      );
      expect(find.text('No unit types.'), findsOneWidget);
      expect(find.text('Flat 4 (RP-ZW-1, public)'), findsOneWidget);
      expect(find.textContaining('is not waiting for review'), findsOneWidget);
      expect(key('development-approve'), findsNothing);
      expect(
        sent(test, 'GET', '/v1/admin/developments/dev-1/photos/p-1'),
        hasLength(1),
      );

      await tapShown(tester, key('development-public'));
      expect(test.opened.last.path, '/developments/zw/avondale-heights');
      await tapShown(tester, key('development-map'));
      expect(test.opened.last.host, 'www.openstreetmap.org');
      await tapShown(tester, key('development-video'));
      expect(test.opened.last.host, 'www.youtube.com');
    });

    testWidgets('a rejected project, a bare one, and load failures', (
      tester,
    ) async {
      Object answer = {
        'development': {
          ...developmentJson(status: 'REJECTED', reason: 'Blurry photos'),
          'amenities': <Object>[],
          'investment_highlights': {'items': <Object>[]},
          'video': null,
          'phases': <Object>[],
          'linked_listings': <Object>[],
          'photos': [
            {
              'url': 'https://cdn.example.test/p.jpg',
              'alt': 'Outside',
              'id': 'p-9',
              'position': 1,
            },
          ],
          'location': {
            'country': {'code': 'ZW', 'name': 'Zimbabwe'},
            'coordinates': {
              'latitude': 1,
              'longitude': 2,
              'precision': 'EXACT',
            },
          },
        },
      };
      final test = await adminSignedIn({
        'GET /v1/admin/developments/dev-1': (_) => answer,
      });
      await pumpAdmin(
        tester,
        test,
        const AdminDevelopmentReviewScreen(id: 'dev-1'),
      );
      expect(find.text('The reason given when it was rejected'), findsOne);
      expect(find.text('Blurry photos'), findsOneWidget);
      expect(find.text('None given.'), findsNWidgets(5));
      expect(find.textContaining('Shown publicly as an exact pin'), findsOne);

      answer = {
        'development': {
          ...developmentJson(),
          'location': {
            'country': {'code': 'ZW', 'name': 'Zimbabwe'},
          },
          'photos': <Object>[],
        },
      };
      await pumpAdmin(
        tester,
        test,
        AdminDevelopmentReviewScreen(key: UniqueKey(), id: 'dev-1'),
      );
      expect(find.text('No position on the map.'), findsOneWidget);

      answer = failure(403, 'FORBIDDEN');
      await pumpAdmin(
        tester,
        test,
        AdminDevelopmentReviewScreen(key: UniqueKey(), id: 'dev-1'),
      );
      expect(
        find.text('Your role does not review development projects'),
        findsOneWidget,
      );

      answer = failure(404, 'NOT_FOUND');
      await pumpAdmin(
        tester,
        test,
        AdminDevelopmentReviewScreen(key: UniqueKey(), id: 'dev-1'),
      );
      expect(find.text('API says NOT_FOUND'), findsOneWidget);
      expect(key('admin-retry'), findsOneWidget);
    });

    testWidgets('approves and publishes', (tester) async {
      var answer = failure(403, 'SELF_REVIEW_FORBIDDEN');
      final test = await adminSignedIn({
        'GET /v1/admin/developments/dev-1': (_) => {
          'development': developmentJson(),
        },
        'POST /v1/admin/developments/dev-1/approve': (_) => answer,
      });
      await pumpAdmin(
        tester,
        test,
        const AdminDevelopmentReviewScreen(id: 'dev-1'),
      );
      await tapShown(tester, key('development-approve'));
      expect(find.text('Approve and publish this project?'), findsOneWidget);
      await tester.tap(key('dialog-confirm'));
      await settle(tester);
      expect(find.text(selfReviewText), findsOneWidget);
      await tester.tap(key('dialog-cancel'));
      await settle(tester);
      expect(find.text(selfReviewText), findsOneWidget);

      answer = jsonResponse(200, {
        'development': developmentJson(status: 'PUBLISHED'),
      });
      await tapShown(tester, key('development-approve'));
      await tester.tap(key('dialog-confirm'));
      await settle(tester);
      final post = sent(test, 'POST', '/v1/admin/developments/dev-1/approve');
      expect(post, hasLength(2));
      expect(post.last.body, isEmpty);
      expect(
        find.text('Approved. The project and its photos are public now.'),
        findsOneWidget,
      );
      expect(key('development-approve'), findsNothing);
    });

    testWidgets('rejects with a reason, and handles failures', (tester) async {
      var answer = failure(409, 'DEVELOPMENT_STATE_CONFLICT');
      final test = await adminSignedIn({
        'GET /v1/admin/developments/dev-1': (_) => {
          'development': developmentJson(),
        },
        'POST /v1/admin/developments/dev-1/reject': (_) => answer,
      });
      await pumpAdmin(
        tester,
        test,
        const AdminDevelopmentReviewScreen(id: 'dev-1'),
      );
      await tapShown(tester, key('development-reject'));
      expect(
        find.text('Write the reason. The developer sees it on their project.'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);

      await enter(tester, 'development-reason', '  Remove the phone number ');
      await tapShown(tester, key('development-reject'));
      expect(find.text('Reject this project?'), findsOneWidget);
      await tester.tap(key('dialog-confirm'));
      await settle(tester);
      expect(find.text(developmentConflictText), findsOneWidget);
      expect(sent(test, 'GET', '/v1/admin/developments/dev-1'), hasLength(2));

      answer = failure(422, 'VALIDATION', fields: {'reason': 'Too short.'});
      await tapShown(tester, key('development-reject'));
      await tester.tap(key('dialog-confirm'));
      await settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Too short.'), findsOneWidget);

      answer = failure(500, 'BOOM');
      await tapShown(tester, key('development-reject'));
      await tester.tap(key('dialog-confirm'));
      await settle(tester);
      expect(find.text('API says BOOM'), findsOneWidget);
      await tester.tap(key('dialog-cancel'));
      await settle(tester);
      expect(find.text('API says BOOM'), findsOneWidget);

      answer = jsonResponse(200, {
        'development': developmentJson(status: 'REJECTED', reason: 'x'),
      });
      await tapShown(tester, key('development-reject'));
      await tester.tap(key('dialog-confirm'));
      await settle(tester);
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/developments/dev-1/reject').last),
        {'reason': 'Remove the phone number'},
      );
      expect(
        find.text(
          'Rejected. The developer sees your reason and can change the '
          'project and submit it again.',
        ),
        findsOneWidget,
      );
    });
  });

  group('large text', () {
    testWidgets('the pages lay out at 200% text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/onboarding/requirements': (_) => requirementsJson(),
        'GET /v1/admin/onboarding': (_) => queueJson(),
        'GET /v1/admin/onboarding/app-1': (_) => {
          'application': applicationJson(),
        },
        'GET /v1/admin/routing-exceptions': (_) =>
            requestsJson([requestJson()]),
        'GET /v1/admin/developments': (_) =>
            developmentsJson([developmentJson()]),
        'GET /v1/admin/developments/dev-1': (_) => {
          'development': developmentJson(),
        },
      });
      for (final screen in <Widget>[
        AdminVerificationsScreen(key: UniqueKey()),
        AdminVerificationScreen(key: UniqueKey(), id: 'app-1'),
        AdminRoutingExceptionsScreen(key: UniqueKey()),
        AdminDevelopmentReviewsScreen(key: UniqueKey()),
        AdminDevelopmentReviewScreen(key: UniqueKey(), id: 'dev-1'),
      ]) {
        await pumpAdmin(tester, test, screen, textScale: 2);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
