import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/features/admin/insights/analytics_screen.dart';
import 'package:rightproperty365/features/admin/insights/insights_data.dart';
import 'package:rightproperty365/features/admin/insights/reports_screen.dart';
import 'package:rightproperty365/features/admin/kit/admin_countries.dart';
import 'package:rightproperty365/features/admin/kit/admin_format.dart';
import 'package:rightproperty365/features/admin/kit/admin_widgets.dart';

import 'admin_pages_support.dart';
import 'support.dart' show TestServices, pumpInApp;
import 'work_test.dart' show failure, settle;

final countries = {
  'data': [
    {'code': 'ZW', 'name': 'Zimbabwe', 'currency_code': 'USD'},
    {'code': 'ZA', 'name': 'South Africa', 'currency_code': 'ZAR'},
    {'code': 'BW', 'name': 'Botswana', 'currency_code': 'BWP'},
  ],
};

final reference = {
  'sets': {
    'account_roles': [
      {'code': 'AGENT', 'label': 'Independent Agent'},
    ],
  },
};

Map<String, dynamic> reportJson({List<Object> revenue = const []}) => {
  'from': '2026-11-03',
  'to': '2026-12-02T00:00:00Z',
  'market_codes': null,
  'new_users': {
    'total': 7,
    'rows': [
      {'group': 'AGENT', 'market_code': 'ZW', 'count': 3},
      {'group': 'AGENT', 'market_code': 'ZA', 'count': 1},
      {'group': 'NONE', 'market_code': null, 'count': 3},
    ],
  },
  'listings': {
    'total': 5,
    'rows': [
      {'group': 'PENDING_REVIEW', 'market_code': 'ZW', 'count': 2},
      {'group': 'PUBLISHED', 'market_code': 'ZW', 'count': 3},
    ],
  },
  'subscriptions': {
    'total': 2,
    'rows': [
      {'group': 'PENDING_PAYMENT', 'market_code': 'ZW', 'count': 2},
    ],
  },
  'leases': {'total': 0, 'rows': <Object>[]},
  'revenue': revenue,
};

const revenueRows = [
  {
    'currency_code': 'ZAR',
    'market_code': 'ZA',
    'total': '1030.5',
    'payments': 2,
  },
  {'currency_code': 'USD', 'market_code': null, 'total': '30', 'payments': 1},
];

Map<String, dynamic> analyticsJson({
  String period = '30d',
  bool empty = false,
}) => {
  'period': period,
  'from': '2026-11-01T00:00:00Z',
  'to': '2026-11-03',
  'totals': empty
      ? <String, int>{}
      : {
          'impressions': 400,
          'views': 200,
          'unique_views': 150,
          'contact_clicks': 20,
          'enquiries': 5,
          'saves': 9,
          'relists': 1,
        },
  'daily': empty
      ? <Object>[]
      : [
          {'date': '2026-11-01', 'views': 120, 'unique_views': 90},
          {'date': '2026-11-03', 'views': 80, 'unique_views': 60},
        ],
  'sources': empty
      ? <Object>[]
      : [
          {'key': 'search_engine', 'count': 150},
          {'key': 'mystery', 'count': 50},
        ],
  'devices': empty ? <String, int>{} : {'mobile': 160, 'desktop': 40},
  'refreshed_at': '2026-11-03T10:00:00Z',
  'filtered_bot_events': 3,
  'late_events_dropped': 1,
  'markets': [
    {
      'market_code': 'ZA',
      'totals': {'views': 50, 'enquiries': 0},
    },
    {'market': 'ZW', 'views': 150, 'unique_views': 100, 'enquiries': 5},
    {'market_code': 'BW', 'totals': <String, int>{}},
  ],
  'top_listings': [
    {
      'listing_id': 'l-1',
      'title': 'Garden flat',
      'reference': 'RP-1',
      'slug': 'garden-flat',
      'market_code': 'ZW',
      'views': 90,
      'unique_views': 70,
      'contact_clicks': 8,
      'enquiries': 3,
    },
    {
      'id': 'l-2',
      'title': '',
      'reference': 'RP-2',
      'totals': {'views': 40},
    },
  ],
};

String today() {
  final now = DateTime.now();
  return isoDay(DateTime.utc(now.year, now.month, now.day));
}

String daysAgo(int n) => isoDay(parseDay(today())!.subtract(Duration(days: n)));

