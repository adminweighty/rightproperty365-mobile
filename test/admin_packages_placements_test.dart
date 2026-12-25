import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/api/api_client.dart';
import 'package:rightproperty365/features/admin/accounts/users_screens.dart';
import 'package:rightproperty365/features/admin/billing/packages_data.dart';
import 'package:rightproperty365/features/admin/billing/packages_screens.dart';
import 'package:rightproperty365/features/admin/billing/placements_data.dart';
import 'package:rightproperty365/features/admin/billing/placements_screen.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_format.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';

import 'admin_pages_support.dart';
import 'support.dart' show jsonResponse;
import 'work_test.dart' show bodyOf, failure, settle;

const zw = {
  'code': 'ZW',
  'name': 'Zimbabwe',
  'currency': 'USD',
  'minor_unit': 2,
};
const bw = {
  'code': 'BW',
  'name': 'Botswana',
  'currency': 'BWP',
  'minor_unit': 2,
};

Map<String, dynamic> packageJson({
  String id = 'p-1',
  String name = 'Starter',
  String code = 'STARTER',
  Map<String, Object> market = zw,
  int limit = 10,
  bool active = true,
  bool isDefault = false,
  bool edit = true,
  bool delete = false,
  int assignments = 3,
  List<Map<String, Object>>? prices,
}) => {
  'id': id,
  'code': code,
  'name': name,
  'market': market,
  'listing_limit': limit,
  'description': 'For small agencies',
  'active': active,
  'is_default': isDefault,
  'sort': 100,
  'prices':
      prices ??
      [
        {
          'billing_term': 'MONTHLY',
          'billing_term_label': 'Monthly',
          'amount': '1250.00',
          'currency': market['currency']!,
          'minor_unit': 2,
          'sample': false,
        },
        {
          'billing_term': 'ANNUAL',
          'billing_term_label': 'Annual',
          'amount': '250.00',
          'currency': market['currency']!,
          'minor_unit': 2,
          'sample': true,
        },
      ],
  'current_assignments': assignments,
  'created_at': '2026-01-01T08:00:00Z',
  'updated_at': '2026-02-01T08:00:00Z',
  'can': {'edit': edit, 'delete': delete},
};

Map<String, dynamic> packagesJson({List<String>? markets}) => {
  'items': [
    packageJson(isDefault: true),
    packageJson(
      id: 'p-2',
      name: 'Old plan',
      code: 'OLD',
      active: false,
      assignments: 1,
      limit: 1,
      prices: [],
    ),
    packageJson(id: 'p-3', name: 'Botswana basic', code: 'BASIC', market: bw),
  ],
  'markets': markets,
};

Map<String, dynamic> usageJson({
  Map<String, Object> market = zw,
  String basis = 'ASSIGNED',
  int? limit = 10,
  int used = 3,
  bool assigned = true,
  bool scheduled = false,
  String? grace,
  bool unlimited = false,
}) => {
  'market': market,
  'package': basis == 'NONE'
      ? null
      : {
          'id': 'p-1',
          'code': 'STARTER',
          'name': 'Starter',
          'listing_limit': limit ?? 0,
          'active': true,
          'unlimited': unlimited,
        },
  'basis': basis,
  'assignment': assigned
      ? {
          'id': 'a-1',
          'starts_on': '2026-01-01',
          'ends_on': null,
          'source': 'ADMIN',
        }
      : null,
  'scheduled': scheduled
      ? {
          'id': 'a-2',
          'package': {
            'id': 'p-9',
            'code': 'PRO',
            'name': 'Pro',
            'listing_limit': 50,
            'active': true,
          },
          'starts_on': '2027-01-01',
          'ends_on': null,
          'source': 'ADMIN',
        }
      : null,
  'limit': limit,
  'used': used,
  'remaining': limit == null ? null : limit - used,
  'at_limit': limit != null && used == limit,
  'over_limit': limit != null && used > limit,
  'over_by': 0,
  'grace_until': grace,
  'message': 'API words',
};

Map<String, dynamic> assignmentJson({
  String id = 'a-1',
  String status = 'CURRENT',
  String source = 'ADMIN',
  String? ends,
  String? cancelled,
  String note = '',
}) => {
  'id': id,
  'account': {'kind': 'ORGANISATION', 'id': 'org-1', 'name': 'Sample Estates'},
  'market_code': 'ZW',
  'package': {
    'id': 'p-1',
    'code': 'STARTER',
    'name': 'Starter',
    'listing_limit': 10,
    'active': true,
  },
  'starts_on': '2026-01-01',
  'ends_on': ends,
  'source': source,
  'note': note,
  'status': status,
  'assigned_by': {'user_id': 'admin-1', 'name': 'Nyasha Admin'},
  'created_at': '2026-01-01T08:00:00Z',
  'cancelled_at': cancelled,
};

Map<String, dynamic> accountJson({
  List<Map<String, dynamic>>? markets,
  List<Map<String, dynamic>>? assignments,
}) => {
  'account': {'kind': 'ORGANISATION', 'id': 'org-1', 'name': 'Sample Estates'},
  'markets': markets ?? [usageJson()],
  'assignments':
      assignments ??
      [
        assignmentJson(note: 'From the 2026 agreement'),
        assignmentJson(
          id: 'a-0',
          status: 'CANCELLED',
          source: 'INVOICE',
          ends: '2026-03-01',
          cancelled: '2026-02-01T08:00:00Z',
        ),
        assignmentJson(id: 'a-x', status: 'ODD'),
      ],
};

Map<String, dynamic> placementJson({
  String id = 'pl-1',
  String status = 'ACTIVE',
  String? endedAt,
  String? reason,
  String? note = 'Invoice 12',
}) => {
  'id': id,
  'listing': {
    'id': 'l-1',
    'slug': 'house-in-avondale',
    'title': 'House in Avondale',
    'reference': 'RP-ZW-10001',
    'market_code': 'ZW',
  },
  'kind': 'FEATURED',
  'label': 'Featured',
  'starts_at': '2026-12-01T08:00:00Z',
  'ends_at': '2026-12-31T08:00:00Z',
  'status': status,
  'subscription_id': null,
  'note': note,
  'granted_by': 'Nyasha Admin',
  'granted_at': '2026-11-30T08:00:00Z',
  'ended_at': endedAt,
  'end_reason': reason,
};

