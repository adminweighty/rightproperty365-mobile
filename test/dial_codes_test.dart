import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rightproperty365/core/dial_codes.dart';
import 'package:rightproperty365/features/directory/data/profile.dart';
import 'package:rightproperty365/features/directory/presentation/profile_screen.dart';
import 'package:rightproperty365/features/property_requests/presentation/property_request_screen.dart';

import 'support.dart';

/// The listing request form, as a guest.
Future<TestServices> pumpRequestForm(
  WidgetTester tester, {
  double textScale = 1,
}) async {
  final test = TestServices();
  await pumpInApp(
    tester,
    test,
    Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: PropertyRequestForm(listing: sampleListings().listings.first),
      ),
    ),
    textScale: textScale,
    size: Size(390, textScale > 1 ? 6000 : 2600),
  );
  return test;
}

Future<void> fillAndSend(WidgetTester tester, String phone) async {
  await tester.enterText(find.byKey(const Key('name')), 'Test Customer');
  await tester.enterText(find.byKey(const Key('email')), 'test@example.com');
  await tester.enterText(find.byKey(const Key('phone')), phone);
  await tester.tap(find.byKey(const Key('consent')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('submit')));
  await tester.pumpAndSettle();
}

Future<void> pickCountry(WidgetTester tester, String search, String row) async {
  await tester.tap(find.byKey(const Key('phone-country')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('select-search')), search);
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(row));
  await tester.pumpAndSettle();
}

void main() {
  group('dialing codes', () {
    test('every country once, by name, with a dialing code', () {
      expect(dialCountries.length, 240);
      expect({for (final c in dialCountries) c.iso}.length, 240);
      for (final c in dialCountries) {
        expect(c.iso, matches(RegExp(r'^[A-Z]{2}$')));
        expect(c.dial, matches(RegExp(r'^[1-9][0-9]{0,3}$')));
        expect(c.name, isNotEmpty);
      }
      expect(dialCountryOf('zw'), (iso: 'ZW', name: 'Zimbabwe', dial: '263'));
      expect(dialCountryOf('ZZ'), isNull);
      expect(dialCountryOf(defaultDialCountry)!.dial, '263');
    });

    test('a flag is the two letters as regional indicators', () {
      expect(flagEmoji('ZW'), '\u{1F1FF}\u{1F1FC}');
      expect(flagEmoji('gb'), '\u{1F1EC}\u{1F1E7}');
    });

    test('the code goes in front and one leading 0 is dropped', () {
      expect(toE164('ZW', '0772 123 456'), '+263772123456');
      expect(toE164('ZW', '772123456'), '+263772123456');
      expect(toE164('GB', '(020) 7946-0958'), '+442079460958');
      expect(toE164('ZA', '082 123 4567'), '+27821234567');
    });

    test('nothing typed is nothing to send', () {
      expect(toE164('ZW', ''), isNull);
      expect(toE164('ZW', '   '), isNull);
      expect(toE164('ZW', null), isNull);
      expect(toE164('ZW', '-'), isNull);
    });

    test('a number typed with its own + ignores the picker', () {
      expect(toE164('ZW', '+44 (20) 7946-0958'), '+442079460958');
      expect(toE164('ZW', '0044 20 7946 0958'), '+442079460958');
    });

    test('Italy keeps its leading 0', () {
      expect(toE164('IT', '06 1234 5678'), '+390612345678');
    });

    test('North America: the area code is not doubled', () {
      expect(toE164('US', '(415) 555-0132'), '+14155550132');
      expect(toE164('US', '1 415 555 0132'), '+14155550132');
      expect(toE164('JM', '555 0132'), '+18765550132');
      expect(toE164('JM', '876 555 0132'), '+18765550132');
      expect(toE164('JM', '1 876 555 0132'), '+18765550132');
    });
  });

  group('the enquiry form', () {
    testWidgets('starts on Zimbabwe and sends one E.164 number', (
      tester,
    ) async {
      final test = await pumpRequestForm(tester);
      expect(find.text('${flagEmoji('ZW')} +263'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Country dialing code, Zimbabwe, plus 263'),
        findsOneWidget,
      );
      // Nobody is told to type the country code themselves any more.
      expect(find.textContaining('Include the country code'), findsNothing);

      await fillAndSend(tester, '0772 123 456');
      expect(
        test.propertyRequests.drafts.single.contact.phone,
        '+263772123456',
      );
    });

    testWidgets('a country is found by name, ISO code or dialing code', (
      tester,
    ) async {
      final test = await pumpRequestForm(tester);

      await pickCountry(tester, 'united king', 'United Kingdom');
      expect(find.text('${flagEmoji('GB')} +44'), findsOneWidget);

      await pickCountry(tester, 'za', 'South Africa');
      expect(find.text('${flagEmoji('ZA')} +27'), findsOneWidget);

      await pickCountry(tester, '267', 'Botswana');
      expect(find.text('${flagEmoji('BW')} +267'), findsOneWidget);

      await fillAndSend(tester, '071 234 567');
      expect(test.propertyRequests.drafts.single.contact.phone, '+26771234567');
    });

    testWidgets('each row shows the flag, the code and the name', (
      tester,
    ) async {
      await pumpRequestForm(tester);
      await tester.tap(find.byKey(const Key('phone-country')));
      await tester.pumpAndSettle();
      expect(find.text('Country dialing code'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('select-search')), 'zimb');
      await tester.pumpAndSettle();
      expect(find.text('${flagEmoji('ZW')}  +263  Zimbabwe'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('select-search')), 'qqq');
      await tester.pumpAndSettle();
      expect(find.text('No matches'), findsOneWidget);
    });

    testWidgets('a number typed with + is sent as typed', (tester) async {
      final test = await pumpRequestForm(tester);
      await fillAndSend(tester, '+44 20 7946 0958');
      expect(
        test.propertyRequests.drafts.single.contact.phone,
        '+442079460958',
      );
    });

    testWidgets('a number that is too short is refused', (tester) async {
      final test = await pumpRequestForm(tester);
      await fillAndSend(tester, '077');
      expect(test.propertyRequests.drafts, isEmpty);
      expect(
        find.text('Enter a valid phone number, for example 077 123 4567'),
        findsOneWidget,
      );
    });

    testWidgets('the phone number stays optional for an email reply', (
      tester,
    ) async {
      final test = await pumpRequestForm(tester);
      await fillAndSend(tester, '');
      expect(test.propertyRequests.drafts.single.contact.phone, isNull);
    });

    testWidgets('holds at 200% text, with a 48dp picker', (tester) async {
      await pumpRequestForm(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      final size = tester.getSize(find.byKey(const Key('phone-country')));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      // The number field keeps room to type in.
      expect(
        tester.getSize(find.byKey(const Key('phone'))).width,
        greaterThan(100),
      );
    });

    testWidgets('the profile enquiry form has the same picker', (tester) async {
      final test = TestServices();
      await pumpInApp(
        tester,
        test,
        const ProfileEnquiryScreen(
          kind: DirectoryKind.serviceProviders,
          slug: 'sample-plumbers',
        ),
      );
      await tester.pumpAndSettle();
      await pickCountry(tester, 'zambia', 'Zambia');
      await fillAndSend(tester, '0977 123 456');
      expect(
        test.businessEnquiries.drafts.single.contact.phone,
        '+260977123456',
      );
    });
  });
}