Future<void> setDay(WidgetTester tester, String key, String? value) async {
  tester.widget<DayField>(find.byKey(Key(key))).onChanged(value);
  await tester.pump();
}

/// Opens a select field and picks [option] in its sheet.
Future<void> pick(WidgetTester tester, Finder field, String option) async {
  await tapShown(tester, field);
  await tester.tap(
    find
        .descendant(of: find.byType(BottomSheet), matching: find.text(option))
        .last,
  );
  await settle(tester);
}

Finder textHas(String part) => find.textContaining(part, skipOffstage: false);

void main() {
  setUp(forgetAdminCountries);

  group('report data', () {
    test('reads the summary, its sections and money', () {
      final r = ReportFigures.fromJson(reportJson(revenue: revenueRows));
      expect(r.from, '2026-11-03');
      expect(r.to, '2026-12-02');
      expect(r.marketCodes, isNull);
      final users = r.section('new_users');
      expect(users.total, 7);
      expect(users.spansMarkets, isTrue);
      expect(users.groups.first.group, 'AGENT');
      expect(users.groups.first.total, 4);
      expect(users.groups.first.byMarket, {'ZW': 3, 'ZA': 1});
      expect(r.section('listings').spansMarkets, isFalse);
      expect(r.section('agreements').total, 0);
      // Sorted by currency, then country.
      expect(r.revenue.map((x) => x.currency), ['USD', 'ZAR']);
      expect(r.revenue.last.total, '1030.5');
      expect(r.revenue.last.payments, 2);
    });

    test('tolerates missing fields', () {
      final r = ReportFigures.fromJson({
        'market_codes': ['ZW'],
        'listings': {
          'rows': [
            {'count': '4'},
            'junk',
          ],
        },
        'revenue': [
          {'payments': 1},
        ],
      });
      expect(r.from, '');
      expect(r.marketCodes, ['ZW']);
      expect(r.section('listings').rows.single.group, 'NONE');
      expect(r.section('listings').rows.single.count, 4);
      expect(r.revenue.single.total, '0');
      expect(r.section('unknown').total, 0);
      expect(const ReportFigures(from: '', to: '').section('leases').total, 0);
    });

    test('names the groups', () {
      expect(
        reportGroupLabel('new_users', 'AGENT', {'AGENT': 'Agent'}),
        'Agent',
      );
      expect(reportGroupLabel('new_users', 'NONE'), 'No role');
      expect(reportGroupLabel('subscriptions', 'EXPIRED'), 'Ended');
      expect(reportGroupLabel('subscriptions', 'ODD_ONE'), 'Odd One');
      expect(
        reportGroupLabel('property_requests', 'ROUTING_EXCEPTION'),
        'Could not be sent to anyone',
      );
      expect(
        reportGroupLabel('listings', 'PENDING_REVIEW'),
        'Waiting for review',
      );
      expect(titleCaseCode('SOME__CODE'), 'Some Code');
    });
  });

  group('analytics data', () {
    test('reads the report', () {
      final a = AdminAnalyticsReport.fromJson(analyticsJson());
      expect(a.from, '2026-11-01');
      expect(a.to, '2026-11-03');
      expect(a.total('views'), 200);
      expect(a.total('video_plays'), 0);
      expect(a.conversion, closeTo(0.025, 1e-9));
      expect(a.ctr, closeTo(0.1, 1e-9));
      expect(a.daily.length, 2);
      expect(a.sources.first, (key: 'search_engine', count: 150));
      expect(a.devices.first, (key: 'mobile', count: 160));
      expect(a.nearRealTime, isFalse);
      expect(a.filteredBotEvents, 3);
      expect(a.markets[1].code, 'ZW');
      expect(a.markets[1].totals['views'], 150);
      expect(a.markets[0].totals['views'], 50);
      expect(a.topListings[1].id, 'l-2');
      expect(a.topListings[1].views, 40);
      expect(a.topListings[1].name, 'Listing RP-2');
      expect(a.topListings[0].name, 'Garden flat');
      expect(const TopListingFigures(id: 'x').name, 'Untitled listing');
      expect(a.isEmpty, isFalse);
    });

    test('accepts other names and missing numbers', () {
      final a = AdminAnalyticsReport.fromJson({
        'period': '24h',
        'conversion': 0.5,
        'series': [
          {'day': '2026-11-02', 'impressions': 3},
          {'views': 1},
        ],
        'sources': [
          {'source': 'social', 'views': 2},
          {'device': 'tablet', 'value': '3'},
        ],
        'refreshed_at': null,
      });
      expect(a.nearRealTime, isTrue);
      expect(a.conversion, 0.5);
      expect(a.ctr, isNull);
      expect(a.daily.single.date, '2026-11-02');
      expect(a.daily.single.impressions, 3);
      expect(a.sources, [(key: 'social', count: 2), (key: 'tablet', count: 3)]);
      expect(a.devices, isEmpty);
      expect(a.from, isNull);
      expect(a.isEmpty, isFalse);
      expect(AdminAnalyticsReport.fromJson(const {}).isEmpty, isTrue);
      expect(AdminAnalyticsReport.fromJson(const {}).period, '30d');
    });

    test('writes rates', () {
      expect(rateText(0.042), '4.2%');
      expect(rateText(0.25), '25%');
      expect(rateText(1), '100%');
    });
  });

  group('requests', () {
    testWidgets('role names and administered countries', (tester) async {
      var overview = <String, dynamic>{
        'roles': [
          {'role': 'MARKET_ADMIN', 'market_code': 'ZW'},
          {'role': 'MARKET_ADMIN', 'market_code': 'BW'},
          {'role': 'SUPPORT', 'market_code': null},
        ],
      };
      final test = await adminSignedIn({
        'GET /v1/reference': (_) => failure(500, 'BROKEN'),
        'GET /v1/admin/overview': (_) => overview,
      });
      final repo = InsightsRepository(test.services.adminPortal.api);
      expect(await repo.roleLabels(), isEmpty);
      expect(await repo.administeredMarkets(), ['BW', 'ZW']);
      overview = {
        'roles': [
          {'role': 'MARKET_ADMIN', 'market_code': null},
        ],
      };
      expect(await repo.administeredMarkets(), isNull);
      overview = {'roles': <Object>[]};
      expect(await repo.administeredMarkets(), isNull);
      final broken = await adminSignedIn({});
      expect(
        await InsightsRepository(broken.services.adminPortal.api)
            .administeredMarkets(),
        isNull,
      );
    });
  });

  group('Reports page', () {
    Future<TestServices> open(
      WidgetTester tester, {
      List<String> roles = const ['SUPER_ADMIN'],
      Object Function(dynamic)? summary,
      double textScale = 1,
    }) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/reference': (_) => reference,
        'GET /v1/admin/reports/summary': (r) =>
            summary == null ? reportJson(revenue: revenueRows) : summary(r),
      }, roles: roles);
      await pumpInApp(
        tester,
        test,
        const AdminReportsScreen(),
        textScale: textScale,
        size: const Size(390, 14000),
      );
      await settle(tester);
      return test;
    }

    testWidgets('shows the figures for the default range', (tester) async {
      final test = await open(tester);
      final asked = sent(test, 'GET', '/v1/admin/reports/summary');
      expect(asked.single.url.query, isEmpty);
      expect(find.text('3 Nov 2026 to 2 Dec 2026 · every country'), findsOne);
      expect(find.byKey(const Key('report-tile-new_users')), findsOne);
      expect(textHas('USD 30.00'), findsOne);
      expect(textHas('ZAR 1,030.50'), findsOne);
      expect(textHas('USD, No country'), findsOne);
      expect(textHas('ZAR, South Africa'), findsOne);
      expect(textHas('2 payments'), findsOne);
      // Role names from the reference data, countries when they differ.
      expect(textHas('Independent Agent'), findsWidgets);
      expect(textHas('ZW (Zimbabwe) 3, ZA (South Africa) 1'), findsOne);
      expect(textHas('No role'), findsWidgets);
      expect(textHas('Awaiting payment'), findsWidgets);
      expect(textHas('Waiting for review'), findsWidgets);
      expect(textHas('None in this range.'), findsWidgets);
      // Every download for a Super Administrator.
      for (final kind in ['users', 'listings', 'subscriptions', 'payments']) {
        expect(
          find.byKey(Key('report-download-$kind'), skipOffstage: false),
          findsOne,
        );
      }
      await tapShown(tester, find.byKey(const Key('report-downloads-web')));
      expect(test.opened.last.path, '/admin/reports');
      await tapShown(tester, find.byKey(const Key('report-export-web')));
      expect(test.opened.length, 2);
    });

    testWidgets('checks the days before asking', (tester) async {
      final test = await open(tester);
      await setDay(tester, 'report-from', daysAgo(1));
      await setDay(tester, 'report-to', daysAgo(3));
      await tapShown(tester, find.byKey(const Key('report-show')));
      expect(
        find.text('The first day must be on or before the last day.'),
        findsOne,
      );
      final tomorrow = isoDay(parseDay(today())!.add(const Duration(days: 1)));
      await setDay(tester, 'report-from', daysAgo(3));
      await setDay(tester, 'report-to', tomorrow);
      await tapShown(tester, find.byKey(const Key('report-show')));
      expect(find.text('The last day cannot be in the future.'), findsOne);
      expect(sent(test, 'GET', '/v1/admin/reports/summary'), hasLength(1));

      await setDay(tester, 'report-to', daysAgo(1));
      await pick(
        tester,
        find.byKey(const ValueKey('report-market-3')),
        'Zimbabwe',
      );
      await tapShown(tester, find.byKey(const Key('report-show')));
      final q = sent(test, 'GET', '/v1/admin/reports/summary').last.url;
      expect(q.queryParameters, {
        'from': daysAgo(3),
        'to': daysAgo(1),
        'market': 'ZW',
      });
      await tapShown(tester, find.byKey(const Key('report-export-web')));
      expect(test.opened.last.queryParameters['market'], 'ZW');
    });

    testWidgets('quick ranges keep the country', (tester) async {
      final test = await open(tester);
      for (final (days, back) in const [(7, 6), (30, 29), (365, 364)]) {
        await tapShown(tester, find.byKey(Key('report-last-$days')));
        final q = sent(test, 'GET', '/v1/admin/reports/summary').last.url;
        expect(q.queryParameters, {'from': daysAgo(back), 'to': today()});
      }
    });

    testWidgets('shows field errors from the API', (tester) async {
      var bad = false;
      final test = await open(
        tester,
        summary: (_) => bad
            ? failure(
                422,
                'VALIDATION_FAILED',
                fields: {'from': 'must be a date', 'to': 'is too far back.'},
              )
            : reportJson(),
      );
      expect(textHas('No payments were recorded in this range.'), findsOne);
      bad = true;
      await tapShown(tester, find.byKey(const Key('report-last-7')));
      expect(find.text('First day must be a date.'), findsOne);
      expect(find.text('Last day is too far back.'), findsOne);
      expect(find.byKey(const Key('admin-retry')), findsNothing);
      expect(sent(test, 'GET', '/v1/admin/reports/summary'), hasLength(2));
    });

    testWidgets('shows a load error and tries again', (tester) async {
      var broken = true;
      final test = await open(
        tester,
        summary: (_) => broken ? failure(500, 'BROKEN') : reportJson(),
      );
      expect(find.text('API says BROKEN'), findsOne);
      broken = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.byKey(const Key('report-range')), findsOne);
      expect(sent(test, 'GET', '/v1/admin/reports/summary'), hasLength(2));
    });

    testWidgets('names the countries reported on', (tester) async {
      await open(
        tester,
        summary: (_) => {
          ...reportJson(),
          'market_codes': ['ZW', 'XX'],
        },
      );
      expect(textHas('· Zimbabwe, XX'), findsOne);
    });

    testWidgets('downloads follow the roles', (tester) async {
      await open(tester, roles: ['FINANCE_ADMIN']);
      expect(
        find.byKey(const Key('report-download-users'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const Key('report-download-payments'), skipOffstage: false),
        findsOne,
      );
    });

    testWidgets('no downloads card without an export role', (tester) async {
      await open(tester, roles: ['PLATFORM_ADMIN']);
      expect(
        find.byKey(const Key('report-download-payments'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const Key('report-download-users'), skipOffstage: false),
        findsOne,
      );
    });

    testWidgets('is closed to other administrators', (tester) async {
      final test = await open(tester, roles: ['MARKET_ADMIN']);
      expect(find.text('You do not have access to the reports'), findsOne);
      expect(sent(test, 'GET', '/v1/admin/reports/summary'), isEmpty);
    });

    testWidgets('reads at twice the text size', (tester) async {
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('report-range')), findsOne);
    });
  });

  group('Analytics page', () {
    Future<TestServices> open(
      WidgetTester tester, {
      List<String> roles = const ['SUPER_ADMIN'],
      Object Function(dynamic)? summary,
      List<Object> overviewRoles = const [],
      double textScale = 1,
    }) async {
      final test = await adminSignedIn({
        'GET /v1/countries': (_) => countries,
        'GET /v1/admin/overview': (_) => {'roles': overviewRoles},
        'GET /v1/admin/analytics/summary': (r) =>
            summary == null ? analyticsJson() : summary(r),
      }, roles: roles);
      await pumpInApp(
        tester,
        test,
        const AdminAnalyticsScreen(),
        textScale: textScale,
        size: const Size(390, 14000),
      );
      await settle(tester);
      return test;
    }

    List<Uri> asked(TestServices test) => [
      for (final r in sent(test, 'GET', '/v1/admin/analytics/summary')) r.url,
    ];

    testWidgets('shows the figures', (tester) async {
      final test = await open(tester);
      expect(asked(test).single.queryParameters, {'period': '30d'});
      expect(find.text('1 November 2026 to 3 November 2026'), findsOne);
      expect(find.byKey(const Key('analytics-tile-views')), findsOne);
      expect(textHas('2.5%'), findsWidgets);
      expect(textHas('10%'), findsWidgets);
      expect(
        find.text(
          '200 listing views from 1 November 2026 to 3 November 2026. '
          'Busiest day: 1 November 2026, with 120 listing views.',
        ),
        findsOne,
      );
      expect(textHas('50% of seen in lists'), findsOne);
      expect(textHas('Search engines'), findsOne);
      expect(textHas('mystery'), findsOne);
      expect(textHas('Phones'), findsOne);
      expect(textHas('Computers'), findsOne);
      expect(textHas('conversion No views'), findsWidgets);
      expect(textHas('conversion 3.3%'), findsOne);
      expect(textHas('Reference RP-1'), findsOne);
      expect(textHas('Country ZW'), findsOne);
      expect(textHas('Listing RP-2'), findsOne);
      expect(textHas('Figures up to date at'), findsOne);
      expect(textHas('Left out: 3 events from bots'), findsOne);
      expect(textHas('1 event that arrived'), findsOne);
      expect(textHas('every 15 minutes'), findsOne);

      await tapShown(tester, find.byKey(const Key('top-listing-l-1')));
      expect(test.opened.last.path, '/listings/garden-flat');
      await tapShown(tester, find.byKey(const Key('analytics-export-web')));
      expect(test.opened.last.path, '/admin/analytics');
      expect(test.opened.last.queryParameters, {'period': '30d'});
      await tapShown(tester, find.byKey(const Key('analytics-how')));
      expect(test.opened.last.path, '/analytics-definitions');
    });

    testWidgets('changes the period and the country', (tester) async {
      final test = await open(tester);
      await pick(
        tester,
        find.byKey(const Key('analytics-period')),
        'Last 7 days',
      );
      expect(asked(test).last.queryParameters, {'period': '7d'});
      await pick(
        tester,
        find.byKey(const Key('analytics-market')),
        'South Africa',
      );
      expect(asked(test).last.queryParameters, {
        'period': '7d',
        'market': 'ZA',
      });
      // With a country chosen the country is not repeated per listing.
      expect(textHas('Country ZW'), findsNothing);
      await tapShown(tester, find.byKey(const Key('analytics-show')));
      expect(asked(test), hasLength(4));
    });

    testWidgets('checks chosen dates', (tester) async {
      final test = await open(tester);
      await pick(
        tester,
        find.byKey(const Key('analytics-period')),
        'Choose dates',
      );
      expect(asked(test), hasLength(1));
      await tapShown(tester, find.byKey(const Key('analytics-show')));
      expect(find.text('Enter the first day.'), findsOne);
      expect(find.text('Enter the last day.'), findsOne);
      expect(
        find.text('Choose the first and last day, then press Show.'),
        findsOne,
      );
      expect(find.byKey(const Key('analytics-tile-views')), findsNothing);

      await setDay(tester, 'analytics-from', daysAgo(1));
      await setDay(tester, 'analytics-to', daysAgo(2));
      await tapShown(tester, find.byKey(const Key('analytics-show')));
      expect(
        find.text('The first day must be on or before the last day.'),
        findsOne,
      );
      await setDay(
        tester,
        'analytics-to',
        isoDay(parseDay(today())!.add(const Duration(days: 1))),
      );
      await tapShown(tester, find.byKey(const Key('analytics-show')));
      expect(find.text('The last day cannot be after today.'), findsOne);
      // Changing the country does not ask while the dates are wrong.
      await pick(tester, find.byKey(const Key('analytics-market')), 'Botswana');
      expect(asked(test), hasLength(1));

      await setDay(tester, 'analytics-from', daysAgo(5));
      await setDay(tester, 'analytics-to', daysAgo(2));
      await tapShown(tester, find.byKey(const Key('analytics-show')));
      expect(asked(test).last.queryParameters, {
        'period': 'custom',
        'from': daysAgo(5),
        'to': daysAgo(2),
        'market': 'BW',
      });
      expect(find.byKey(const Key('analytics-tile-views')), findsOne);
      // Back to a set period.
      await pick(
        tester,
        find.byKey(const Key('analytics-period')),
        'Last 24 hours',
      );
      expect(asked(test).last.queryParameters, {
        'period': '24h',
        'market': 'BW',
      });
    });

    testWidgets('says when nothing was counted', (tester) async {
      await open(
        tester,
        summary: (_) => {
          ...analyticsJson(period: '24h', empty: true),
          'refreshed_at': null,
          'from': '2026-11-02',
          'to': '2026-11-02',
        },
      );
      expect(find.text('No views yet'), findsOne);
      expect(find.text('2 November 2026'), findsOne);
      expect(find.byKey(const Key('analytics-export')), findsNothing);
      expect(find.byKey(const Key('analytics-top')), findsNothing);
      expect(textHas('We could not tell when'), findsOne);
      expect(textHas('counted as events arrive'), findsOne);
    });

    testWidgets('a day with no views and no sources', (tester) async {
      await open(
        tester,
        summary: (_) => {
          'period': '24h',
          'to': '2026-11-02',
          'totals': {'impressions': 5},
          'daily': <Object>[],
          'top_listings': <Object>[],
        },
      );
      expect(find.text('2 November 2026'), findsOne);
      expect(
        find.text('No listing views from 2 November 2026 to 2 November 2026.'),
        findsOne,
      );
      expect(
        find.text('Near real time: these figures may still change.'),
        findsOne,
      );
      expect(textHas('No listing views in this period.'), findsWidgets);
      expect(textHas('No listing had a view in this period.'), findsOne);
      expect(find.text('No views yet'), findsWidgets);
      expect(find.byKey(const Key('analytics-countries')), findsNothing);
    });

    testWidgets('no days at all', (tester) async {
      await open(
        tester,
        summary: (_) => {
          'totals': {'views': 1},
        },
      );
      expect(find.text('No listing views in this period.'), findsWidgets);
      expect(find.byKey(const Key('analytics-dates')), findsNothing);
    });

    testWidgets('shows a load error and tries again', (tester) async {
      var broken = true;
      final test = await open(
        tester,
        summary: (_) => broken ? failure(503, 'DOWN') : analyticsJson(),
      );
      expect(find.text('API says DOWN'), findsOne);
      broken = false;
      await tapShown(tester, find.byKey(const Key('admin-retry')));
      expect(find.byKey(const Key('analytics-tile-views')), findsOne);
      expect(asked(test), hasLength(2));
    });

    testWidgets('a Market Administrator of one country', (tester) async {
      final test = await open(
        tester,
        roles: ['MARKET_ADMIN'],
        overviewRoles: [
          {'role': 'MARKET_ADMIN', 'market_code': 'ZW'},
        ],
      );
      expect(
        find.text('You see Zimbabwe, the country you administer.'),
        findsOne,
      );
      expect(find.byKey(const Key('analytics-market')), findsNothing);
      expect(asked(test).single.queryParameters['market'], 'ZW');
    });

    testWidgets('a Market Administrator of several countries', (tester) async {
      final test = await open(
        tester,
        roles: ['MARKET_ADMIN'],
        overviewRoles: [
          {'role': 'MARKET_ADMIN', 'market_code': 'ZW'},
          {'role': 'MARKET_ADMIN', 'market_code': 'BW'},
        ],
      );
      expect(find.text('All your countries'), findsOne);
      await tapShown(tester, find.byKey(const Key('analytics-market')));
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('South Africa'),
        ),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Botswana'),
        ),
      );
      await settle(tester);
      expect(asked(test).last.queryParameters['market'], 'BW');
    });

    testWidgets('is closed to other administrators', (tester) async {
      final test = await open(tester, roles: ['FINANCE_ADMIN']);
      expect(find.text('You do not have access to analytics'), findsOne);
      expect(asked(test), isEmpty);
    });

    testWidgets('reads at twice the text size', (tester) async {
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('analytics-tile-views')), findsOne);
    });
  });
}