String today() => isoDay(DateTime.now().toUtc());

/// Scrolls the page back to the top.
Future<void> toTop(WidgetTester tester) async {
  tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .jumpTo(0);
  await settle(tester);
}

void main() {
  setUp(forgetAdminCountries);

  group('package models and helpers', () {
    test('read every field, and survive missing ones', () {
      final p = ListingPackage.fromJson(packageJson(isDefault: true));
      expect(p.name, 'Starter');
      expect(p.market.currency, 'USD');
      expect(p.prices, hasLength(2));
      expect(p.priceFor('ANNUAL')!.sample, isTrue);
      expect(p.priceFor('QUARTERLY'), isNull);
      expect(p.canEdit, isTrue);
      expect(p.canDelete, isFalse);
      expect(p.currentAssignments, 3);

      final empty = ListingPackage.fromJson(const {});
      expect(empty.name, '');
      expect(empty.market.minorUnit, 2);
      expect(empty.prices, isEmpty);
      expect(empty.canEdit, isFalse);

      final list = AdminPackages.fromJson(packagesJson(markets: ['ZW']));
      expect(list.items, hasLength(3));
      expect(list.manages('ZW'), isTrue);
      expect(list.manages('BW'), isFalse);
      expect(AdminPackages.fromJson(const {}).manages('BW'), isTrue);

      final usage = MarketUsage.fromJson(usageJson(scheduled: true));
      expect(usage.package!.name, 'Starter');
      expect(usage.scheduled!.package!.name, 'Pro');
      expect(usage.assignment!.startsOn, '2026-01-01');
      expect(usage.state, 'ok');
      expect(MarketUsage.fromJson(usageJson(used: 8)).state, 'near');
      expect(MarketUsage.fromJson(usageJson(used: 10)).state, 'full');
      expect(MarketUsage.fromJson(usageJson(used: 12)).state, 'over');
      expect(MarketUsage.fromJson(usageJson(limit: null)).state, 'ok');
      final bare = MarketUsage.fromJson(const {});
      expect(bare.basis, 'NONE');
      expect(bare.limited, isFalse);

      final a = PackageAssignment.fromJson(assignmentJson(ends: '2026-02-01'));
      expect(a.accountName, 'Sample Estates');
      expect(a.assignedBy, 'Nyasha Admin');
      expect(a.endsOn, '2026-02-01');
      expect(PackageAssignment.fromJson(const {}).package.name, '');

      final account = AdminAccountPackage.fromJson(accountJson());
      expect(account.accountName, 'Sample Estates');
      expect(account.kind, 'ORGANISATION');
      expect(account.assignments, hasLength(3));
      expect(AdminAccountPackage.fromJson(const {}).markets, isEmpty);

      expect(AccountMatch.fromJson(const {'id': 'u-1'}).email, '');
    });

    test('price words, dates and checks are exact', () {
      expect(formatPrice('1250', 'USD', 2), 'USD 1,250.00');
      expect(formatPrice('2500', 'UGX', 0), 'UGX 2,500');
      final p = ListingPackage.fromJson(packageJson());
      expect(priceWithTerm(p.prices.first), 'USD 1,250.00 a month');
      expect(
        priceWithTerm(
          const PackagePrice(
            billingTerm: 'WEEKLY',
            billingTermLabel: 'Weekly',
            amount: '5',
            currency: 'USD',
            minorUnit: 2,
          ),
        ),
        'USD 5.00 weekly',
      );
      expect(
        assignmentDates('2027-01-15', null),
        'From 15 Jan 2027, open-ended',
      );
      expect(
        assignmentDates('2027-01-15', '2027-02-14'),
        '15 Jan 2027 to 14 Feb 2027',
      );

      expect(priceProblem('', 'USD', 2), isNull);
      expect(priceProblem('1,250', 'USD', 2), contains('without commas'));
      expect(priceProblem('-5', 'USD', 2), 'Enter a price above zero.');
      expect(priceProblem('abc', 'USD', 2), contains('in figures'));
      expect(
        priceProblem('12.5', 'UGX', 0),
        'UGX has no decimal places. Enter a whole number.',
      );
      expect(
        priceProblem('12.505', 'USD', 2),
        'USD prices have at most 2 decimal places.',
      );
      expect(
        priceProblem('1.05', 'XYZ', 1),
        'XYZ prices have at most 1 decimal place.',
      );
      expect(
        priceProblem('123456789012345', 'USD', 2),
        'That price is too large.',
      );
      expect(priceProblem('0.00', 'USD', 2), 'Enter a price above zero.');
      expect(priceProblem(' 12.50 ', 'USD', 2), isNull);
      expect(cleanPrice(' 0012.50'), '12.50');
      expect(cleanPrice('0.50'), '0.50');
      expect(currencyDecimals('UGX'), 0);
      expect(currencyDecimals('KWD'), 3);
      expect(currencyDecimals('USD'), 2);

      expect(
        packageErrorText(
          const ApiFailure(status: 409, code: 'PACKAGE_INACTIVE', message: 'x'),
        ),
        'This package is not active, so it cannot be assigned.',
      );
      expect(
        packageErrorText(
          const ApiFailure(status: 500, code: 'OTHER', message: 'API words'),
        ),
        'API words',
      );
      expect(packageErrorText(Exception()), contains('Something went wrong'));
    });
  });

  group('placement models and helpers', () {
    test('read every field, and survive missing ones', () {
      final p = Placement.fromJson(
        placementJson(endedAt: '2026-12-10T08:00:00Z', reason: 'Paid back'),
      );
      expect(p.listing.title, 'House in Avondale');
      expect(p.listing.slug, 'house-in-avondale');
      expect(p.label, 'Featured');
      expect(p.stopsAt, '2026-12-10T08:00:00Z');
      expect(p.endReason, 'Paid back');
      expect(
        Placement.fromJson(placementJson()).stopsAt,
        '2026-12-31T08:00:00Z',
      );

      final empty = Placement.fromJson(const {'kind': 'SPONSORED'});
      expect(empty.label, 'Sponsored');
      expect(empty.listing.reference, '');
      expect(placementKindLabel('OTHER_KIND'), 'Other kind');

      expect(placementStatus('ACTIVE'), ('Active', Tone.success));
      expect(placementStatus('SCHEDULED'), ('Scheduled', Tone.info));
      expect(placementStatus('ENDED'), ('Ended', Tone.neutral));
      expect(placementStatus('ODD').$1, 'Odd');

      ApiFailure f(String code) =>
          ApiFailure(status: 409, code: code, message: 'API says $code');
      expect(
        placementErrorText(f('PLACEMENT_OVERLAP')),
        contains('already has'),
      );
      expect(placementErrorText(f('PLACEMENT_LIMIT')), contains('all in use'));
      expect(
        placementErrorText(f('LISTING_NOT_PUBLISHED')),
        contains('published listing'),
      );
      expect(
        placementErrorText(f('PLACEMENT_ENDED')),
        contains('already ended'),
      );
      expect(
        placementErrorText(f('LISTING_NOT_FOUND')),
        'Not found, or not in your markets.',
      );
      expect(placementErrorText(f('X')), 'API says X');
      expect(placementErrorText(Exception()), contains('Something'));

      expect(
        rfc3339Utc(DateTime.utc(2027, 1, 5, 8, 3, 9, 120)),
        '2027-01-05T08:03:09Z',
      );
    });
  });

  group('listing packages list', () {
    testWidgets('groups by country, filters, and counts', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) => packagesJson(markets: ['ZW', 'BW']),
      });
      await pumpAdmin(tester, test, const AdminPackagesScreen());

      expect(find.text('You manage the packages of: ZW, BW.'), findsOneWidget);
      expect(find.text('Zimbabwe (ZW, prices in USD)'), findsOneWidget);
      expect(find.text('Botswana (BW, prices in BWP)'), findsOneWidget);
      expect(find.byKey(const Key('no-default-BW')), findsOneWidget);
      expect(find.byKey(const Key('no-default-ZW')), findsNothing);
      expect(
        find.text('USD 1,250.00 a month · USD 250.00 a year (sample)'),
        findsOneWidget,
      );
      expect(find.text('No prices yet'), findsOneWidget);
      expect(
        find.text('1 active listing · 1 account assigned'),
        findsOneWidget,
      );
      expect(
        find.text('10 active listings · 3 accounts assigned'),
        findsNWidgets(2),
      );
      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('Inactive (1)'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('package-status-inactive')));
      expect(find.byKey(const Key('package-p-2')), findsOneWidget);
      expect(find.byKey(const Key('package-p-1')), findsNothing);

      // Country: Botswana with Inactive gives nothing.
      await tapShown(
        tester,
        find.byKey(const Key('package-country-filter-all')),
      );
      await tester.tap(find.text('Botswana').last);
      await settle(tester);
      expect(find.text('No packages match'), findsOneWidget);
      expect(find.text('All (1)'), findsOneWidget);
      await tapShown(tester, find.text('Show every package'));
      expect(find.byKey(const Key('package-p-1')), findsOneWidget);
      expect(find.byKey(const Key('package-p-3')), findsOneWidget);
      // The list asked once, with no filters.
      final asked = sent(test, 'GET', '/v1/admin/packages');
      expect(asked.first.url.queryParameters, isEmpty);
    });

    testWidgets('opens the editor and reloads after a change', (tester) async {
      var calls = 0;
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) {
          calls++;
          return packagesJson();
        },
        'GET /v1/admin/packages/p-1': (_) => {'package': packageJson()},
      });
      await pumpAdmin(tester, test, const AdminPackagesScreen());
      expect(find.byKey(const Key('package-scope')), findsNothing);
      await tapShown(tester, find.byKey(const Key('package-open-p-1')));
      expect(find.byType(AdminPackageScreen), findsOneWidget);
      final before = calls;
      packagesChanged.value++;
      await settle(tester);
      expect(calls, greaterThan(before));
    });

    testWidgets('new package goes to the editor with the country', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) => packagesJson(),
        'GET /v1/countries': (_) => {
          'data': [
            {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
          ],
        },
      });
      await pumpAdmin(tester, test, const AdminPackagesScreen());
      await tapShown(tester, find.byKey(const Key('new-package')));
      expect(find.text('New package'), findsWidgets);
      expect(find.text('Prices are in USD.'), findsOneWidget);
    });

    testWidgets('empty, error and retry', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) =>
            fail ? failure(500, 'BROKEN') : {'items': [], 'markets': []},
      });
      await pumpAdmin(tester, test, const AdminPackagesScreen());
      expect(find.text('API says BROKEN'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('No packages yet'), findsOneWidget);
      expect(
        find.text('You manage the packages of: no countries.'),
        findsOneWidget,
      );
    });

    testWidgets('finds accounts and opens one', (tester) async {
      var empty = false;
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) => packagesJson(),
        'GET /v1/admin/users': (_) => {
          'items': empty
              ? []
              : [
                  {
                    'id': 'u-1',
                    'name': 'Tariro Moyo',
                    'email': 't@example.test',
                  },
                ],
          'page': 1,
          'page_size': 20,
          'total': empty ? 0 : 1,
        },
      });
      await pumpAdmin(tester, test, const AdminPackagesScreen());
      await tester.enterText(find.byKey(const Key('account-search')), 'tariro');
      await tapShown(tester, find.byKey(const Key('account-search-go')));
      final q = sent(test, 'GET', '/v1/admin/users').single.url.queryParameters;
      expect(q, {'q': 'tariro', 'page': '1', 'page_size': '20'});
      expect(find.text('Tariro Moyo'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('account-packages-u-1')));
      expect(find.byType(AdminUserScreen), findsOneWidget);
      await tester.pageBack();
      await settle(tester);

      empty = true;
      await tester.enterText(find.byKey(const Key('account-search')), 'nobody');
      await tapShown(tester, find.byKey(const Key('account-search-go')));
      expect(find.text('No account matches “nobody”.'), findsOneWidget);
    });

    testWidgets('a Market Administrator gets no account search', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/packages': (_) => packagesJson(markets: ['ZW']),
        },
        roles: ['MARKET_ADMIN'],
      );
      await pumpAdmin(tester, test, const AdminPackagesScreen());
      expect(find.byKey(const Key('assign-no-search')), findsOneWidget);
      expect(find.byKey(const Key('account-search')), findsNothing);
    });

    testWidgets('Support has no access to packages', (tester) async {
      final test = await adminSignedIn({}, roles: ['SUPPORT']);
      await pumpAdmin(tester, test, const AdminPackagesScreen());
      expect(
        find.text('You do not have access to the listing packages'),
        findsOneWidget,
      );
      await pumpAdmin(tester, test, const AdminPackageScreen(id: 'p-1'));
      expect(
        find.text('You do not have access to the listing packages'),
        findsOneWidget,
      );
      await pumpAdmin(
        tester,
        test,
        const AdminAccountPackageScreen(id: 'org-1', organisation: true),
      );
      expect(
        find.text('You do not have access to the listing packages'),
        findsOneWidget,
      );
      expect(
        test.workRequests.where((r) => r.url.path.contains('packages')),
        isEmpty,
      );
    });

    testWidgets('works at 200% text', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) => packagesJson(markets: ['ZW']),
      });
      await pumpAdmin(tester, test, const AdminPackagesScreen(), textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Starter'), findsOneWidget);
    });
  });

  group('package editor', () {
    testWidgets('checks a new package and creates it', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) => packagesJson(markets: ['ZW']),
        'GET /v1/countries': (_) => {
          'data': [
            {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
            {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
          ],
        },
        'POST /v1/admin/packages': (_) => {
          'package': packageJson(id: 'p-new', name: 'Growth', code: 'GROWTH'),
        },
        'GET /v1/admin/packages/p-new': (_) => {
          'package': packageJson(
            id: 'p-new',
            name: 'Growth',
            code: 'GROWTH',
            delete: true,
          ),
        },
      });
      await pumpAdmin(tester, test, const AdminPackageScreen());
      // Only Zimbabwe is in scope, so it is chosen.
      expect(find.text('Prices are in USD.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('package-sort')), 'x');
      await tester.enterText(find.byKey(const Key('price-MONTHLY')), '1,250');
      await tester.enterText(find.byKey(const Key('price-ANNUAL')), '12.505');
      await tester.tap(find.byKey(const Key('package-active')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('package-default')));
      await tester.tap(find.byKey(const Key('package-default')));
      await tester.pump();
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(find.text('Enter the package name.'), findsOneWidget);
      expect(find.text('Enter a code, such as STARTER.'), findsOneWidget);
      expect(
        find.text('Enter a whole number from 0 to 100000.'),
        findsOneWidget,
      );
      expect(
        find.text('Enter a whole number from 0 to 10000.'),
        findsOneWidget,
      );
      expect(
        find.text('Only an active package can be the default.'),
        findsOneWidget,
      );
      expect(find.textContaining('without commas'), findsOneWidget);
      expect(
        find.text('USD prices have at most 2 decimal places.'),
        findsOneWidget,
      );
      expect(sent(test, 'POST', '/v1/admin/packages'), isEmpty);

      await tester.enterText(find.byKey(const Key('package-name')), ' Growth ');
      await tester.enterText(find.byKey(const Key('package-code')), 'g');
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(
        find.textContaining('Use 2 to 32 capital letters'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const Key('package-code')), 'growth');
      expect(find.text('GROWTH'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('package-limit')), '25');
      await tester.enterText(find.byKey(const Key('package-sort')), '5');
      await tester.enterText(find.byKey(const Key('price-MONTHLY')), '0025.50');
      await tester.enterText(find.byKey(const Key('price-ANNUAL')), '');
      await tester.ensureVisible(find.byKey(const Key('package-active')));
      await tester.tap(find.byKey(const Key('package-active')));
      await tester.pump();
      await tapShown(tester, find.byKey(const Key('package-save')));

      final post = sent(test, 'POST', '/v1/admin/packages').single;
      expect(bodyOf(post), {
        'code': 'GROWTH',
        'market_code': 'ZW',
        'name': 'Growth',
        'listing_limit': 25,
        'description': '',
        'active': true,
        'is_default': true,
        'sort': 5,
        'prices': [
          {'billing_term': 'MONTHLY', 'amount': '25.50'},
        ],
      });
      expect(find.text('The package was created.'), findsOneWidget);
      expect(find.text('Growth'), findsWidgets);
      expect(find.byKey(const Key('package-delete')), findsOneWidget);
    });

    testWidgets('shows API refusals on a new package', (tester) async {
      var code = 'PACKAGE_CODE_TAKEN';
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) => failure(500, 'BROKEN'),
        'GET /v1/countries': (_) => {
          'data': [
            {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
            {'code': 'UG', 'name': 'Uganda', 'currency_code': 'UGX'},
          ],
        },
        'POST /v1/admin/packages': (_) => failure(
          code == 'VALIDATION_FAILED' ? 400 : 409,
          code,
          fields: code == 'VALIDATION_FAILED'
              ? {
                  'prices[0].amount': 'must be above zero',
                  'listing_limit': 'Too big',
                }
              : null,
        ),
      });
      await pumpAdmin(tester, test, const AdminPackageScreen(market: 'UG'));
      expect(find.text('Prices are in UGX.'), findsOneWidget);
      expect(find.text('Prices in UGX'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('package-name')), 'Basic');
      await tester.enterText(find.byKey(const Key('package-code')), 'BASIC');
      await tester.enterText(find.byKey(const Key('package-limit')), '5');
      await tester.enterText(find.byKey(const Key('price-MONTHLY')), '2500');
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(
        find.text('Another package in this country already has that code.'),
        findsOneWidget,
      );

      code = 'VALIDATION_FAILED';
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(find.text('The price must be above zero.'), findsOneWidget);
      expect(find.text('Too big'), findsOneWidget);

      code = 'PACKAGE_MARKET_FORBIDDEN';
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(
        find.text('You can only manage packages of your own countries.'),
        findsOneWidget,
      );
    });

    testWidgets('asks for the country when there are several', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/packages': (_) => packagesJson(),
        'GET /v1/countries': (_) => {
          'data': [
            {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
            {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
          ],
        },
      });
      await pumpAdmin(tester, test, const AdminPackageScreen());
      expect(
        find.text("Prices are in the country's currency."),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(find.text('Choose the country.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('package-market')));
      await tester.tap(find.text('Botswana').last);
      await settle(tester);
      expect(find.text('Prices are in BWP.'), findsOneWidget);
    });

    testWidgets('saves an existing package and shows refusals', (tester) async {
      var answer = 'ok';
      final test = await adminSignedIn({
        'GET /v1/admin/packages/p-1': (_) => {
          'package': packageJson(isDefault: true),
        },
        'GET /v1/admin/packages': (_) => packagesJson(),
        'PATCH /v1/admin/packages/p-1': (_) => switch (answer) {
          'ok' => {'package': packageJson(name: 'Starter plus')},
          'default' => failure(409, 'PACKAGE_IS_DEFAULT'),
          _ => failure(
            400,
            'VALIDATION_FAILED',
            fields: {
              'prices[1].amount': 'Wrong',
              'active': 'cannot be false',
              'name': 'is taken',
            },
          ),
        },
      });
      await pumpAdmin(tester, test, const AdminPackageScreen(id: 'p-1'));
      expect(find.byKey(const Key('package-holders')), findsOneWidget);
      expect(
        find.textContaining('3 accounts hold this package today, and every'),
        findsOneWidget,
      );
      expect(find.text('The code cannot be changed.'), findsOneWidget);
      expect(find.text('Zimbabwe (ZW)'), findsOneWidget);
      expect(
        find.text(
          'Sample price from the development data. Saving replaces it.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'The default package cannot be deleted. Make another '
          'package the default first.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('package-default')));
      await tester.tap(find.byKey(const Key('package-default')));
      await tester.pump();
      expect(find.textContaining('Without a default'), findsOneWidget);
      await tester.tap(find.byKey(const Key('package-default')));
      await tester.pump();

      await tapShown(tester, find.byKey(const Key('package-save')));
      final patch = bodyOf(sent(test, 'PATCH', '/v1/admin/packages/p-1').last);
      expect(patch.containsKey('code'), isFalse);
      expect(patch.containsKey('market_code'), isFalse);
      expect(patch['prices'], [
        {'billing_term': 'MONTHLY', 'amount': '1250.00'},
        {'billing_term': 'ANNUAL', 'amount': '250.00'},
      ]);
      expect(find.text('The package was saved.'), findsOneWidget);

      answer = 'default';
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(
        find.text(
          "This is the country's default package. Make another package the "
          'default first.',
        ),
        findsOneWidget,
      );

      answer = 'fields';
      await tapShown(tester, find.byKey(const Key('package-save')));
      expect(find.text('Wrong'), findsOneWidget);
      expect(find.text('Active cannot be false.'), findsOneWidget);
      expect(find.text('Name is taken.'), findsOneWidget);
    });

    testWidgets('read-only outside the administrator countries', (
      tester,
    ) async {
      final test = await adminSignedIn(
        {
          'GET /v1/admin/packages/p-3': (_) => {
            'package': packageJson(id: 'p-3', market: bw, edit: false),
          },
          'GET /v1/admin/packages': (_) => packagesJson(markets: ['ZW']),
        },
        roles: ['MARKET_ADMIN'],
      );
      await pumpAdmin(tester, test, const AdminPackageScreen(id: 'p-3'));
      expect(
        find.text('Read-only: this package is in a country you do not manage.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('package-save')), findsNothing);
      expect(find.text('Delete the package'), findsNothing);
    });

    testWidgets('not found, and a load error', (tester) async {
      var status = 404;
      final test = await adminSignedIn({
        'GET /v1/admin/packages/p-1': (_) => failure(status, 'X'),
      });
      await pumpAdmin(tester, test, const AdminPackageScreen(id: 'p-1'));
      expect(find.text('We could not find that package'), findsOneWidget);
      status = 500;
      await pumpAdmin(
        tester,
        test,
        const AdminPackageScreen(id: 'p-1', key: Key('again')),
      );
      expect(find.text('API says X'), findsOneWidget);
    });

    testWidgets('deletes a package and goes back', (tester) async {
      var inUse = true;
      final test = await adminSignedIn({
        'GET /v1/admin/packages/p-1': (_) => {
          'package': packageJson(delete: true, assignments: 0),
        },
        'GET /v1/admin/packages': (_) => packagesJson(),
        'DELETE /v1/admin/packages/p-1': (_) => inUse
            ? jsonResponse(409, {
                'error': {
                  'code': 'PACKAGE_IN_USE',
                  'message': 'in use',
                  'details': {'assignments': 2},
                },
              })
            : jsonResponse(204, {}),
      });
      await pumpAdmin(tester, test, const AdminPackagesScreen());
      await tapShown(tester, find.byKey(const Key('package-open-p-1')));
      expect(
        find.text('It has never been assigned, so it can be deleted.'),
        findsOneWidget,
      );
      final listCalls = sent(test, 'GET', '/v1/admin/packages').length;
      await tapShown(tester, find.byKey(const Key('package-delete')));
      expect(find.text('Delete this package?'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'This package has been assigned 2 times, so it cannot be deleted. '
          'Deactivate it instead.',
        ),
        findsOneWidget,
      );
      inUse = false;
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.byType(AdminPackageScreen), findsNothing);
      expect(
        sent(test, 'GET', '/v1/admin/packages').length,
        greaterThan(listCalls),
      );
    });
  });

  group('account package', () {
    testWidgets('shows usage, history, ends and assigns', (tester) async {
      var endAnswer = 'fail';
      var assignAnswer = 'inactive';
      final test = await adminSignedIn({
        'GET /v1/admin/organisations/org-1/package': (_) => accountJson(
          markets: [
            usageJson(scheduled: true),
            usageJson(market: bw, used: 10, assigned: false),
            usageJson(
              market: const {
                'code': 'ZA',
                'name': 'South Africa',
                'currency': 'ZAR',
                'minor_unit': 2,
              },
              used: 12,
              basis: 'DEFAULT',
              assigned: false,
              grace: '2027-01-31',
            ),
            usageJson(
              market: const {
                'code': 'KE',
                'name': 'Kenya',
                'currency': 'KES',
                'minor_unit': 2,
              },
              used: 8,
            ),
            usageJson(
              market: const {
                'code': 'NA',
                'name': 'Namibia',
                'currency': 'NAD',
                'minor_unit': 2,
              },
              basis: 'NONE',
              limit: null,
              used: 2,
              assigned: false,
            ),
            usageJson(
              market: const {
                'code': 'MZ',
                'name': 'Mozambique',
                'currency': 'MZN',
                'minor_unit': 2,
              },
              limit: null,
              used: 4,
              assigned: false,
              unlimited: true,
            ),
          ],
        ),
        'GET /v1/admin/packages': (_) => packagesJson(),
        'POST /v1/admin/organisations/org-1/package/end': (_) =>
            switch (endAnswer) {
              'fail' => failure(404, 'PACKAGE_ASSIGNMENT_NOT_FOUND'),
              'note' => failure(
                400,
                'VALIDATION_FAILED',
                fields: {'note': 'Too long'},
              ),
              _ => {'usage': usageJson(basis: 'DEFAULT', assigned: false)},
            },
        'POST /v1/admin/organisations/org-1/package': (_) =>
            switch (assignAnswer) {
              'inactive' => failure(409, 'PACKAGE_INACTIVE'),
              'field' => failure(
                400,
                'VALIDATION_FAILED',
                fields: {'starts_on': 'Start is wrong'},
              ),
              _ => {'assignment': assignmentJson(), 'usage': usageJson()},
            },
      });
      await pumpAdmin(
        tester,
        test,
        const AdminAccountPackageScreen(id: 'org-1', organisation: true),
      );
      expect(
        sent(test, 'GET', '/v1/admin/packages').single.url.query,
        'include_inactive=false',
      );
      expect(find.text('Organisation'), findsOneWidget);
      expect(find.text('Sample Estates'), findsOneWidget);
      expect(find.byKey(const Key('their-account')), findsNothing);
      expect(find.text('Zimbabwe · Starter package'), findsOneWidget);
      expect(find.text('3 of 10 active listings used'), findsWidgets);
      expect(find.text('7 left'), findsOneWidget);
      expect(
        find.text('From 1 Jan 2027: Pro (50 active listings).'),
        findsOneWidget,
      );
      expect(find.text('None left'), findsOneWidget);
      expect(
        find.textContaining('They are at the limit of the Starter'),
        findsOneWidget,
      );
      expect(find.text('2 over the limit'), findsOneWidget);
      expect(
        find.textContaining(
          'fewer than 10 are live. If nothing changes, that will be by 31 Jan 2027.',
        ),
        findsOneWidget,
      );
      expect(find.text('The standard package in this country'), findsOneWidget);
      expect(
        find.text('They are close to the limit of the Starter package.'),
        findsOneWidget,
      );
      expect(find.text('Namibia · No package'), findsOneWidget);
      expect(
        find.text(
          '2 active listings, no limit. No listing limit applies in this country.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          '4 active listings, no limit. The Starter package has no listing '
          'limit.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('end-BW')), findsNothing);
      expect(find.text('From an invoice'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      expect(find.text('ODD'), findsOneWidget);
      expect(find.text('From the 2026 agreement'), findsOneWidget);
      expect(find.textContaining('· cancelled'), findsOneWidget);

      // End the package.
      await tapShown(tester, find.byKey(const Key('end-ZW')));
      expect(find.text('End the package in Zimbabwe?'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('dialog-reason')),
        'Agreement ended',
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        find.text(
          'There is no current or scheduled package to end in that country.',
        ),
        findsOneWidget,
      );
      endAnswer = 'note';
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Too long'), findsOneWidget);
      endAnswer = 'ok';
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/organisations/org-1/package/end').last,
        ),
        {'market_code': 'ZW', 'note': 'Agreement ended'},
      );
      await toTop(tester);
      expect(
        find.text(
          'The package in Zimbabwe was ended. The account now uses Starter.',
        ),
        findsOneWidget,
      );

      // Assign a package.
      await tester.scrollUntilVisible(
        find.byKey(const Key('assign-submit')),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tapShown(tester, find.byKey(const Key('assign-submit')));
      expect(find.text('Choose the package.'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('assign-package-0')));
      expect(find.text('Starter (10 listings, default)'), findsOneWidget);
      expect(find.text('Old plan (1 listing)'), findsNothing);
      await tester.tap(find.text('Botswana basic (10 listings)'));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('assign-note')), 'Deal 7');
      await tapShown(tester, find.byKey(const Key('assign-submit')));
      expect(
        find.text('This package is not active, so it cannot be assigned.'),
        findsOneWidget,
      );
      assignAnswer = 'field';
      await tapShown(tester, find.byKey(const Key('assign-submit')));
      expect(find.text('Start is wrong'), findsOneWidget);
      assignAnswer = 'ok';
      await tapShown(tester, find.byKey(const Key('assign-submit')));
      expect(
        bodyOf(
          sent(test, 'POST', '/v1/admin/organisations/org-1/package').last,
        ),
        {
          'package_id': 'p-3',
          'starts_on': today(),
          'ends_on': null,
          'note': 'Deal 7',
        },
      );
      await toTop(tester);
      expect(
        find.text(
          'Starter was assigned in Zimbabwe, from 1 Jan 2026, open-ended.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a direct owner, nothing assigned, nothing to assign', (
      tester,
    ) async {
      final test = await adminSignedIn({
        'GET /v1/admin/users/u-1/package': (_) =>
            accountJson(markets: [], assignments: []),
        'GET /v1/admin/packages': (_) => failure(500, 'BROKEN'),
      });
      await pumpAdmin(
        tester,
        test,
        const AdminAccountPackageScreen(id: 'u-1', organisation: false),
      );
      expect(find.text('Direct owner (their own listings)'), findsOneWidget);
      expect(
        find.text('No listings and no package in any country you manage.'),
        findsOneWidget,
      );
      expect(
        find.text(
          "No package has been assigned yet. The country's default applies.",
        ),
        findsOneWidget,
      );
      expect(
        find.text('There is no active package you can assign'),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('their-account')));
      expect(find.byType(AdminUserScreen), findsOneWidget);
    });

    testWidgets('not found, an error, and 200% text', (tester) async {
      var status = 404;
      final test = await adminSignedIn({
        'GET /v1/admin/users/u-1/package': (_) => failure(status, 'X'),
        'GET /v1/admin/organisations/org-1/package': (_) => accountJson(),
        'GET /v1/admin/packages': (_) => packagesJson(),
      });
      await pumpAdmin(
        tester,
        test,
        const AdminAccountPackageScreen(id: 'u-1', organisation: false),
      );
      expect(find.text('We could not find that account'), findsOneWidget);
      status = 500;
      await pumpAdmin(
        tester,
        test,
        const AdminAccountPackageScreen(
          id: 'u-1',
          organisation: false,
          key: Key('again'),
        ),
      );
      expect(find.text('API says X'), findsOneWidget);

      await pumpAdmin(
        tester,
        test,
        const AdminAccountPackageScreen(id: 'org-1', organisation: true),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Sample Estates'), findsOneWidget);
    });
  });

  group('featured and sponsored', () {
    testWidgets('lists, filters by status and pages', (tester) async {
      final test = await adminSignedIn({
        'GET /v1/admin/placements': (req) {
          final page = int.parse(req.url.queryParameters['page'] ?? '1');
          return {
            'items': [
              placementJson(id: 'pl-$page'),
              placementJson(id: 'pl-s$page', status: 'SCHEDULED', note: null),
              placementJson(
                id: 'pl-e$page',
                status: 'ENDED',
                endedAt: '2026-12-05T08:00:00Z',
                reason: 'Refunded',
              ),
            ],
            'page': page,
            'page_size': 3,
            'total': 6,
          };
        },
      });
      await pumpAdmin(tester, test, const AdminPlacementsScreen());
      expect(find.byKey(const Key('placement-pl-1')), findsOneWidget);
      expect(find.byKey(const Key('placement-end-pl-1')), findsOneWidget);
      expect(find.text('End now'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.byKey(const Key('placement-end-pl-e1')), findsNothing);
      expect(find.text('Note: Invoice 12'), findsNWidgets(2));
      expect(find.text('Ended: Refunded'), findsOneWidget);
      expect(find.textContaining('RP-ZW-10001 · ZW ·'), findsNWidgets(3));
      expect(find.textContaining('granted by Nyasha Admin'), findsNWidgets(3));
      expect(
        sent(test, 'GET', '/v1/admin/placements').single.url.queryParameters,
        {'page': '1'},
      );

      await tapShown(tester, find.byKey(const Key('page-next')));
      expect(find.byKey(const Key('placement-pl-2')), findsOneWidget);
      expect(
        sent(test, 'GET', '/v1/admin/placements').last.url.queryParameters,
        {'page': '2'},
      );

      await tapShown(
        tester,
        find.byKey(const Key('placement-status-SCHEDULED')),
      );
      expect(
        sent(test, 'GET', '/v1/admin/placements').last.url.queryParameters,
        {'page': '1', 'status': 'SCHEDULED'},
      );
    });

    testWidgets('empty, error and retry', (tester) async {
      var fail = true;
      final test = await adminSignedIn({
        'GET /v1/admin/placements': (_) => fail
            ? failure(500, 'BROKEN')
            : {'items': [], 'page': 1, 'page_size': 20, 'total': 0},
      });
      await pumpAdmin(tester, test, const AdminPlacementsScreen());
      expect(find.text('API says BROKEN'), findsOneWidget);
      fail = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.text('No placements here'), findsOneWidget);
    });

    testWidgets('finds a listing and grants a placement', (tester) async {
      var found = false;
      var grant = 'overlap';
      final test = await adminSignedIn({
        'GET /v1/admin/placements': (_) => {
          'items': [],
          'page': 1,
          'page_size': 20,
          'total': 0,
        },
        'GET /v1/listings': (_) => {
          'items': found
              ? [
                  {
                    'id': 'l-1',
                    'title': 'House in Avondale',
                    'reference': 'RP-ZW-10001',
                  },
                ]
              : [],
        },
        'POST /v1/admin/placements': (_) => switch (grant) {
          'overlap' => failure(409, 'PLACEMENT_OVERLAP'),
          'field' => failure(
            400,
            'VALIDATION_FAILED',
            fields: {'ends_at': 'Choose when it ends.', 'kind': 'ignored'},
          ),
          _ => {'placement': placementJson(status: 'SCHEDULED')},
        },
      });
      await pumpAdmin(tester, test, const AdminPlacementsScreen());
      expect(find.text('Find the listing'), findsOneWidget);
      await tapShown(tester, find.byKey(const Key('placement-submit')));
      expect(
        find.text("Enter the listing's reference, such as RP-ZW-10001."),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('placement-reference')),
        ' RP-ZW-10001 ',
      );
      await tapShown(tester, find.byKey(const Key('placement-find')));
      expect(
        find.text('No public listing has this reference.'),
        findsOneWidget,
      );
      expect(sent(test, 'GET', '/v1/listings').last.url.queryParameters, {
        'reference': 'RP-ZW-10001',
        'page_size': '1',
      });
      found = true;
      await tapShown(tester, find.byKey(const Key('placement-submit')));
      expect(find.text('RP-ZW-10001: House in Avondale'), findsOneWidget);
      expect(find.text('Give the placement'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('placement-kind')));
      await tester.tap(find.text('Sponsored').last);
      await settle(tester);
      await tester.enterText(
        find.byKey(const Key('placement-subscription')),
        'sub-1',
      );
      await tester.enterText(find.byKey(const Key('placement-note')), 'Inv 9');

      // Starts: today, at 00:00 local unless a time is chosen.
      await tapShown(tester, find.byKey(const Key('placement-starts-day')));
      await tester.tap(find.text('OK'));
      await settle(tester);
      await tapShown(tester, find.byKey(const Key('placement-starts-time')));
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text('Start time: 00:00'), findsOneWidget);

      await tapShown(tester, find.byKey(const Key('placement-submit')));
      expect(find.textContaining('already has a placement'), findsOneWidget);
      final body = bodyOf(sent(test, 'POST', '/v1/admin/placements').last);
      expect(body['listing_id'], 'l-1');
      expect(body['kind'], 'SPONSORED');
      expect(body['ends_at'], '');
      expect(body['subscription_id'], 'sub-1');
      expect(body['note'], 'Inv 9');
      expect(
        body['starts_at'],
        matches(RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:00Z$')),
      );
      final now = DateTime.now();
      expect(
        body['starts_at'],
        rfc3339Utc(DateTime(now.year, now.month, now.day)),
      );

      grant = 'field';
      await tapShown(tester, find.byKey(const Key('placement-submit')));
      expect(find.text('Choose when it ends.'), findsOneWidget);
      expect(find.text('ignored'), findsNothing);

      grant = 'ok';
      await tapShown(tester, find.byKey(const Key('placement-submit')));
      expect(
        find.textContaining('RP-ZW-10001 is featured from'),
        findsOneWidget,
      );
      expect(find.text('Find the listing'), findsOneWidget);
      expect(sent(test, 'GET', '/v1/admin/placements').length, 2);

      // Editing the reference clears a found listing.
      found = true;
      await tester.enterText(
        find.byKey(const Key('placement-reference')),
        'RP',
      );
      await tapShown(tester, find.byKey(const Key('placement-find')));
      expect(find.byKey(const Key('placement-found')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('placement-reference')),
        'RQ',
      );
      await tester.pump();
      expect(find.byKey(const Key('placement-found')), findsNothing);
    });

    testWidgets('ends and cancels placements', (tester) async {
      var answer = 'ended';
      final test = await adminSignedIn({
        'GET /v1/admin/placements': (_) => {
          'items': [
            placementJson(),
            placementJson(id: 'pl-2', status: 'SCHEDULED'),
          ],
          'page': 1,
          'page_size': 20,
          'total': 2,
        },
        'POST /v1/admin/placements/pl-1/end': (_) => switch (answer) {
          'ended' => failure(409, 'PLACEMENT_ENDED'),
          'reason' => failure(
            400,
            'VALIDATION_FAILED',
            fields: {'reason': 'Say why.'},
          ),
          _ => {'placement': placementJson(status: 'ENDED')},
        },
        'POST /v1/admin/placements/pl-2/end': (_) => {
          'placement': placementJson(id: 'pl-2', status: 'ENDED'),
        },
      });
      await pumpAdmin(tester, test, const AdminPlacementsScreen());
      await tapShown(tester, find.byKey(const Key('placement-end-pl-1')));
      expect(find.text('End this placement now?'), findsOneWidget);
      expect(
        find.text(
          'House in Avondale stops showing “Featured” at once. Nothing is '
          'refunded here.',
        ),
        findsOneWidget,
      );
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('This placement has already ended.'), findsOneWidget);
      answer = 'reason';
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(find.text('Say why.'), findsOneWidget);
      answer = 'ok';
      await tapShown(tester, find.byKey(const Key('dialog-confirm')));
      expect(bodyOf(sent(test, 'POST', '/v1/admin/placements/pl-1/end').last), {
        'reason': '',
      });
      expect(
        find.text(
          'The placement of RP-ZW-10001 has ended. The listing no longer '
          'shows it.',
        ),
        findsOneWidget,
      );

      await tapShown(tester, find.byKey(const Key('placement-end-pl-2')));
      expect(find.text('Cancel this placement?'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('dialog-reason')), 'Moved');
      await tapShown(tester, find.text('Cancel the placement'));
      expect(
        bodyOf(sent(test, 'POST', '/v1/admin/placements/pl-2/end').single),
        {'reason': 'Moved'},
      );
    });

    testWidgets('role gate and 200% text', (tester) async {
      var test = await adminSignedIn({}, roles: ['SUPPORT']);
      await pumpAdmin(tester, test, const AdminPlacementsScreen());
      expect(
        find.text('You do not have access to the paid placements'),
        findsOneWidget,
      );

      test = await adminSignedIn(
        {
          'GET /v1/admin/placements': (_) => {
            'items': [placementJson()],
            'page': 1,
            'page_size': 20,
            'total': 1,
          },
        },
        roles: ['FINANCE_ADMIN'],
      );
      await pumpAdmin(
        tester,
        test,
        const AdminPlacementsScreen(),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('House in Avondale'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('House in Avondale'), findsOneWidget);
    });
  });
}
