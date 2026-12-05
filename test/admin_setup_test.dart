import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';
import 'package:rightproperty365/features/admin/setup/lease_templates_data.dart';
import 'package:rightproperty365/features/admin/setup/lease_templates_screens.dart';
import 'package:rightproperty365/features/admin/setup/legal_data.dart';
import 'package:rightproperty365/features/admin/setup/legal_screens.dart';
import 'package:rightproperty365/features/admin/setup/markets_data.dart';
import 'package:rightproperty365/features/admin/setup/markets_screens.dart';
import 'package:rightproperty365/features/admin/setup/reference_data.dart';
import 'package:rightproperty365/features/admin/setup/reference_screen.dart';
import 'package:rightproperty365/features/admin/setup/setup_data.dart';

import 'admin_pages_support.dart';
import 'support.dart' show TestServices, pumpInApp;
import 'work_test.dart' show bodyOf, failure, settle;

final countries = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
    {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
    {'code': 'ZA', 'name': 'South Africa', 'currency_code': 'ZAR'},
  ],
};

Map<String, dynamic> overview(List<String> markets) => {
  'roles': [
    for (final m in markets) {'role': 'MARKET_ADMIN', 'market_code': m},
    {'role': 'MODERATOR', 'market_code': null},
  ],
};

Future<void> pumpTall(
  WidgetTester tester,
  TestServices test,
  Widget screen, {
  double textScale = 1,
}) async {
  // A fresh app each time, so a page replaced earlier does not linger.
  await tester.pumpWidget(const SizedBox());
  await pumpInApp(
    tester,
    test,
    KeyedSubtree(key: UniqueKey(), child: screen),
    textScale: textScale,
    size: const Size(390, 9000),
  );
  await settle(tester);
}

Future<void> pick(WidgetTester tester, Finder field, String option) async {
  await tapShown(tester, field);
  await tester.tap(
    find
        .descendant(of: find.byType(BottomSheet), matching: find.text(option))
        .last,
  );
  await settle(tester);
}

Future<void> enter(WidgetTester tester, Finder field, String text) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

Finder key(String k) => find.byKey(Key(k));

Finder textIn(String k, String text) =>
    find.descendant(of: key(k), matching: find.text(text));

// Markets.

Map<String, dynamic> marketJson({
  String code = 'BW',
  String name = 'Botswana',
  String status = 'PLANNED',
}) => {
  'code': code,
  'name': name,
  'currency_code': 'BWP',
  'extra_currencies': ['USD', 'ZAR'],
  'timezone': 'Africa/Gaborone',
  'status': status,
  'default_package_code': 'BASIC',
  'notice': 'Launching soon',
  'updated_at': '2026-11-01T08:00:00Z',
};

Map<String, dynamic> detailJson({
  String status = 'PLANNED',
  bool ready = false,
}) => {
  'market': marketJson(status: status),
  'readiness': {
    'ready': ready,
    'problems': ready ? <String>[] : ['No listing package yet'],
    'warnings': ['No legal documents yet'],
  },
};

// Reference data.

final setsJson = {
  'sets': [
    {
      'set': 'property_types',
      'creatable': true,
      'market_bound': false,
      'parent_set': null,
    },
    {
      'set': 'suburbs',
      'creatable': true,
      'market_bound': true,
      'parent_set': 'cities',
    },
    {
      'set': 'deal_types',
      'creatable': false,
      'market_bound': false,
      'parent_set': null,
    },
  ],
};

Map<String, dynamic> rowJson(
  String code,
  String label, {
  int order = 10,
  bool active = true,
  String? market,
  String? parent,
  String? description,
}) => {
  'code': code,
  'label': label,
  'singular_label': null,
  'description': description,
  'sort_order': order,
  'market_code': market,
  'parent_code': parent,
  'group': null,
  'requires_verification': null,
  'active': active,
};

// Legal documents.

Map<String, dynamic> legalJson({
  String id = 'v-1',
  String status = 'DRAFT',
  String market = 'GLOBAL',
  String effective = '2026-01-01T00:00:00Z',
  String? body = 'First paragraph.\n\nSecond paragraph.',
}) => {
  'id': id,
  'kind': 'TERMS',
  'title': 'Terms and Conditions',
  'market_code': market,
  'lang': 'en',
  'version': '2026-01-01',
  'effective_from': effective,
  'status': status,
  'body_markdown': ?body,
  'summary_of_changes': 'Clearer wording',
  'requires_reacceptance': true,
  'draft_notice': true,
  'published_at': status == 'DRAFT' ? null : '2025-12-01T08:00:00Z',
  'retired_at': status == 'RETIRED' ? '2026-02-01T08:00:00Z' : null,
  'created_by': {'id': 'u-1', 'name': 'Rudo'},
  'published_by': status == 'DRAFT' ? null : {'id': 'u-2', 'name': 'Tendai'},
  'created_at': '2025-11-01T08:00:00Z',
  'updated_at': '2025-11-02T08:00:00Z',
};

// Lease templates.

final variablesJson = [
  {'name': 'tenant_name', 'description': 'The tenant', 'example': 'Ann'},
  {'name': 'rent', 'description': 'The rent', 'example': 'USD 500'},
];

Map<String, dynamic> templateJson({
  String id = 't-1',
  String status = 'DRAFT',
  int version = 1,
  bool canEdit = true,
  Map<String, dynamic>? review,
}) => {
  'id': id,
  'family_id': 'f-1',
  'version': version,
  'market_code': 'ZW',
  'organisation_id': null,
  'source': 'SAMPLE',
  'can_edit': canEdit,
  'name': 'Standard residential',
  'lease_kind': 'RESIDENTIAL',
  'description': 'A plain lease',
  'sections': [
    {'heading': 'Parties', 'text': 'Between {{tenant_name}} and us.'},
    {'heading': 'Rent', 'text': 'The rent is {{rent}}.'},
  ],
  'optional_clauses': [
    {'code': 'PETS_ALLOWED', 'title': 'Pets', 'text': 'Pets are allowed.'},
  ],
  'status': status,
  'legal_review': review,
  'created_by_name': 'Rudo',
  'approved_at': status == 'DRAFT' ? null : '2026-10-01T08:00:00Z',
  'approved_by_name': status == 'DRAFT' ? null : 'Tendai',
  'retired_at': null,
  'created_at': '2026-09-01T08:00:00Z',
  'updated_at': '2026-09-02T08:00:00Z',
};

Map<String, dynamic> templateDetail(Map<String, dynamic> template) => {
  'template': template,
  'events': [
    {
      'id': 'e-1',
      'action': 'CREATED',
      'actor': {'type': 'USER', 'user_id': 'u-1', 'name': 'Rudo'},
      'detail': null,
      'at': '2026-09-01T08:00:00Z',
    },
  ],
  'variables': variablesJson,
};

