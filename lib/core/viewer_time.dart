/// The viewer's own time zone for showing times (API 0.62.0, display only).
///
/// Every time the app shows goes through here or [MarketTime]:
/// - class A, instants (created, sent, paid, notices, history): [stamp] or
///   [day], in the viewer's zone, with the zone named when a time of day
///   is shown;
/// - class B, place-bound times (appointments, slots, venue bookings,
///   inspections): [place] (and [MarketTime.format]), in the place's zone
///   with the viewer's time alongside when it differs;
/// - class C, calendar dates (`YYYY-MM-DD`): never converted, so they are
///   not formatted here;
/// - class D, organisation figures, "today" and listing expiry days: the
///   market's zone, [marketDay].
library;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:intl/intl.dart' show DateFormat;

import 'market_time.dart';

enum TimeZoneMode {
  market('MARKET'),
  device('DEVICE'),
  zone('ZONE');

  const TimeZoneMode(this.wire);
  final String wire;

  static TimeZoneMode from(Object? wire) =>
      values.firstWhere((m) => m.wire == wire, orElse: () => market);
}

/// `time_zone` of `/v1/me` and `/v1/me/time-zone`.
class TimeZoneSetting {
  const TimeZoneSetting({
    this.mode = TimeZoneMode.market,
    this.zone,
    this.marketCode = 'ZW',
    this.marketZone = 'Africa/Harare',
  });

  /// Before sign-in, or from an API without the setting: market time of the
  /// platform's home market.
  static const fallback = TimeZoneSetting();

  static TimeZoneSetting fromJson(Object? json) => switch (json) {
    final Map<String, dynamic> j => TimeZoneSetting(
      mode: TimeZoneMode.from(j['mode']),
      zone: j['zone'] as String?,
      marketCode: j['market_code'] as String? ?? 'ZW',
      marketZone: switch (j['market_zone']) {
        final String z when z.isNotEmpty => z,
        _ => 'Africa/Harare',
      },
    ),
    _ => fallback,
  };

  final TimeZoneMode mode;

  /// The IANA name when [mode] is [TimeZoneMode.zone].
  final String? zone;
  final String marketCode;
  final String marketZone;

  /// The body of `PUT /v1/me/time-zone`.
  Map<String, Object?> toJson() => {
    'mode': mode.wire,
    if (mode == TimeZoneMode.zone) 'zone': zone,
  };

  @override
  bool operator ==(Object other) =>
      other is TimeZoneSetting &&
      other.mode == mode &&
      other.zone == zone &&
      other.marketCode == marketCode &&
      other.marketZone == marketZone;

  @override
  int get hashCode => Object.hash(mode, zone, marketCode, marketZone);
}

abstract final class ViewerTime {
  static TimeZoneSetting _setting = TimeZoneSetting.fallback;

  /// The signed-in person's setting; [TimeZoneSetting.fallback] when
  /// signed out. Kept in step by the auth controller.
  static TimeZoneSetting get setting => _setting;
  static void use(TimeZoneSetting? setting) =>
      _setting = setting ?? TimeZoneSetting.fallback;

  /// Stands in for the phone's zone in tests (the test machine's own zone
  /// cannot be changed). Null reads the phone's clock.
  @visibleForTesting
  static String? deviceZoneForTests;

  /// The IANA zone standing in for the phone in tests; null on a phone,
  /// where the phone's own clock is read.
  static String? get deviceZone => deviceZoneForTests;

  /// The market's zone: "today", report days and listing expiry use it.
  static String get marketZone => _setting.marketZone;

  /// The viewer's IANA zone, or null for the phone's own clock.
  static String? get _zone => switch (_setting.mode) {
    TimeZoneMode.market => _setting.marketZone,
    TimeZoneMode.zone => _setting.zone ?? _setting.marketZone,
    TimeZoneMode.device => deviceZone,
  };

  /// [utc] on the viewer's clock.
  static DateTime local(DateTime utc) => switch (_zone) {
    final String zone => MarketTime.inZone(utc, zone),
    null => utc.toLocal(),
  };

  /// "Harare time", "London time", or "your phone's time".
  static String get label => switch (_zone) {
    final String zone => '${MarketTime.zoneName(zone)} time',
    null => "your phone's time",
  };

  /// Class A with a time of day: "22 Nov 2026, 14:05 (Harare time)".
  static String stamp(DateTime utc, {String pattern = 'd MMM y, HH:mm'}) =>
      '${DateFormat(pattern).format(local(utc))} ($label)';

  /// Class A, the day only, on the viewer's clock: "22 Nov 2026".
  static String day(DateTime utc, {String pattern = 'd MMM y'}) =>
      DateFormat(pattern).format(local(utc));

  /// Class A through an existing format: named when it shows a time of day.
  static String format(DateFormat format, DateTime utc) {
    final text = format.format(local(utc));
    return format.pattern!.contains(RegExp('[Hhjk]')) ? '$text ($label)' : text;
  }

  /// Class D: the day in the market's zone (listing expiry, "today").
  static String marketDay(DateTime utc, {String pattern = 'd MMM y'}) =>
      DateFormat(pattern).format(MarketTime.inZone(utc, marketZone));

  /// The viewer's clock differs from [placeZone] at [utc].
  static bool differs(DateTime utc, String placeZone) {
    final here = local(utc);
    final there = MarketTime.inZone(utc, placeZone);
    return here.hour != there.hour ||
        here.minute != there.minute ||
        here.day != there.day;
  }

  /// "(09:00 your time)" or, across midnight, "(Sun 22 Nov, 23:00 your
  /// time)"; empty when the viewer's clock agrees with [placeZone].
  static String alongside(DateTime utc, String placeZone) {
    if (!differs(utc, placeZone)) return '';
    final here = local(utc);
    final there = MarketTime.inZone(utc, placeZone);
    final sameDay =
        here.year == there.year &&
        here.month == there.month &&
        here.day == there.day;
    final when = DateFormat(sameDay ? 'HH:mm' : 'EEE d MMM, HH:mm')
        .format(here);
    return ' ($when your time)';
  }

  /// Class B: "Tue 18 Nov 2026, 14:30 (Harare time)", plus the viewer's
  /// time when it differs.
  static String place(DateTime utc, String placeZone) =>
      '${DateFormat('EEE d MMM y, HH:mm').format(MarketTime.inZone(utc, placeZone))} '
      '(${MarketTime.zoneName(placeZone)} time)${alongside(utc, placeZone)}';

  /// Zones offered in the picker: the bundled tz database and the link
  /// names the app resolves (Africa/Harare among them), sorted.
  static List<String> zones() => MarketTime.zoneNames();
}
