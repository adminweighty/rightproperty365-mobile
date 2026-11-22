import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/app/router.dart';
import 'package:rightproperty365/core/market_time.dart';
import 'package:rightproperty365/core/viewer_time.dart';
import 'package:rightproperty365/features/auth/data/auth_models.dart';
import 'package:rightproperty365/features/auth/presentation/delete_account_screen.dart';
import 'package:rightproperty365/features/auth/presentation/time_zone_screen.dart';
import 'package:rightproperty365/features/inbox/lead_screen.dart';
import 'package:rightproperty365/features/listings/manage/my_listings.dart';
import 'package:rightproperty365/features/listings/manage/my_listings_screens.dart';

import 'searchable_select_test.dart' show openField;
import 'seeker_and_appointments_test.dart' show leadJson;
import 'support.dart';
import 'work_test.dart' show bodyOf, failure, serve, settle;

TimeZoneSetting zone(String name) =>
    TimeZoneSetting(mode: TimeZoneMode.zone, zone: name);

Map<String, dynamic> settingJson(String mode, [String? zone]) => {
  'mode': mode,
  'zone': zone,
  'market_code': 'ZW',
  'market_zone': 'Africa/Harare',
};

void main() {
  tearDown(() {
    ViewerTime.use(null);
    ViewerTime.deviceZoneForTests = null;
  });

  group('the setting', () {
    test('reads and writes the three modes', () {
      final s = TimeZoneSetting.fromJson(settingJson('ZONE', 'Europe/London'));
      expect(s.mode, TimeZoneMode.zone);
      expect(s.zone, 'Europe/London');
      expect(s.toJson(), {'mode': 'ZONE', 'zone': 'Europe/London'});
      expect(TimeZoneSetting.fromJson(settingJson('DEVICE')).toJson(), {
        'mode': 'DEVICE',
      });
      // An API without the setting: market time of Zimbabwe.
      expect(TimeZoneSetting.fromJson(null), TimeZoneSetting.fallback);
      expect(TimeZoneSetting.fallback.marketZone, 'Africa/Harare');
    });

    test('comes with the signed-in person', () {
      final user = User.fromJson({
        'id': 'u-1',
        'name': 'Tendai Ncube',
        'email': 'tendai@example.test',
        'time_zone': settingJson('ZONE', 'Asia/Tokyo'),
      });
      expect(user.timeZone.zone, 'Asia/Tokyo');
      expect(
        user.withTimeZone(TimeZoneSetting.fallback).timeZone.mode,
        TimeZoneMode.market,
      );
    });

    test('follows sign-in and goes back to market time at sign-out', () async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      test.auth.userChanged(
        test.auth.user!.withTimeZone(zone('Europe/London')),
      );
      expect(ViewerTime.label, 'London time');
      await test.auth.signOut();
      expect(ViewerTime.label, 'Harare time');
    });

    test('the picker offers the tz database and Harare', () {
      final zones = ViewerTime.zones();
      expect(zones, containsAll(['Africa/Harare', 'Europe/London', 'UTC']));
      expect(zones, isNot(contains('Local')));
      expect(zones.length, greaterThan(300));
    });
  });

  group('instants (class A)', () {
    test('market time by default, named', () {
      expect(
        ViewerTime.stamp(DateTime.utc(2030, 3, 1, 12, 5)),
        '1 Mar 2030, 14:05 (Harare time)',
      );
    });

    test('a zone with summer time', () {
      ViewerTime.use(zone('Europe/London'));
      expect(
        ViewerTime.stamp(DateTime.utc(2030, 1, 15, 12)),
        '15 Jan 2030, 12:00 (London time)',
      );
      expect(
        ViewerTime.stamp(DateTime.utc(2030, 7, 1, 12)),
        '1 Jul 2030, 13:00 (London time)',
      );
    });

    test('a zone a day ahead and a zone a day behind', () {
      final late = DateTime.utc(2030, 3, 1, 22, 30); // 00:30 on 2 Mar in Harare
      ViewerTime.use(zone('Pacific/Kiritimati'));
      expect(ViewerTime.stamp(late), '2 Mar 2030, 12:30 (Kiritimati time)');
      ViewerTime.use(zone('America/Los_Angeles'));
      final early = DateTime.utc(2030, 3, 1, 5); // 07:00 on 1 Mar in Harare
      expect(ViewerTime.stamp(early), '28 Feb 2030, 21:00 (Los Angeles time)');
      expect(ViewerTime.day(early), '28 Feb 2030');
    });

    test("the device's zone, read at display time", () {
      ViewerTime.use(const TimeZoneSetting(mode: TimeZoneMode.device));
      expect(ViewerTime.label, "your phone's time");
      ViewerTime.deviceZoneForTests = 'Asia/Tokyo';
      expect(
        ViewerTime.stamp(DateTime.utc(2030, 3, 1, 12)),
        '1 Mar 2030, 21:00 (Tokyo time)',
      );
    });

    testWidgets('a lead history shows in the chosen zone', (tester) async {
      final test = TestServices();
      ViewerTime.use(zone('Europe/London'));
      serve(test, {
        'GET /v1/agent/property-requests/req-9': (_) => {'request': leadJson()},
      });
      await pumpInApp(tester, test, const LeadScreen(requestId: 'req-9'));
      await settle(tester);
      expect(find.textContaining('(London time)'), findsWidgets);
      expect(find.textContaining('(Harare time)'), findsNothing);
    });
  });

  group('place-bound times (class B)', () {
    final at = DateTime.utc(2030, 3, 2, 8); // 10:00 in Harare

    test('the place first; nothing more when the clocks agree', () {
      expect(
        MarketTime.format(at, 'Africa/Harare'),
        'Sat 2 Mar 2030, 10:00 (Harare time)',
      );
    });

    test("the viewer's time alongside when it differs", () {
      ViewerTime.use(zone('Europe/London'));
      expect(
        MarketTime.format(at, 'Africa/Harare'),
        'Sat 2 Mar 2030, 10:00 (Harare time) (08:00 your time)',
      );
    });

    test('both dates when the day differs', () {
      ViewerTime.use(zone('America/Los_Angeles'));
      final morning = DateTime.utc(2030, 3, 2, 6); // 08:00 Sat in Harare
      expect(
        MarketTime.format(morning, 'Africa/Harare'),
        'Sat 2 Mar 2030, 08:00 (Harare time) (Fri 1 Mar, 22:00 your time)',
      );
    });
  });

  group('days that never move (classes C and D)', () {
    test('listing expiry is a market day whatever the viewer', () {
      final e = ListingExpiry.fromJson({
        'state': 'ACTIVE',
        'expires_at': '2030-03-01T22:30:00Z', // 2 Mar in Harare
        'days_left': 10,
      })!;
      expect(expiryDate(e), '2 Mar 2030');
      ViewerTime.use(zone('America/Los_Angeles'));
      expect(expiryDate(e), '2 Mar 2030');
    });
  });

  group('the screen', () {
    testWidgets('choose a zone and save it to the account', (tester) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      ViewerTime.deviceZoneForTests = 'Asia/Tokyo';
      Map<String, dynamic>? sent;
      serve(test, {
        'PUT /v1/me/time-zone': (r) {
          sent = bodyOf(r);
          return settingJson('ZONE', 'Europe/London');
        },
      });
      await pumpInApp(
        tester,
        test,
        TimeZoneScreen(now: DateTime.utc(2030, 7, 1, 12)),
      );
      await settle(tester);
      expect(find.textContaining('Now 14:00, UTC+02:00'), findsOneWidget);
      // Nothing changed yet.
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('tz-save'))).onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const Key('tz-zone')));
      await settle(tester);
      await openField(tester, const Key('tz-pick'));
      await tester.enterText(find.byKey(const Key('select-search')), 'london');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Europe/London (UTC+01:00)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Now 13:00, UTC+01:00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tz-save')));
      await settle(tester);
      expect(sent, {'mode': 'ZONE', 'zone': 'Europe/London'});
      expect(test.auth.user!.timeZone.zone, 'Europe/London');
      expect(ViewerTime.label, 'London time');
      expect(find.text('Times now show in London time.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets("the phone's zone is saved as a mode only", (tester) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      Map<String, dynamic>? sent;
      serve(test, {
        'PUT /v1/me/time-zone': (r) {
          sent = bodyOf(r);
          return settingJson('DEVICE');
        },
      });
      await pumpInApp(tester, test, const TimeZoneScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('tz-device')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('tz-save')));
      await settle(tester);
      expect(sent, {'mode': 'DEVICE'});
      expect(ViewerTime.label, "your phone's time");
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a zone the API refuses says so', (tester) async {
      final test = TestServices();
      await test.auth.signIn('tendai@example.test', 'pw');
      serve(test, {
        'PUT /v1/me/time-zone': (_) => failure(
          400,
          'VALIDATION_FAILED',
          fields: {'zone': 'is not a time zone'},
        ),
      });
      await pumpInApp(tester, test, const TimeZoneScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('tz-zone')));
      await settle(tester);
      await openField(tester, const Key('tz-pick'));
      await tester.enterText(find.byKey(const Key('select-search')), 'tokyo');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Asia/Tokyo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tz-save')));
      await settle(tester);
      expect(find.text('Choose a time zone from the list.'), findsOneWidget);
      expect(ViewerTime.label, 'Harare time');
    });

    testWidgets('the picker holds at 200% text', (tester) async {
      final test = TestServices();
      await pumpInApp(
        tester,
        test,
        const TimeZoneScreen(),
        textScale: 2,
        size: const Size(390, 3000),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('tz-zone')));
      await settle(tester);
      expect(tester.takeException(), isNull);
      for (final key in ['tz-market', 'tz-device', 'tz-zone', 'tz-save']) {
        expect(
          tester.getSize(find.byKey(Key(key))).height,
          greaterThanOrEqualTo(48),
        );
      }
      await openField(tester, const Key('tz-pick'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('offered in Account Management', (tester) async {
      final test = TestServices();
      await pumpInApp(tester, test, const AccountManagementScreen());
      await settle(tester);
      expect(find.byKey(const Key('open-time-zone')), findsOneWidget);
      expect(Routes.timeZone, '/account-management/time-zone');
    });
  });
}