void main() {
  setUp(forgetAdminCountries);

  group('market data', () {
    test('reads a country, its readiness and missing fields', () {
      final m = Market.fromJson(marketJson());
      expect(m.currenciesLine, 'BWP, USD, ZAR · Africa/Gaborone');
      expect(m.live, isFalse);
      expect(m.defaultPackageCode, 'BASIC');
      final empty = Market.fromJson(const {});
      expect(empty.code, '');
      expect(empty.status, 'PLANNED');
      expect(empty.extraCurrencies, isEmpty);
      expect(Readiness.fromJson(null).ready, isFalse);
      final r = Readiness.fromJson(detailJson()['readiness']);
      expect(r.problems, ['No listing package yet']);
      expect(r.warnings, ['No legal documents yet']);
      expect(marketStatusLabel('ACTIVE'), 'Live');
      expect(marketStatusLabel('OTHER_STATE'), 'Other state');
      expect(marketStatusTone('PLANNED'), Tone.info);
      expect(marketStatusTone('ACTIVE'), Tone.success);
      expect(marketStatusTone('SUSPENDED'), Tone.neutral);
      expect(splitCurrencies('usd, zar  gbp,'), ['USD', 'ZAR', 'GBP']);
      expect(
        const MarketFields(
          name: ' Botswana ',
          currencyCode: 'bwp',
          extraCurrencies: '',
          timezone: 'Africa/Gaborone',
          defaultPackageCode: '',
          notice: '',
        ).toJson(),
        {
          'name': 'Botswana',
          'currency_code': 'BWP',
          'extra_currencies': <String>[],
          'timezone': 'Africa/Gaborone',
          'default_package_code': '',
          'notice': '',
        },
      );
    });
  });

  group('reference data', () {
    test('reads sets and rows, sorts, counts and suggests codes', () {
      final set = ReferenceSet.fromJson(setsJson['sets']![1]);
      expect(set.marketBound, isTrue);
      expect(set.parentSet, 'cities');
      expect(set.label, 'Suburbs');
      expect(ReferenceSet.fromJson(const {}).creatable, isFalse);
      expect(referenceSetLabel('garden_rooms'), 'Garden rooms');
      expect(referenceSetLabel(''), '');
      final row = ReferenceRow.fromJson(rowJson('flat', 'Flat', market: 'ZW'));
      expect(row.marketCode, 'ZW');
      final empty = ReferenceRow.fromJson(const {});
      expect(empty.active, isTrue);
      expect(empty.sortOrder, 0);
      final rows = sortRows([
        ReferenceRow.fromJson(rowJson('b', 'Bravo', order: 2)),
        ReferenceRow.fromJson(rowJson('a', 'Alpha', order: 2)),
        ReferenceRow.fromJson(rowJson('c', 'Charlie', order: 1, active: false)),
      ]);
      expect([for (final r in rows) r.code], ['c', 'a', 'b']);
      expect(rowCountText(rows), '3 rows · 1 inactive');
      expect(rowCountText(rows.sublist(1, 2)), '1 row');
      expect(
        suggestCode('  Garden Flat (São Paulo)! '),
        'garden-flat-sao-paulo',
      );
      expect(suggestCode('a' * 79 + ' b'), 'a' * 79);
      expect(checkLabel(' '), 'Write the label people see.');
      expect(checkLabel('Flat'), isNull);
      expect(checkCode(''), 'Write a code, for example garden-flat.');
      expect(checkCode('Bad--code'), startsWith('Use lower-case letters'));
      expect(checkCode('garden-flat'), isNull);
      expect(checkPosition(''), isNull);
      expect(checkPosition('-12'), isNull);
      expect(checkPosition('1.5'), 'Use a whole number, for example 10.');
      ApiFailure f(String code) =>
          ApiFailure(status: 400, code: code, message: 'API words');
      expect(referenceMessage(f('REFERENCE_ITEM_EXISTS')), startsWith('A row'));
      expect(
        referenceMessage(f('REFERENCE_SET_NOT_EXTENSIBLE')),
        startsWith('Rows cannot be added'),
      );
      expect(
        referenceMessage(f('REFERENCE_MARKET_FORBIDDEN')),
        'You can only change the rows of your own market.',
      );
      expect(referenceMessage(f('RATE_LIMITED')), startsWith('That was a lot'));
      expect(referenceMessage(f('OTHER')), 'API words');
      expect(
        referenceFieldErrors(
          const ApiFailure(
            status: 422,
            code: 'VALIDATION_FAILED',
            message: 'x',
            fields: {'label': 'must be shorter', 'code': 'Taken.'},
          ),
        ),
        {'label': 'Label must be shorter.', 'code': 'Taken.'},
      );
    });
  });

  group('legal data', () {
    test('reads versions and words their state', () {
      final v = LegalVersion.fromJson(legalJson(status: 'PUBLISHED'));
      expect(v.displayTitle, 'Terms and Conditions');
      expect(v.publishedBy!.name, 'Tendai');
      expect(v.isDraft, isFalse);
      final empty = LegalVersion.fromJson(const {'kind': 'EULA'});
      expect(empty.displayTitle, 'End User Licence Agreement');
      expect(empty.marketCode, 'GLOBAL');
      expect(empty.createdBy.name, '');
      expect(empty.publishedBy, isNull);
      expect(legalKindLabel('OTHER_DOC'), 'Other doc');
      expect(legalMarketLabel('GLOBAL', (_) => null), 'Every country (GLOBAL)');
      expect(legalMarketLabel('', (_) => null), 'Every country (GLOBAL)');
      expect(legalMarketLabel('ZW', (_) => 'Zimbabwe'), 'Zimbabwe (ZW)');
      expect(legalMarketLabel('XX', (_) => null), 'XX');
      final now = DateTime.utc(2026, 6, 1);
      expect(legalStatusInfo('DRAFT', '', now: now).label, 'Draft');
      expect(
        legalStatusInfo('PUBLISHED', '2027-01-01T00:00:00Z', now: now).label,
        'Scheduled',
      );
      expect(
        legalStatusInfo('PUBLISHED', '2026-01-01T00:00:00Z', now: now).label,
        'Published',
      );
      expect(legalStatusInfo('RETIRED', '', now: now).tone, Tone.neutral);
      expect(legalStatusInfo('ODD', '', now: now).label, 'Odd');
      expect(legalWhen('2027-01-01T00:00:00Z'), '1 January 2027, 00:00 UTC');
      expect(legalWhen('soon'), 'soon');
      expect(legalInputTime('2027-03-05T14:07:00Z'), '2027-03-05 14:07');
      expect(legalInputTime('x'), '');
      expect(legalSendTime('2027-03-05 14:07'), '2027-03-05T14:07:00Z');
      expect(legalSendTime('2027-03-05T14:07:30Z'), '2027-03-05T14:07:00Z');
      expect(legalSendTime('2027-02-30 10:00'), isNull);
      expect(legalSendTime('2027-13-01 10:00'), isNull);
      expect(legalSendTime('tomorrow'), isNull);
      expect(legalParagraphs('One\nline\n\n \n\nTwo  '), ['One\nline', 'Two']);
    });

    test('checks a draft', () {
      LegalDraft draft({
        String kind = 'TERMS',
        String market = 'GLOBAL',
        String version = '2027-01-01',
        String effective = '2027-01-01 00:00',
        String body = 'Text',
        String summary = '',
      }) => LegalDraft(
        kind: kind,
        marketCode: market,
        version: version,
        effective: effective,
        body: body,
        summary: summary,
        requiresReacceptance: false,
        draftNotice: true,
      );
      expect(checkLegalDraft(draft()), isEmpty);
      expect(checkLegalDraft(draft(market: 'zw')), isEmpty);
      final bad = checkLegalDraft(
        draft(
          kind: 'NOPE',
          market: 'GLOBALS',
          version: '',
          effective: '',
          body: ' ',
          summary: 'x' * 2001,
        ),
      );
      expect(bad, {
        'kind': 'Choose which document this is.',
        'market_code': 'Choose GLOBAL or a country.',
        'version':
            'Enter a version, for example the date it takes effect: '
            '2027-01-01.',
        'effective_from': 'Enter when this version takes effect.',
        'body_markdown': 'Enter the text of the document.',
        'summary_of_changes': 'Use 2000 characters or fewer.',
      });
      expect(
        checkLegalDraft(draft(version: 'x' * 33))['version'],
        'Use 32 characters or fewer.',
      );
      expect(
        checkLegalDraft(draft(version: 'versión'))['version'],
        'Use letters, digits and simple punctuation only.',
      );
      expect(
        checkLegalDraft(draft(effective: 'soon'))['effective_from'],
        'Enter a date and time.',
      );
      expect(
        checkLegalDraft(draft(body: 'x' * 200001))['body_markdown'],
        'Use 200,000 characters or fewer.',
      );
      expect(
        checkLegalDraft(draft(body: 'Hi <b>there</b>'))['body_markdown'],
        'Remove the HTML tags: use Markdown only.',
      );
      expect(
        checkLegalDraft(draft(body: 'a <!-- b'))['body_markdown'],
        'Remove the HTML tags: use Markdown only.',
      );
      expect(checkLegalDraft(draft(body: '1 < 2 and 3 > 2')), isEmpty);
      expect(draft().createJson(), {
        'kind': 'TERMS',
        'market_code': 'GLOBAL',
        'lang': 'en',
        'version': '2027-01-01',
        'effective_from': '2027-01-01T00:00:00Z',
        'body_markdown': 'Text',
        'summary_of_changes': '',
        'requires_reacceptance': false,
        'draft_notice': true,
      });
    });
  });

  group('lease template data', () {
    test('reads templates, events and variables', () {
      final t = LeaseTemplate.fromJson(
        templateJson(
          review: {
            'reviewer_name': 'Ann Lawyer',
            'organisation': 'Sample Firm',
            'reviewed_on': '2026-10-01',
          },
        ),
      );
      expect(t.sections, hasLength(2));
      expect(t.optionalClauses.single.code, 'PETS_ALLOWED');
      expect(t.legalReview!.reviewerName, 'Ann Lawyer');
      expect(isSampleReview(t.legalReview), isTrue);
      expect(isSampleReview(null), isTrue);
      expect(
        isSampleReview(
          const LegalReview(
            reviewerName: 'Ann',
            organisation: 'Firm',
            reviewedOn: '2026-10-01',
            note: 'Samples welcome',
          ),
        ),
        isFalse,
      );
      final empty = LeaseTemplate.fromJson(const {});
      expect(empty.isDraft, isTrue);
      expect(empty.canEdit, isTrue);
      expect(empty.legalReview, isNull);
      expect(LeaseTemplateEvent.fromJson(const {}).actorName, '');
      expect(LeaseVariable.fromJson(const {}).name, '');
      expect(LegalReview.fromJson(const {}).note, isNull);
      expect(
        const LegalReview(
          reviewerName: 'A',
          organisation: 'B',
          reviewedOn: '2026-10-01',
          note: '',
        ).toJson(),
        {
          'reviewer_name': 'A',
          'organisation': 'B',
          'reviewed_on': '2026-10-01',
        },
      );
      expect(leaseKindLabel('COMMERCIAL'), 'Commercial');
      expect(leaseKindLabel('HOLIDAY_LET'), 'Holiday let');
      expect(templateStatus('APPROVED').label, 'Approved');
      expect(templateStatus('RETIRED').tone, Tone.warning);
      expect(templateStatus('ODD').label, 'Odd');
      expect(templateEventLabel('NEW_VERSION'), 'New version started');
      expect(templateEventLabel('SENT_OUT'), 'Sent out');
    });

    test('checks templates, placeholders and reviews', () {
      const vars = {'tenant_name', 'rent'};
      expect(checkPlaceholders('Hi {{ tenant_name }}', vars), isNull);
      expect(
        checkPlaceholders('{{pet}}', vars),
        '{{pet}} is not a variable a template can use.',
      );
      expect(
        checkPlaceholders('{{pet}} {{car}} {{pet}}', vars),
        '{{pet}}, {{car}} are not variables a template can use.',
      );
      expect(checkPlaceholders('{{rent', vars), startsWith('A {{ or }}'));
      expect(
        checkPlaceholders('a < b', vars),
        'Use plain text: < and > are not allowed.',
      );
      TemplateDraft draft({
        String market = 'ZW',
        String name = 'Lease',
        String description = '',
        List<TemplateSection>? sections,
        List<TemplateClause> clauses = const [],
      }) => TemplateDraft(
        marketCode: market,
        name: name,
        leaseKind: 'RESIDENTIAL',
        description: description,
        sections: sections ?? [(heading: 'Parties', text: 'Us.')],
        clauses: clauses,
      );
      expect(checkTemplate(draft(), vars), isEmpty);
      expect(
        checkTemplate(
          draft(
            market: '',
            name: '',
            description: 'x' * 1001,
            sections: const [],
          ),
          vars,
        ),
        {
          'market_code': 'Choose the country the template is for.',
          'name': 'Give the template a name.',
          'description': 'Use 1000 characters or fewer.',
          'sections': 'Add at least one section.',
        },
      );
      expect(
        checkTemplate(draft(name: 'x' * 121), vars)['name'],
        'Use 120 characters or fewer.',
      );
      expect(
        checkTemplate(
          draft(
            sections: [for (var i = 0; i < 61; i++) (heading: 'H', text: 'T')],
          ),
          vars,
        )['sections'],
        'At most 60 sections.',
      );
      final sectionErrors = checkTemplate(
        draft(
          sections: [
            (heading: '', text: ''),
            (heading: 'x' * 201, text: 'x' * 10001),
            (heading: '{{pet}}', text: '<b>'),
          ],
        ),
        vars,
      );
      expect(sectionErrors, {
        'sections[0].heading': 'Give the section a heading.',
        'sections[0].text': "Write the section's text.",
        'sections[1].heading': 'Use 200 characters or fewer.',
        'sections[1].text': 'Use 10000 characters or fewer.',
        'sections[2].heading': '{{pet}} is not a variable a template can use.',
        'sections[2].text': 'Use plain text: < and > are not allowed.',
      });
      final clauseErrors = checkTemplate(
        draft(
          clauses: [
            (code: 'PETS', title: 'Pets', text: 'Yes'),
            (code: 'PETS', title: '', text: ''),
            (code: 'pets', title: 'T', text: '{{x}}'),
            for (var i = 0; i < 28; i++) (code: 'C$i', title: 'T', text: 'X'),
          ],
        ),
        vars,
      );
      expect(clauseErrors['optional_clauses'], 'At most 30 optional clauses.');
      expect(
        clauseErrors['optional_clauses[1].code'],
        'Each clause needs its own code.',
      );
      expect(
        clauseErrors['optional_clauses[1].title'],
        'Give the clause a title.',
      );
      expect(clauseErrors['optional_clauses[1].text'], 'Write the clause.');
      expect(
        clauseErrors['optional_clauses[2].code'],
        startsWith('Capital letters, digits and _'),
      );
      expect(
        clauseErrors['optional_clauses[2].text'],
        '{{x}} is not a variable a template can use.',
      );
      expect(draft().createJson()['market_code'], 'ZW');
      expect(draft().editJson().containsKey('market_code'), isFalse);

      final today = DateTime.utc(2026, 11, 20);
      expect(
        checkLegalReview(
          reviewer: '',
          organisation: '',
          reviewedOn: '',
          note: 'x' * 2001,
          today: today,
        ),
        {
          'reviewer_name':
              'Enter the name of the lawyer who reviewed the wording.',
          'organisation': 'Enter their firm or organisation.',
          'reviewed_on': 'Enter the day of the review.',
          'note': 'Use 2000 characters or fewer.',
        },
      );
      Map<String, String> day(String d) => checkLegalReview(
        reviewer: 'A',
        organisation: 'B',
        reviewedOn: d,
        note: '',
        today: today,
      );
      expect(day('2026-11-20'), isEmpty);
      expect(day('2026-02-30')['reviewed_on'], 'Enter a date like 2026-11-01.');
      expect(
        day('2026-11-21')['reviewed_on'],
        'The review cannot be in the future.',
      );
      ApiFailure f(String code) =>
          ApiFailure(status: 409, code: code, message: 'API words');
      expect(
        templateMessage(f('LEASE_TEMPLATE_NOT_FOUND')),
        'We could not find that template.',
      );
      expect(
        templateMessage(f('LEASE_TEMPLATE_DRAFT_EXISTS')),
        startsWith('This template already has a draft'),
      );
      expect(
        templateMessage(f('LEASE_TEMPLATE_NOT_EDITABLE')),
        'A retired template cannot be changed.',
      );
      expect(
        templateMessage(f('LEASE_TEMPLATE_STATE_CONFLICT')),
        startsWith('Only a draft'),
      );
      expect(templateMessage(f('RATE_LIMITED')), startsWith('That was a lot'));
      expect(templateMessage(f('OTHER')), isNull);
    });
  });

  group('shared', () {
    test('own markets come from the overview, or none', () async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/overview': (_) => overview(['ZW', 'BW']),
        },
        roles: ['MARKET_ADMIN'],
      );
      expect(await ownMarketCodes(test.services.adminPortal.api), ['BW', 'ZW']);
      final none = await adminSignedIn({}, roles: ['MARKET_ADMIN']);
      expect(await ownMarketCodes(none.services.adminPortal.api), isEmpty);
      expect(failureOutcome(Exception()).message, startsWith('Something'));
      expect(
        failureOutcome(
          const ApiFailure(
            status: 500,
            code: 'X',
            message: 'Oops',
            traceId: 't',
          ),
        ).detail,
        'Reference: t',
      );
    });
  });

  group('countries', () {
    testWidgets('lists, filters, finds and opens a country', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/markets': (req) => {
          'items': [
            if (req.url.queryParameters['status'] != 'ACTIVE') marketJson(),
            marketJson(code: 'ZW', name: 'Zimbabwe', status: 'ACTIVE'),
          ],
        },
        'GET /v1/admin/markets/BW': (_) => detailJson(),
      });
      await pumpTall(tester, test, const AdminMarketsScreen());
      expect(find.text('Botswana (BW)'), findsOneWidget);
      expect(find.text('Zimbabwe (ZW)'), findsOneWidget);
      expect(find.text('BWP, USD, ZAR · Africa/Gaborone'), findsWidgets);
      expect(textIn('market-ZW', 'Live'), findsOneWidget);
      expect(textIn('market-BW', 'Planned'), findsOneWidget);

      await enter(tester, key('market-find'), 'zim');
      expect(find.text('Botswana (BW)'), findsNothing);
      await enter(tester, key('market-find'), 'zw');
      expect(find.text('Botswana (BW)'), findsNothing);
      expect(find.text('Zimbabwe (ZW)'), findsOneWidget);
      await enter(tester, key('market-find'), '');

      await tapShown(tester, key('market-status-ACTIVE'));
      expect(sent(test, 'GET', '/v1/admin/markets').last.url.queryParameters, {
        'status': 'ACTIVE',
      });
      expect(find.text('Botswana (BW)'), findsNothing);
      await tapShown(tester, key('market-status-all'));
      expect(sent(test, 'GET', '/v1/admin/markets').last.url.query, '');

      await tapShown(tester, key('market-BW'));
      expect(find.byType(AdminMarketScreen), findsOneWidget);
      expect(find.text('Before it can go live'), findsOneWidget);
      expect(find.text('• No listing package yet'), findsOneWidget);
      expect(find.text('• No legal documents yet'), findsOneWidget);
      final before = sent(test, 'GET', '/v1/admin/markets').length;
      await goBack(tester);
      expect(sent(test, 'GET', '/v1/admin/markets').length, before + 1);
    });

    testWidgets('a failed list is tried again; others have no access', (
      tester,
    ) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/markets': (_) =>
            ++calls == 1 ? failure(500, 'INTERNAL') : {'items': <Object>[]},
      });
      await pumpTall(tester, test, const AdminMarketsScreen());
      expect(find.text('API says INTERNAL'), findsOneWidget);
      await tapShown(tester, key('admin-retry'));
      expect(find.text('API says INTERNAL'), findsNothing);
      expect(calls, 2);

      final other = await adminSignedIn({}, roles: ['FINANCE_ADMIN']);
      await pumpTall(tester, other, const AdminMarketsScreen());
      expect(
        find.text('You do not have access to the countries'),
        findsOneWidget,
      );
      expect(
        find.text(
          'It is for Super Administrators, Platform Administrators and Market '
          'Administrators.',
        ),
        findsOneWidget,
      );
      expect(sent(other, 'GET', '/v1/admin/markets'), isEmpty);
    });

    testWidgets('adds a country: field errors, a problem, then success', (
      tester,
    ) async {
      var answer = 0;
      final test = await adminSignedIn(
        {
          'GET /v1/admin/markets': (_) => {'items': <Object>[]},
          'POST /v1/admin/markets': (_) => switch (++answer) {
            1 => failure(422, 'VALIDATION_FAILED', fields: {'code': 'Taken.'}),
            2 => failure(500, 'INTERNAL'),
            _ => {'market': marketJson(code: 'NA', name: 'Namibia')},
          },
          'GET /v1/admin/markets/NA': (_) => {
            'market': marketJson(code: 'NA', name: 'Namibia'),
            'readiness': {'ready': true, 'problems': [], 'warnings': []},
          },
        },
        roles: ['MARKET_ADMIN'],
      );
      await pumpTall(tester, test, const AdminMarketsScreen());
      await enter(tester, key('market-new-code'), 'na');
      await enter(tester, key('market-new-name'), ' Namibia ');
      await enter(tester, key('market-new-currency'), 'nad');
      await enter(tester, key('market-new-zone'), 'Africa/Windhoek');
      await tapShown(tester, key('market-create'));
      expect(find.text('Taken.'), findsOneWidget);
      expect(bodyOf(sent(test, 'POST', '/v1/admin/markets').single), {
        'code': 'NA',
        'name': 'Namibia',
        'currency_code': 'NAD',
        'timezone': 'Africa/Windhoek',
      });
      await tapShown(tester, key('market-create'));
      expect(find.text('API says INTERNAL'), findsOneWidget);
      expect(find.text('Reference: trace-1'), findsOneWidget);
      await tapShown(tester, key('market-create'));
      expect(find.byType(AdminMarketScreen), findsOneWidget);
      expect(find.text('Ready to go live'), findsOneWidget);
      expect(find.text('Namibia (NA)'), findsOneWidget);
    });

    testWidgets('saves, goes live and suspends', (tester) async {
      var status = 'PLANNED';
      var goLive = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/markets/BW': (_) => detailJson(status: status),
        'PATCH /v1/admin/markets/BW': (req) {
          final body = bodyOf(req);
          if (body.containsKey('status')) {
            if (body['status'] == 'ACTIVE' && ++goLive == 1) {
              return failure(
                422,
                'MARKET_NOT_READY',
                fields: {'packages': 'Add a listing package.'},
              );
            }
            status = body['status'] as String;
            return status == 'SUSPENDED'
                ? <String, dynamic>{}
                : detailJson(status: status, ready: true);
          }
          if (body['timezone'] == 'Mars/Base') {
            return failure(
              422,
              'VALIDATION_FAILED',
              fields: {'timezone': 'Not a time zone.'},
            );
          }
          return detailJson(status: status);
        },
      });
      await pumpTall(tester, test, const AdminMarketScreen(code: 'BW'));
      expect(find.text('Botswana (BW)'), findsOneWidget);

      await enter(tester, key('market-extra'), 'usd, zar gbp');
      await enter(tester, key('market-notice'), '');
      await tapShown(tester, key('market-save'));
      expect(find.text('Saved.'), findsOneWidget);
      expect(bodyOf(sent(test, 'PATCH', '/v1/admin/markets/BW').last), {
        'name': 'Botswana',
        'currency_code': 'BWP',
        'extra_currencies': ['USD', 'ZAR', 'GBP'],
        'timezone': 'Africa/Gaborone',
        'default_package_code': 'BASIC',
        'notice': '',
      });

      await enter(tester, key('market-zone'), 'Mars/Base');
      await tapShown(tester, key('market-save'));
      expect(find.text('Not a time zone.'), findsOneWidget);

      await tapShown(tester, key('market-go-live'));
      expect(
        find.text('This country is not ready to go live.'),
        findsOneWidget,
      );
      expect(find.text('• Add a listing package.'), findsOneWidget);
      await tapShown(tester, key('market-go-live'));
      expect(find.text('Botswana is live.'), findsOneWidget);
      expect(bodyOf(sent(test, 'PATCH', '/v1/admin/markets/BW').last), {
        'status': 'ACTIVE',
      });
      expect(find.text('Ready to go live'), findsOneWidget);
      expect(key('market-go-live'), findsNothing);

      await tapShown(tester, key('market-suspend'));
      expect(
        find.text('Botswana is suspended and hidden from the public.'),
        findsOneWidget,
      );
      expect(key('market-go-live'), findsOneWidget);
    });

    testWidgets('a status change that fails shows the API words', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/admin/markets/BW': (_) => detailJson(status: 'ACTIVE'),
        'PATCH /v1/admin/markets/BW': (_) => failure(409, 'CONFLICT'),
      });
      await pumpTall(tester, test, const AdminMarketScreen(code: 'BW'));
      await tapShown(tester, key('market-suspend'));
      expect(find.text('API says CONFLICT'), findsOneWidget);
      await tapShown(tester, key('market-packages'));
      expect(find.text('Package overrides'), findsWidgets);
      await goBack(tester);
      await tapShown(tester, key('market-legal'));
      expect(find.byType(AdminLegalScreen), findsOneWidget);
    });

    testWidgets('a failed country load is tried again', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/markets/BW': (_) =>
            ++calls == 1 ? failure(404, 'NOT_FOUND') : detailJson(),
      });
      await pumpTall(tester, test, const AdminMarketScreen(code: 'BW'));
      expect(find.text('API says NOT_FOUND'), findsOneWidget);
      await tapShown(tester, key('admin-retry'));
      expect(find.text('Botswana (BW)'), findsOneWidget);
      final other = await adminSignedIn({}, roles: ['SUPPORT']);
      await pumpTall(tester, other, const AdminMarketScreen(code: 'BW'));
      expect(
        find.text('You do not have access to the countries'),
        findsOneWidget,
      );
    });
  });

  group('reference data page', () {
    testWidgets('chooses a set, edits, deactivates and reactivates rows', (
      tester,
    ) async {
      var deactivate = 0;
      var reactivate = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/reference': (_) => setsJson,
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/reference/property_types': (_) => {
          'set': 'property_types',
          'items': [
            rowJson('house', 'House', order: 20, description: 'A whole house'),
            rowJson('flat', 'Flat', order: 10),
            rowJson('hut', 'Hut', order: 30, active: false),
          ],
        },
        'PATCH /v1/admin/reference/property_types/flat': (req) =>
            bodyOf(req)['label'] == 'Taken'
            ? failure(
                422,
                'VALIDATION_FAILED',
                fields: {'label': 'is already used'},
              )
            : {'item': rowJson('flat', 'Apartment', order: 5)},
        'POST /v1/admin/reference/property_types/house/deactivate': (_) =>
            switch (++deactivate) {
              1 => failure(403, 'REFERENCE_MARKET_FORBIDDEN'),
              2 => {'item': rowJson('house', 'House', active: false)},
              _ => failure(404, 'REFERENCE_ITEM_NOT_FOUND'),
            },
        'POST /v1/admin/reference/property_types/hut/reactivate': (_) =>
            ++reactivate == 1
            ? {'item': rowJson('hut', 'Hut')}
            : failure(429, 'RATE_LIMITED'),
      });
      await pumpTall(tester, test, const AdminReferenceScreen());
      expect(find.text('Choose a set to see its rows'), findsOneWidget);
      await tapShown(tester, key('reference-set'));
      expect(find.text('Rows can be added'), findsOneWidget);
      expect(find.text('Relabel and reorder only'), findsOneWidget);
      await tester.tap(find.text('Property types').last);
      await settle(tester);
      expect(find.text('3 rows · 1 inactive'), findsOneWidget);
      expect(find.text('Code flat · position 10'), findsOneWidget);
      expect(find.text('A whole house'), findsOneWidget);
      expect(textIn('reference-row-hut', 'Inactive'), findsOneWidget);
      final titles = tester
          .widgetList<AdminSection>(find.byType(AdminSection))
          .map((s) => s.title)
          .toList();
      expect(titles.take(3), ['Flat', 'House', 'Hut']);
      expect(key('reference-add'), findsOneWidget);

      // Edit: nothing changed closes it without a request.
      await tapShown(tester, key('reference-edit-open-flat'));
      expect(
        find.text(
          'The code (flat) never changes: listings and profiles keep using it.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, key('reference-edit-save'));
      expect(key('reference-edit-label'), findsNothing);
      expect(
        sent(test, 'PATCH', '/v1/admin/reference/property_types/flat'),
        isEmpty,
      );

      await tapShown(tester, key('reference-edit-open-flat'));
      await enter(tester, key('reference-edit-label'), ' ');
      await enter(tester, key('reference-edit-position'), 'x');
      await tapShown(tester, key('reference-edit-save'));
      expect(find.text('Write the label people see.'), findsOneWidget);
      expect(find.text('Use a whole number, for example 10.'), findsOneWidget);
      await enter(tester, key('reference-edit-label'), 'Taken');
      await enter(tester, key('reference-edit-position'), '10');
      await tapShown(tester, key('reference-edit-save'));
      expect(find.text('Label is already used.'), findsOneWidget);
      await enter(tester, key('reference-edit-label'), 'Apartment');
      await enter(tester, key('reference-edit-position'), '5');
      await tapShown(tester, key('reference-edit-save'));
      expect(
        bodyOf(
          sent(test, 'PATCH', '/v1/admin/reference/property_types/flat').last,
        ),
        {'label': 'Apartment', 'sort_order': 5},
      );
      expect(find.text('“Apartment” was saved.'), findsOneWidget);

      // The edit form for a row with a description, then cancel.
      await tapShown(tester, key('reference-edit-open-house'));
      expect(key('reference-edit-description'), findsOneWidget);
      await tapShown(tester, key('reference-edit-cancel'));
      expect(key('reference-edit-description'), findsNothing);

      // Deactivate: an error stays in the dialog, then success.
      await tapShown(tester, key('reference-deactivate-house'));
      expect(find.text('Deactivate “House”?'), findsOneWidget);
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text('You can only change the rows of your own market.'),
        findsOneWidget,
      );
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text(
          '“House” is no longer offered. Listings and profiles that use it '
          'keep it.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, key('reference-deactivate-house'));
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text(
          'That row could not be found. The list has been loaded again.',
        ),
        findsOneWidget,
      );

      await tapShown(tester, key('reference-reactivate-hut'));
      expect(find.text('“Hut” is offered again.'), findsOneWidget);
      await tapShown(tester, key('reference-reactivate-hut'));
      expect(
        find.text(
          'That was a lot of changes at once. Please wait a minute and try '
          'again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('adds a row: checks, suggestions, errors and success', (
      tester,
    ) async {
      var adds = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/reference': (_) => setsJson,
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/reference/suburbs': (req) => {
          'set': 'suburbs',
          'items': req.url.queryParameters['market'] == 'ZW'
              ? [
                  rowJson(
                    'avondale',
                    'Avondale',
                    market: 'ZW',
                    parent: 'harare',
                  ),
                ]
              : <Object>[],
        },
        'GET /v1/admin/reference/cities': (_) => {
          'set': 'cities',
          'items': [
            rowJson('harare', 'Harare', market: 'ZW'),
            rowJson('old-town', 'Old Town', market: 'ZW', active: false),
          ],
        },
        'POST /v1/admin/reference/suburbs': (_) => switch (++adds) {
          1 => failure(409, 'REFERENCE_ITEM_EXISTS'),
          2 => failure(
            422,
            'VALIDATION_FAILED',
            fields: {'market_code': 'Country is not served.'},
          ),
          3 => failure(422, 'REFERENCE_SET_NOT_EXTENSIBLE'),
          _ => {'item': rowJson('borrowdale', 'Borrowdale', market: 'ZW')},
        },
      });
      await pumpTall(tester, test, const AdminReferenceScreen());
      await pick(tester, key('reference-set'), 'Suburbs');
      expect(
        find.text('Choose a country above to add a row to suburbs.'),
        findsOneWidget,
      );
      expect(find.text('No rows here'), findsOneWidget);
      expect(key('reference-add'), findsNothing);
      await pick(tester, key('reference-market'), 'Zimbabwe');
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/reference/suburbs',
        ).last.url.queryParameters,
        {'market': 'ZW'},
      );
      expect(
        sent(
          test,
          'GET',
          '/v1/admin/reference/cities',
        ).last.url.queryParameters,
        {'market': 'ZW'},
      );
      expect(
        find.text('Code avondale · position 10 · belongs to Harare'),
        findsOneWidget,
      );
      expect(textIn('reference-row-avondale', 'ZW'), findsOneWidget);
      expect(
        find.text(
          'It is offered on the site at once for Zimbabwe. Rows are never '
          'deleted; you can deactivate one later.',
        ),
        findsOneWidget,
      );

      await tapShown(tester, key('reference-add-submit'));
      expect(find.text('Write the label people see.'), findsOneWidget);
      expect(
        find.text('Write a code, for example garden-flat.'),
        findsOneWidget,
      );
      expect(find.text('Choose what this row belongs to.'), findsOneWidget);

      await enter(tester, key('reference-add-label'), 'Borrowdale Brooke');
      expect(
        tester.widget<TextField>(key('reference-add-code')).controller!.text,
        'borrowdale-brooke',
      );
      await enter(tester, key('reference-add-code'), 'borrowdale');
      await enter(tester, key('reference-add-label'), 'Borrowdale');
      expect(
        tester.widget<TextField>(key('reference-add-code')).controller!.text,
        'borrowdale',
      );
      await tapShown(tester, key('reference-add-parent'));
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Old Town · ZW'),
        ),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Harare · ZW'),
        ),
      );
      await settle(tester);
      await enter(tester, key('reference-add-position'), '7');

      await tapShown(tester, key('reference-add-submit'));
      expect(
        find.text(
          'A row with that code already exists. If it is inactive, reactivate '
          'it instead.',
        ),
        findsOneWidget,
      );
      expect(bodyOf(sent(test, 'POST', '/v1/admin/reference/suburbs').first), {
        'code': 'borrowdale',
        'label': 'Borrowdale',
        'sort_order': 7,
        'market_code': 'ZW',
        'parent_code': 'harare',
      });
      await tapShown(tester, key('reference-add-submit'));
      expect(find.text('Country is not served.'), findsOneWidget);
      await tapShown(tester, key('reference-add-submit'));
      expect(
        find.text(
          'Rows cannot be added to this set. You can relabel, reorder or '
          'deactivate them.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, key('reference-add-submit'));
      expect(find.text('“Borrowdale” was added.'), findsOneWidget);
    });

    testWidgets('a Content Administrator adds a Tradesmen service under its '
        'category', (tester) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/reference': (_) => {
            'sets': [
              {
                'set': 'service_categories',
                'creatable': true,
                'market_bound': false,
                'parent_set': null,
              },
              {
                'set': 'service_trades',
                'creatable': true,
                'market_bound': false,
                'parent_set': 'service_categories',
              },
            ],
          },
          'GET /v1/countries': (_) => countries,
          'GET /v1/admin/reference/service_categories': (_) => {
            'set': 'service_categories',
            'items': [rowJson('plumbing-services', 'Plumbing Services')],
          },
          'GET /v1/admin/reference/service_trades': (_) => {
            'set': 'service_trades',
            'items': [
              rowJson('plumbing', 'Plumbing', parent: 'plumbing-services'),
            ],
          },
          'POST /v1/admin/reference/service_trades': (_) => {
            'item': rowJson('geysers', 'Geysers', parent: 'plumbing-services'),
          },
        },
        roles: ['CONTENT_ADMIN'],
      );
      await pumpTall(tester, test, const AdminReferenceScreen());
      await pick(tester, key('reference-set'), 'Tradesmen services');
      expect(
        find.text('Code plumbing · position 10 · belongs to Plumbing Services'),
        findsOneWidget,
      );
      expect(
        find.textContaining('These rows belong to no country'),
        findsNothing,
      );
      await enter(tester, key('reference-add-label'), 'Geysers');
      await tapShown(tester, key('reference-add-submit'));
      expect(find.text('Choose what this row belongs to.'), findsOneWidget);
      await tapShown(tester, key('reference-add-parent'));
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Plumbing Services'),
        ),
      );
      await settle(tester);
      await tapShown(tester, key('reference-add-submit'));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/reference/service_trades').single,
        )['parent_code'],
        'plumbing-services',
      );
      expect(find.text('“Geysers” was added.'), findsOneWidget);
    });

    testWidgets('a Market Administrator changes only its own rows', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/overview': (_) => overview(['BW']),
          'GET /v1/admin/reference': (_) => setsJson,
          'GET /v1/countries': (_) => countries,
          'GET /v1/admin/reference/deal_types': (_) => {
            'set': 'deal_types',
            'items': [rowJson('sale', 'For sale')],
          },
          'GET /v1/admin/reference/suburbs': (_) => {
            'set': 'suburbs',
            'items': [
              rowJson('gab', 'Gaborone West', market: 'BW'),
              rowJson('avondale', 'Avondale', market: 'ZW'),
            ],
          },
          'GET /v1/admin/reference/cities': (_) => {'items': <Object>[]},
        },
        roles: ['MARKET_ADMIN'],
      );
      await pumpTall(tester, test, const AdminReferenceScreen());
      expect(find.text('You can change the rows of BW only.'), findsOneWidget);
      await pick(tester, key('reference-set'), 'Deal types');
      expect(
        find.textContaining('The codes of this set decide how the site works'),
        findsOneWidget,
      );
      expect(
        find.text('Shared by every country: you cannot change it.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('These rows belong to no country'),
        findsOneWidget,
      );
      expect(key('reference-add'), findsNothing);

      await pick(tester, key('reference-set'), 'Suburbs');
      await tapShown(tester, key('reference-market'));
      final names = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Text),
            ),
          )
          .map((t) => t.data)
          .where(
            (t) => t == 'Botswana' || t == 'South Africa' || t == 'Zimbabwe',
          )
          .toList();
      expect(names.first, 'Botswana');
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Zimbabwe'),
        ),
      );
      await settle(tester);
      expect(key('reference-add'), findsNothing);
      expect(key('reference-edit-open-gab'), findsOneWidget);
      expect(key('reference-edit-open-avondale'), findsNothing);
      await pick(tester, key('reference-market'), 'Botswana');
      expect(key('reference-add'), findsOneWidget);
    });

    testWidgets('failed loads, no access and large text', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/reference': (_) =>
            ++calls == 1 ? failure(500, 'INTERNAL') : setsJson,
      });
      await pumpTall(tester, test, const AdminReferenceScreen());
      expect(find.text('API says INTERNAL'), findsOneWidget);
      await tapShown(tester, key('admin-retry'));
      expect(key('reference-set'), findsOneWidget);
      await pick(tester, key('reference-set'), 'Property types');
      expect(find.text('Not found'), findsOneWidget);

      final other = await adminSignedIn({}, roles: ['FINANCE_ADMIN']);
      await pumpTall(tester, other, const AdminReferenceScreen());
      expect(
        find.text('You do not have access to the reference data'),
        findsOneWidget,
      );

      final big = await adminSignedIn({
        'GET /v1/admin/reference': (_) => setsJson,
        'GET /v1/admin/reference/property_types': (_) => {
          'items': [rowJson('flat', 'Flat')],
        },
      });
      await pumpTall(tester, big, const AdminReferenceScreen(), textScale: 2);
      await pick(tester, key('reference-set'), 'Property types');
      await tapShown(tester, key('reference-edit-open-flat'));
      expect(tester.takeException(), isNull);
    });
  });

  group('legal documents', () {
    testWidgets('lists versions, filters them and opens one', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/legal': (req) => {
          'versions': req.url.queryParameters.isNotEmpty
              ? <Object>[]
              : [
                  legalJson(),
                  legalJson(id: 'v-2', status: 'PUBLISHED', market: 'ZW')
                    ..['body_markdown'] = null,
                ],
        },
        'GET /v1/admin/legal/v-2': (_) => {
          'version': legalJson(id: 'v-2', status: 'PUBLISHED', market: 'ZW'),
        },
      });
      await pumpTall(tester, test, const AdminLegalScreen());
      expect(
        find.text('The site still shows its own legal pages.'),
        findsOneWidget,
      );
      expect(textIn('legal-v-1', 'Draft'), findsOneWidget);
      expect(textIn('legal-v-1', 'DRAFT notice'), findsOneWidget);
      expect(textIn('legal-v-1', 'Asks to accept again'), findsOneWidget);
      expect(textIn('legal-v-2', 'Published'), findsOneWidget);
      expect(
        find.text('Version 2026-01-01 · Every country (GLOBAL) · en'),
        findsOneWidget,
      );
      expect(
        find.text('Version 2026-01-01 · Zimbabwe (ZW) · en'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Takes effect 1 January 2026, 00:00 UTC · created by Rudo · '
          'published 1 December 2025, 08:00 UTC by Tendai',
        ),
        findsOneWidget,
      );
      expect(textIn('legal-open-v-1', 'Edit'), findsOneWidget);
      expect(textIn('legal-open-v-2', 'View'), findsOneWidget);

      await pick(tester, key('legal-kind'), 'Privacy Policy');
      await pick(tester, key('legal-market'), 'Zimbabwe');
      await tapShown(tester, key('legal-status-RETIRED'));
      expect(sent(test, 'GET', '/v1/admin/legal').last.url.queryParameters, {
        'kind': 'PRIVACY',
        'market': 'ZW',
        'status': 'RETIRED',
      });
      expect(find.text('No versions match these filters'), findsOneWidget);
      await tapShown(tester, find.text('Start a draft'));
      expect(find.text('New draft'), findsOneWidget);
      await goBack(tester);

      await tapShown(tester, key('legal-status-all'));
      await pick(tester, key('legal-kind'), 'Every document');
      await pick(tester, key('legal-market'), 'Every market');
      await tapShown(tester, key('legal-open-v-2'));
      expect(find.text('Terms and Conditions 2026-01-01'), findsOneWidget);
      expect(find.text('Summary of changes'), findsOneWidget);
      expect(find.text('First paragraph.'), findsOneWidget);
      expect(
        find.text(
          'DRAFT — not reviewed. This text is a placeholder awaiting legal '
          'review and is not legal advice.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an empty list, a failed one, and no access', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/legal': (_) =>
            ++calls == 1 ? failure(500, 'INTERNAL') : {'versions': <Object>[]},
      });
      await pumpTall(tester, test, const AdminLegalScreen());
      expect(find.text('API says INTERNAL'), findsOneWidget);
      await tapShown(tester, key('admin-retry'));
      expect(find.text('No versions yet'), findsOneWidget);
      final other = await adminSignedIn({}, roles: ['PLATFORM_ADMIN']);
      await pumpTall(tester, other, const AdminLegalScreen());
      expect(
        find.text('You do not have access to the legal documents'),
        findsOneWidget,
      );
      await pumpTall(tester, other, const AdminLegalEditorScreen(id: 'v-1'));
      expect(
        find.text('You do not have access to the legal documents'),
        findsOneWidget,
      );
    });

    testWidgets('creates a draft after checking it', (tester) async {
      var creates = 0;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/legal': (_) => {'versions': <Object>[]},
        'POST /v1/admin/legal': (_) => switch (++creates) {
          1 => failure(409, 'LEGAL_VERSION_EXISTS'),
          2 => failure(
            422,
            'VALIDATION_FAILED',
            fields: {'effective_from': 'Too far ahead.'},
          ),
          3 => failure(500, 'INTERNAL'),
          _ => {'version': legalJson(id: 'v-9', market: 'ZW')},
        },
        'GET /v1/admin/legal/v-9': (_) => {
          'version': legalJson(id: 'v-9', market: 'ZW'),
        },
      });
      await pumpTall(tester, test, const AdminLegalScreen());
      await tapShown(tester, key('legal-new'));
      expect(find.text('New draft'), findsOneWidget);
      expect(find.text('DRAFT — not reviewed.'), findsOneWidget);
      await tapShown(tester, key('legal-save'));
      expect(
        find.text(
          'Enter a version, for example the date it takes effect: 2027-01-01.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Enter when this version takes effect.'),
        findsOneWidget,
      );
      expect(find.text('Enter the text of the document.'), findsOneWidget);
      expect(sent(test, 'POST', '/v1/admin/legal'), isEmpty);

      await pick(tester, key('legal-form-kind'), 'Cookie Policy');
      await pick(tester, key('legal-form-market'), 'Zimbabwe');
      await enter(tester, key('legal-form-version'), ' 2027-01-01 ');
      await enter(tester, key('legal-form-effective'), '2027-01-01 09:30');
      await enter(tester, key('legal-form-body'), '# Cookies\n\nWe use them. ');
      await enter(tester, key('legal-form-summary'), 'First version');
      await tapShown(tester, key('legal-form-reaccept'));
      await tapShown(tester, key('legal-form-draft-notice'));
      expect(find.text('DRAFT — not reviewed.'), findsNothing);
      await tapShown(tester, key('legal-tab-preview'));
      expect(find.text('# Cookies'), findsOneWidget);
      expect(find.text('We use them.'), findsOneWidget);
      await tapShown(tester, key('legal-tab-write'));

      await tapShown(tester, key('legal-save'));
      expect(
        find.text(
          'This document already has this version for this market. Use another.',
        ),
        findsOneWidget,
      );
      expect(bodyOf(sent(test, 'POST', '/v1/admin/legal').first), {
        'kind': 'COOKIES',
        'market_code': 'ZW',
        'lang': 'en',
        'version': '2027-01-01',
        'effective_from': '2027-01-01T09:30:00Z',
        'body_markdown': '# Cookies\n\nWe use them.',
        'summary_of_changes': 'First version',
        'requires_reacceptance': true,
        'draft_notice': false,
      });
      await tapShown(tester, key('legal-save'));
      expect(find.text('Too far ahead.'), findsOneWidget);
      await tapShown(tester, key('legal-save'));
      expect(find.text('API says INTERNAL'), findsOneWidget);
      await tapShown(tester, key('legal-save'));
      expect(find.byType(AdminLegalEditorScreen), findsOneWidget);
      expect(find.text('Terms and Conditions 2026-01-01'), findsOneWidget);
      expect(find.text('Save the draft'), findsOneWidget);
      final lists = sent(test, 'GET', '/v1/admin/legal').length;
      await goBack(tester);
      expect(sent(test, 'GET', '/v1/admin/legal').length, lists + 1);
    });

    testWidgets('saves, publishes and deletes a draft', (tester) async {
      var publishes = 0;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/legal/v-1': (_) => {'version': legalJson()},
        'PATCH /v1/admin/legal/v-1': (req) => {
          'version': legalJson()
            ..['version'] = bodyOf(req)['version']
            ..['requires_reacceptance'] = bodyOf(req)['requires_reacceptance'],
        },
        'POST /v1/admin/legal/v-1/publish': (_) => ++publishes == 1
            ? failure(409, 'LEGAL_VERSION_IMMUTABLE')
            : {'version': legalJson(status: 'PUBLISHED')},
        'DELETE /v1/admin/legal/v-1': (_) => <String, dynamic>{},
      });
      await pumpTall(tester, test, const AdminLegalEditorScreen(id: 'v-1'));
      expect(
        find.text('Not shown to anyone. It can still be changed or deleted.'),
        findsOneWidget,
      );
      expect(find.text('Fixed once the draft exists.'), findsOneWidget);
      expect(find.text('2026-01-01 00:00'), findsOneWidget);
      await enter(tester, key('legal-form-version'), '2026-01-02');
      expect(
        find.text(
          'You have changes that are not saved. Publishing saves them first.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, key('legal-save'));
      expect(find.text('Draft saved.'), findsOneWidget);
      expect(bodyOf(sent(test, 'PATCH', '/v1/admin/legal/v-1').single), {
        'version': '2026-01-02',
        'effective_from': '2026-01-01T00:00:00Z',
        'body_markdown': 'First paragraph.\n\nSecond paragraph.',
        'summary_of_changes': 'Clearer wording',
        'requires_reacceptance': true,
        'draft_notice': true,
      });

      await tapShown(tester, key('legal-publish'));
      expect(
        find.text('Publish Terms and Conditions version 2026-01-02?'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'It becomes current for Every country (GLOBAL) from 2026-01-01 '
          '00:00 UTC.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('It will be shown with the DRAFT notice.'),
        findsOneWidget,
      );
      await tapShown(tester, key('legal-publish-reaccept'));
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text('API says LEGAL_VERSION_IMMUTABLE Reference: trace-1'),
        findsOneWidget,
      );
      expect(
        bodyOf(
          sent(test, 'PATCH', '/v1/admin/legal/v-1').last,
        )['requires_reacceptance'],
        isFalse,
      );
      await tapShown(tester, key('dialog-confirm'));
      expect(sent(test, 'POST', '/v1/admin/legal/v-1/publish'), hasLength(2));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/legal/v-1/publish').last),
        {},
      );
      expect(key('legal-save'), findsNothing);
      expect(key('legal-retire'), findsOneWidget);

      await pumpTall(tester, test, const AdminLegalEditorScreen(id: 'v-1'));
      await tapShown(tester, key('legal-delete'));
      expect(find.text('Delete this draft?'), findsOneWidget);
      await tapShown(tester, key('dialog-confirm'));
      expect(sent(test, 'DELETE', '/v1/admin/legal/v-1'), hasLength(1));
    });

    testWidgets('retires a published version and starts the next one', (
      tester,
    ) async {
      var retires = 0;
      final test = await adminSignedIn(
        {
          'GET /v1/countries': (_) => countries,
          'GET /v1/admin/legal/v-2': (_) => {
            'version': legalJson(id: 'v-2', status: 'PUBLISHED', market: 'ZW'),
          },
          'POST /v1/admin/legal/v-2/retire': (_) => ++retires == 1
              ? failure(403, 'LEGAL_MARKET_FORBIDDEN')
              : {
                  'version': legalJson(
                    id: 'v-2',
                    status: 'RETIRED',
                    market: 'ZW',
                  ),
                },
        },
        roles: ['CONTENT_ADMIN'],
      );
      await pumpTall(tester, test, const AdminLegalEditorScreen(id: 'v-2'));
      expect(find.text('Published'), findsWidgets);
      await tapShown(tester, key('legal-retire'));
      expect(find.text('Retire version 2026-01-01?'), findsOneWidget);
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text('API says LEGAL_MARKET_FORBIDDEN Reference: trace-1'),
        findsOneWidget,
      );
      await tapShown(tester, key('dialog-confirm'));
      expect(find.text('Retired'), findsWidgets);
      expect(key('legal-retire'), findsNothing);
      await tapShown(tester, key('legal-copy'));
      expect(
        find.text(
          'Starts from the text of version 2026-01-01 (Zimbabwe (ZW)). Give '
          'it a new version and date.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(key('legal-form-body')).controller!.text,
        'First paragraph.\n\nSecond paragraph.',
      );
      expect(
        tester.widget<TextField>(key('legal-form-version')).controller!.text,
        '',
      );
    });

    testWidgets('a Market Administrator reads other markets only', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/overview': (_) => overview(['ZW']),
          'GET /v1/countries': (_) => countries,
          'GET /v1/admin/legal': (_) => {'versions': <Object>[]},
          'GET /v1/admin/legal/v-1': (_) => {'version': legalJson()},
        },
        roles: ['MARKET_ADMIN'],
      );
      await pumpTall(tester, test, const AdminLegalScreen());
      expect(find.text('You manage the documents of: ZW.'), findsOneWidget);
      await pumpTall(tester, test, const AdminLegalEditorScreen(id: 'v-1'));
      expect(
        find.text('You can read this version but not change it.'),
        findsOneWidget,
      );
      expect(
        find.text('It belongs to Every country (GLOBAL); you manage ZW.'),
        findsOneWidget,
      );
      expect(key('legal-save'), findsNothing);
      await pumpTall(
        tester,
        test,
        const AdminLegalEditorScreen(kind: 'privacy'),
      );
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Zimbabwe (ZW)'), findsOneWidget);

      final none = await adminSignedIn(
        {
          'GET /v1/admin/legal': (_) => {'versions': <Object>[]},
        },
        roles: ['MARKET_ADMIN'],
      );
      await pumpTall(tester, none, const AdminLegalEditorScreen());
      await enter(tester, key('legal-form-market-text'), 'zw');
      expect(
        tester
            .widget<TextField>(key('legal-form-market-text'))
            .controller!
            .text,
        'ZW',
      );
    });

    testWidgets('a failed version load, and large text', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/legal/v-1': (_) =>
            ++calls == 1 ? failure(404, 'NOT_FOUND') : {'version': legalJson()},
      });
      await pumpTall(tester, test, const AdminLegalEditorScreen(id: 'v-1'));
      expect(find.text('API says NOT_FOUND'), findsOneWidget);
      await tapShown(tester, key('admin-retry'));
      expect(find.text('Save the draft'), findsOneWidget);
      await pumpTall(
        tester,
        test,
        const AdminLegalEditorScreen(id: 'v-1'),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('sample templates', () {
    testWidgets('lists templates, filters them and opens one', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/lease-templates': (req) => {
          'items': req.url.queryParameters.isNotEmpty
              ? <Object>[]
              : [
                  templateJson(),
                  templateJson(
                    id: 't-2',
                    status: 'APPROVED',
                    review: {
                      'reviewer_name': 'Sample Reviewer',
                      'organisation': 'Firm',
                      'reviewed_on': '2026-10-01',
                    },
                  ),
                  templateJson(id: 't-3', status: 'RETIRED'),
                ],
          'variables': variablesJson,
        },
        'GET /v1/admin/lease-templates/t-3': (_) =>
            templateDetail(templateJson(id: 't-3', status: 'RETIRED')),
      });
      await pumpTall(tester, test, const AdminLeaseTemplatesScreen());
      expect(textIn('template-t-2', 'Sample wording'), findsOneWidget);
      expect(textIn('template-t-1', 'Sample wording'), findsNothing);
      expect(
        find.text(
          'Version 1 · Residential · Zimbabwe · 2 sections · 1 optional clause',
        ),
        findsNWidgets(3),
      );
      expect(
        find.textContaining('Reviewed by Sample Reviewer, Firm, 2026-10-01'),
        findsOneWidget,
      );
      expect(
        find.textContaining('No legal review recorded · updated'),
        findsNWidgets(2),
      );
      expect(textIn('template-open-t-3', 'View'), findsOneWidget);
      expect(textIn('template-open-t-1', 'Open'), findsOneWidget);

      await tapShown(tester, key('template-status-APPROVED'));
      await pick(tester, key('template-market'), 'Zimbabwe');
      expect(
        sent(test, 'GET', '/v1/admin/lease-templates').last.url.queryParameters,
        {'market': 'ZW', 'status': 'APPROVED'},
      );
      expect(find.text('No templates here'), findsOneWidget);
      await tapShown(tester, find.text('Write a sample'));
      expect(find.text('New sample template'), findsWidgets);
      await goBack(tester);
      await tapShown(tester, key('template-status-all'));
      await pick(tester, key('template-market'), 'Every country');

      await tapShown(tester, key('template-open-t-3'));
      expect(
        find.text(
          'This version is retired. It can no longer be changed or offered.',
        ),
        findsOneWidget,
      );
      expect(key('template-save'), findsNothing);
      expect(find.text('Created · Rudo'), findsOneWidget);
    });

    testWidgets('a failed list, and no access', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/lease-templates': (_) => ++calls == 1
            ? failure(500, 'INTERNAL')
            : {'items': <Object>[], 'variables': <Object>[]},
      });
      await pumpTall(tester, test, const AdminLeaseTemplatesScreen());
      expect(find.text('API says INTERNAL'), findsOneWidget);
      await tapShown(tester, key('admin-retry'));
      expect(find.text('No templates here'), findsOneWidget);
      final other = await adminSignedIn({}, roles: ['MARKET_ADMIN']);
      await pumpTall(tester, other, const AdminLeaseTemplatesScreen());
      expect(
        find.text('You do not have access to the sample templates'),
        findsOneWidget,
      );
      expect(
        find.text('It is for Super Administrators and Content Administrators.'),
        findsOneWidget,
      );
      await pumpTall(tester, other, const AdminLeaseTemplateScreen(id: 't-1'));
      expect(
        find.text('You do not have access to the sample templates'),
        findsOneWidget,
      );
    });

    testWidgets('writes a new sample: sections, clauses and variables', (
      tester,
    ) async {
      var creates = 0;
      final test = await adminSignedIn(
        {
          'GET /v1/countries': (_) => countries,
          'GET /v1/admin/lease-templates': (_) => {
            'items': <Object>[],
            'variables': variablesJson,
          },
          'POST /v1/admin/lease-templates': (_) => switch (++creates) {
            1 => failure(
              422,
              'VALIDATION_FAILED',
              fields: {'sections[0].heading': 'Heading taken.'},
            ),
            2 => failure(500, 'INTERNAL'),
            _ => {'template': templateJson(id: 't-9')},
          },
          'GET /v1/admin/lease-templates/t-9': (_) =>
              templateDetail(templateJson(id: 't-9')),
        },
        roles: ['CONTENT_ADMIN'],
      );
      await pumpTall(tester, test, const AdminLeaseTemplateScreen());
      expect(find.text('New sample template'), findsWidgets);
      expect(textIn('template-save', 'Create the draft'), findsOneWidget);

      // A variable with no field chosen asks for one first.
      await tapShown(tester, key('template-variable-rent'));
      expect(
        find.text(
          'Click in a heading or text first, then choose the variable to put '
          'there.',
        ),
        findsOneWidget,
      );

      await tapShown(tester, key('template-save'));
      expect(
        find.text('Choose the country the template is for.'),
        findsOneWidget,
      );
      expect(find.text('Give the template a name.'), findsOneWidget);
      expect(find.text('Give the section a heading.'), findsOneWidget);
      expect(find.text("Write the section's text."), findsOneWidget);
      expect(sent(test, 'POST', '/v1/admin/lease-templates'), isEmpty);

      await pick(tester, key('template-form-market'), 'Zimbabwe');
      expect(
        find.text('Choose the country the template is for.'),
        findsNothing,
      );
      await pick(tester, key('template-form-kind'), 'Commercial');
      await enter(tester, key('template-form-name'), ' Shop lease ');
      await enter(tester, key('template-section-heading-0'), 'Parties');
      await enter(tester, key('template-section-text-0'), 'Tenant: ');
      await tapShown(tester, key('template-variable-tenant_name'));
      expect(
        tester
            .widget<TextField>(key('template-section-text-0'))
            .controller!
            .text,
        'Tenant: {{tenant_name}}',
      );

      await tapShown(tester, key('template-add-section'));
      await enter(tester, key('template-section-heading-1'), 'Rent');
      await enter(tester, key('template-section-text-1'), 'Pay {{pets}}');
      expect(
        find.text('{{pets}} is not a variable a template can use.'),
        findsOneWidget,
      );
      await enter(tester, key('template-section-text-1'), 'Pay monthly.');
      await tapShown(tester, key('template-section-up-1'));
      expect(
        tester
            .widget<TextField>(key('template-section-heading-0'))
            .controller!
            .text,
        'Rent',
      );
      await tapShown(tester, key('template-section-down-0'));
      await tapShown(tester, key('template-add-section'));
      await tapShown(tester, key('template-section-remove-2'));
      expect(key('template-section-heading-2'), findsNothing);

      await tapShown(tester, key('template-add-clause'));
      await enter(tester, key('template-clause-code-0'), 'pets_ok');
      await enter(tester, key('template-clause-title-0'), 'Pets');
      await enter(tester, key('template-clause-text-0'), 'Allowed.');
      await tapShown(tester, key('template-add-clause'));
      await tapShown(tester, key('template-clause-remove-1'));

      await tapShown(tester, key('template-save'));
      expect(find.text('Heading taken.'), findsOneWidget);
      expect(bodyOf(sent(test, 'POST', '/v1/admin/lease-templates').first), {
        'market_code': 'ZW',
        'name': 'Shop lease',
        'lease_kind': 'COMMERCIAL',
        'description': '',
        'sections': [
          {'heading': 'Parties', 'text': 'Tenant: {{tenant_name}}'},
          {'heading': 'Rent', 'text': 'Pay monthly.'},
        ],
        'optional_clauses': [
          {'code': 'PETS_OK', 'title': 'Pets', 'text': 'Allowed.'},
        ],
      });
      await tapShown(tester, key('template-save'));
      expect(find.text('API says INTERNAL'), findsOneWidget);
      expect(find.text('Reference: trace-1'), findsOneWidget);
      await tapShown(tester, key('template-save'));
      expect(textIn('template-save', 'Save the draft'), findsOneWidget);
      expect(find.text('Standard residential'), findsWidgets);
    });

    testWidgets('saves and approves a draft, with and without a review', (
      tester,
    ) async {
      var approves = 0;
      var saves = 0;
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/lease-templates/t-1': (_) =>
            templateDetail(templateJson()),
        'PATCH /v1/admin/lease-templates/t-1': (_) => ++saves == 1
            ? failure(409, 'LEASE_TEMPLATE_NOT_EDITABLE')
            : {'template': templateJson()..['name'] = 'Renamed'},
        'POST /v1/admin/lease-templates/t-1/approve': (_) =>
            switch (++approves) {
              1 => failure(
                422,
                'VALIDATION_FAILED',
                fields: {'legal_review.organisation': 'Too short.'},
              ),
              2 => failure(409, 'LEASE_TEMPLATE_STATE_CONFLICT'),
              _ => {
                'template': templateJson(
                  status: 'APPROVED',
                  review: {
                    'reviewer_name': 'Ann',
                    'organisation': 'Firm',
                    'reviewed_on': '2026-10-01',
                    'note': 'Looked fine',
                  },
                ),
              },
            },
      });
      await pumpTall(tester, test, const AdminLeaseTemplateScreen(id: 't-1'));
      expect(
        find.text('Version 1 · Zimbabwe · by Rudo, updated '),
        findsNothing,
      );
      expect(
        find.textContaining('Version 1 · Zimbabwe · by Rudo'),
        findsOneWidget,
      );
      expect(find.text('It cannot change.'), findsOneWidget);

      await enter(tester, key('template-form-name'), 'Renamed');
      expect(find.text('Changes not saved yet'), findsOneWidget);
      await tapShown(tester, key('template-approve'));
      expect(find.text('Save your changes before approving.'), findsOneWidget);
      await tapShown(tester, key('template-save'));
      expect(
        find.text('A retired template cannot be changed.'),
        findsOneWidget,
      );
      expect(find.text('Reference: trace-1'), findsNothing);
      await tapShown(tester, key('template-save'));
      expect(find.text('The draft is saved.'), findsOneWidget);
      expect(
        bodyOf(sent(test, 'PATCH', '/v1/admin/lease-templates/t-1').last)
            .containsKey('market_code'),
        isFalse,
      );

      await tapShown(tester, key('template-approve'));
      expect(find.text('Approve version 1'), findsOneWidget);
      await tapShown(tester, key('approve-record'));
      await enter(tester, key('approve-note'), 'x' * 2001);
      await tapShown(tester, key('approve-confirm'));
      expect(
        find.text('Enter the name of the lawyer who reviewed the wording.'),
        findsOneWidget,
      );
      expect(find.text('Enter their firm or organisation.'), findsOneWidget);
      expect(find.text('Use 2000 characters or fewer.'), findsOneWidget);
      await enter(tester, key('approve-reviewer'), ' Ann ');
      await enter(tester, key('approve-organisation'), 'Firm');
      await enter(tester, key('approve-note'), 'Looked fine');
      await tapShown(tester, key('approve-confirm'));
      expect(find.text('Too short.'), findsOneWidget);
      final body = bodyOf(
        sent(test, 'POST', '/v1/admin/lease-templates/t-1/approve').first,
      );
      final review = body['legal_review'] as Map<String, dynamic>;
      expect(review['reviewer_name'], 'Ann');
      expect(review['organisation'], 'Firm');
      expect(review['note'], 'Looked fine');
      expect(review['reviewed_on'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));

      await tapShown(tester, key('approve-record'));
      await tapShown(tester, key('approve-confirm'));
      expect(
        find.textContaining('Only a draft can be published or approved'),
        findsOneWidget,
      );
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/lease-templates/t-1/approve').last,
        ),
        <String, dynamic>{},
      );
      await tapShown(tester, key('approve-confirm'));
      expect(
        find.text('Approved. It is now offered for new leases in its country.'),
        findsOneWidget,
      );
      expect(key('template-review'), findsOneWidget);
      expect(
        find.text(
          'Ann, Firm, reviewed on 2026-10-01 · approved by Tendai on 1 Oct 2026',
        ),
        findsOneWidget,
      );
      expect(find.text('Looked fine'), findsOneWidget);
      expect(key('template-retire'), findsOneWidget);

      await pumpTall(tester, test, const AdminLeaseTemplateScreen(id: 't-1'));
      await tapShown(tester, key('template-approve'));
      await tapShown(tester, key('approve-cancel'));
      expect(find.text('Approve version 1'), findsNothing);
    });

    testWidgets('an approved sample starts a new version or is retired', (
      tester,
    ) async {
      var saves = 0;
      var retires = 0;
      final approved = templateJson(
        status: 'APPROVED',
        review: {
          'reviewer_name': 'Sample',
          'organisation': 'Firm',
          'reviewed_on': '2026-10-01',
        },
      );
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/lease-templates/t-1': (_) => templateDetail(approved),
        'GET /v1/admin/lease-templates/t-2': (_) =>
            templateDetail(templateJson(id: 't-2', version: 2)),
        'PATCH /v1/admin/lease-templates/t-1': (_) => ++saves == 1
            ? failure(409, 'LEASE_TEMPLATE_DRAFT_EXISTS')
            : {
                'template': templateJson(id: 't-2', version: 2),
                'new_version': true,
              },
        'POST /v1/admin/lease-templates/t-1/retire': (_) => ++retires == 1
            ? failure(500, 'INTERNAL')
            : {'template': templateJson(status: 'RETIRED')},
      });
      await pumpTall(tester, test, const AdminLeaseTemplateScreen(id: 't-1'));
      expect(find.text('This version is approved and in use'), findsOneWidget);
      expect(
        find.text('Sample wording: people drafting a lease are told so'),
        findsOneWidget,
      );
      expect(textIn('template-save', 'Save as version 2'), findsOneWidget);

      await tapShown(tester, key('template-retire'));
      expect(find.text('Retire this template?'), findsOneWidget);
      await tapShown(tester, key('dialog-confirm'));
      expect(find.text('API says INTERNAL Reference: trace-1'), findsOneWidget);
      await tapShown(tester, key('dialog-cancel'));

      await enter(tester, key('template-form-description'), 'Updated');
      await tapShown(tester, key('template-save'));
      expect(find.text('Start version 2?'), findsOneWidget);
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text(
          'This template already has a draft of its next version. Edit that '
          'draft instead.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text('Version 2 was created as a draft with your changes.'),
        findsOneWidget,
      );

      await pumpTall(tester, test, const AdminLeaseTemplateScreen(id: 't-1'));
      await tapShown(tester, key('template-retire'));
      await tapShown(tester, key('dialog-confirm'));
      expect(
        find.text(
          'Retired. It is no longer offered for new leases; existing leases '
          'keep it.',
        ),
        findsOneWidget,
      );
      expect(key('template-save'), findsNothing);
    });

    testWidgets('read-only templates, load errors and large text', (
      tester,
    ) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/lease-templates/t-1': (_) => ++calls == 1
            ? failure(404, 'LEASE_TEMPLATE_NOT_FOUND')
            : templateDetail(templateJson(canEdit: false)),
        'GET /v1/admin/lease-templates/t-2': (_) =>
            templateDetail(templateJson(id: 't-2')),
      });
      await pumpTall(tester, test, const AdminLeaseTemplateScreen(id: 't-1'));
      expect(find.text('We could not find that template.'), findsOneWidget);
      await tapShown(tester, key('admin-retry'));
      expect(
        find.text('You can read this template but not change it.'),
        findsOneWidget,
      );
      expect(key('template-approve'), findsNothing);
      expect(key('template-save'), findsNothing);

      await pumpTall(
        tester,
        test,
        const AdminLeaseTemplateScreen(id: 't-2'),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await pumpTall(
        tester,
        test,
        const AdminLeaseTemplatesScreen(),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('countries and legal pages at 200% text', (tester) async {
    final test = await adminSignedIn({
      'GET /v1/admin/markets': (_) => {
        'items': [marketJson()],
      },
      'GET /v1/admin/markets/BW': (_) => detailJson(),
      'GET /v1/admin/legal': (_) => {
        'versions': [legalJson()],
      },
    });
    await pumpTall(tester, test, const AdminMarketsScreen(), textScale: 2);
    expect(tester.takeException(), isNull);
    await pumpTall(
      tester,
      test,
      const AdminMarketScreen(code: 'BW'),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await pumpTall(tester, test, const AdminLegalScreen(), textScale: 2);
    expect(tester.takeException(), isNull);
    await pumpTall(tester, test, const AdminLegalEditorScreen(), textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
