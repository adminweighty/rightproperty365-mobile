import '../../../core/api/api_client.dart';

/// `YYYY-MM-DD` of a calendar day.
String dayWire(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// A stored span of nights a short stay cannot be booked.
class BlockedNights {
  const BlockedNights({
    required this.first,
    required this.last,
    required this.reason,
    this.note,
  });

  static BlockedNights? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final first = DateTime.tryParse(json['first_night'] as String? ?? '');
    final last = DateTime.tryParse(json['last_night'] as String? ?? '');
    if (first == null || last == null) return null;
    return BlockedNights(
      first: first,
      last: last,
      reason: json['reason'] as String? ?? 'BLOCKED',
      note: json['note'] as String?,
    );
  }

  final DateTime first;

  /// Inclusive.
  final DateTime last;

  /// `BLOCKED` (the owner's choice) or `BOOKED` (taken). Private.
  final String reason;
  final String? note;

  String get reasonLabel => reason == 'BOOKED' ? 'Booked' : 'Blocked';
}

/// The calendar of a short stay as its lister sees it
/// (`GET /v1/me/listings/{id}/availability`).
class StayCalendar {
  const StayCalendar({
    required this.from,
    required this.to,
    this.minNights = 1,
    this.maxGuests,
    this.ranges = const [],
    this.timezone = '',
  });

  factory StayCalendar.fromJson(Map<String, dynamic> json) {
    final window = json['window'];
    final today = DateTime.now();
    return StayCalendar(
      from:
          DateTime.tryParse(window is Map ? '${window['from']}' : '') ??
          DateTime(today.year, today.month, today.day),
      to:
          DateTime.tryParse(window is Map ? '${window['to']}' : '') ??
          DateTime(today.year + 1, today.month, today.day),
      minNights: (json['min_nights'] as num?)?.toInt() ?? 1,
      maxGuests: (json['max_guests'] as num?)?.toInt(),
      timezone: json['timezone'] as String? ?? '',
      ranges: [
        for (final r in (json['ranges'] as List?) ?? const [])
          ?BlockedNights.fromJson(r),
      ],
    );
  }

  /// The booking window: changes must lie inside it.
  final DateTime from;
  final DateTime to;
  final int minNights;
  final int? maxGuests;
  final List<BlockedNights> ranges;
  final String timezone;
}

/// The hours a venue is open on one weekday (1 = Monday .. 7 = Sunday).
typedef OpeningRange = ({int weekday, String opens, String closes});

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

final _clock = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$|^24:00$');
final _money = RegExp(r'^\d{1,9}(\.\d{1,3})?$');

/// Hire by the hour of a showroom, hall or similar
/// (`/v1/me/listings/{id}/hourly`, API 0.33.0).
class HourlySettings {
  const HourlySettings({
    this.eligible = true,
    this.configured = false,
    this.enabled = false,
    this.currencies = const [],
    this.currency = '',
    this.ratePerHour = '',
    this.incrementMinutes = 60,
    this.minMinutes = 60,
    this.maxMinutes = 480,
    this.bufferMinutes = 0,
    this.capacity = 1,
    this.deposit = '',
    this.openingHours = const [],
    this.exceptions = const [],
    this.fees = const [],
    this.cancellationPolicy = '',
    this.freeCancellationHours = 24,
    this.leadTimeHours = 24,
    this.horizonDays = 90,
  });

  factory HourlySettings.fromJson(Map<String, dynamic> json) {
    int whole(String key, int fallback) =>
        (json[key] as num?)?.toInt() ?? fallback;
    List<Map<String, dynamic>> maps(String key) => [
      for (final x in (json[key] as List?) ?? const [])
        if (x is Map<String, dynamic>) x,
    ];
    final currencies = [
      for (final c in (json['currencies'] as List?) ?? const [])
        if (c is String) c,
    ];
    return HourlySettings(
      eligible: json['eligible'] != false,
      configured: json['configured'] == true,
      enabled: json['enabled'] == true,
      currencies: currencies,
      currency:
          json['currency'] as String? ??
          (currencies.isEmpty ? '' : currencies.first),
      ratePerHour: json['rate_per_hour'] as String? ?? '',
      incrementMinutes: whole('increment_minutes', 60),
      minMinutes: whole('min_minutes', 60),
      maxMinutes: whole('max_minutes', 480),
      bufferMinutes: whole('cleaning_buffer_minutes', 0),
      capacity: whole('capacity', 1),
      deposit: json['deposit'] as String? ?? '',
      openingHours: [
        for (final h in maps('opening_hours'))
          (
            weekday: (h['weekday'] as num?)?.toInt() ?? 1,
            opens: h['opens'] as String? ?? '',
            closes: h['closes'] as String? ?? '',
          ),
      ],
      exceptions: maps('exceptions'),
      fees: maps('fees'),
      cancellationPolicy: json['cancellation_policy'] as String? ?? '',
      freeCancellationHours: whole('free_cancellation_hours', 24),
      leadTimeHours: whole('lead_time_hours', 24),
      horizonDays: whole('horizon_days', 90),
    );
  }

  /// False for a property type that cannot be let by the hour.
  final bool eligible;
  final bool configured;
  final bool enabled;

  /// The currencies of the listing's country.
  final List<String> currencies;
  final String currency;
  final String ratePerHour;
  final int incrementMinutes;
  final int minMinutes;
  final int maxMinutes;
  final int bufferMinutes;
  final int capacity;
  final String deposit;
  final List<OpeningRange> openingHours;

  /// Days with their own hours, or closed. Kept as the API sent them.
  final List<Map<String, dynamic>> exceptions;

  /// Taxes and fees with their dates. Kept as the API sent them: they are
  /// set on the website.
  final List<Map<String, dynamic>> fees;
  final String cancellationPolicy;
  final int freeCancellationHours;
  final int leadTimeHours;
  final int horizonDays;

  HourlySettings copyWith({
    bool? enabled,
    String? currency,
    String? ratePerHour,
    int? incrementMinutes,
    int? minMinutes,
    int? maxMinutes,
    int? bufferMinutes,
    int? capacity,
    String? deposit,
    List<OpeningRange>? openingHours,
    List<Map<String, dynamic>>? exceptions,
    String? cancellationPolicy,
    int? freeCancellationHours,
    int? leadTimeHours,
    int? horizonDays,
  }) => HourlySettings(
    eligible: eligible,
    configured: configured,
    currencies: currencies,
    fees: fees,
    enabled: enabled ?? this.enabled,
    currency: currency ?? this.currency,
    ratePerHour: ratePerHour ?? this.ratePerHour,
    incrementMinutes: incrementMinutes ?? this.incrementMinutes,
    minMinutes: minMinutes ?? this.minMinutes,
    maxMinutes: maxMinutes ?? this.maxMinutes,
    bufferMinutes: bufferMinutes ?? this.bufferMinutes,
    capacity: capacity ?? this.capacity,
    deposit: deposit ?? this.deposit,
    openingHours: openingHours ?? this.openingHours,
    exceptions: exceptions ?? this.exceptions,
    cancellationPolicy: cancellationPolicy ?? this.cancellationPolicy,
    freeCancellationHours: freeCancellationHours ?? this.freeCancellationHours,
    leadTimeHours: leadTimeHours ?? this.leadTimeHours,
    horizonDays: horizonDays ?? this.horizonDays,
  );

  /// What is wrong, by API field, checked as the API checks it.
  Map<String, String> problems() {
    final out = <String, String>{};
    if (currencies.isNotEmpty && !currencies.contains(currency)) {
      out['currency'] =
          "Choose one of the currencies of the listing's country.";
    }
    final rate = ratePerHour.trim();
    if (!_money.hasMatch(rate)) {
      out['rate_per_hour'] =
          'Type the rate per hour as a number, such as 50 or 50.00.';
    } else if (double.parse(rate) <= 0) {
      out['rate_per_hour'] = 'The rate per hour must be more than 0.';
    }
    if (minMinutes <= 0 || minMinutes % incrementMinutes != 0) {
      out['min_minutes'] = 'Choose a multiple of $incrementMinutes minutes.';
    }
    if (maxMinutes <= 0 || maxMinutes % incrementMinutes != 0) {
      out['max_minutes'] = 'Choose a multiple of $incrementMinutes minutes.';
    } else if (maxMinutes < minMinutes) {
      out['max_minutes'] =
          'The longest booking cannot be shorter than the shortest.';
    }
    if (capacity < 1) out['capacity'] = 'Type a whole number, 1 or more.';
    if (deposit.trim().isNotEmpty && !_money.hasMatch(deposit.trim())) {
      out['deposit'] = 'Type the deposit as a number, or leave it empty.';
    }
    for (final h in openingHours) {
      if (!_clock.hasMatch(h.opens) ||
          !_clock.hasMatch(h.closes) ||
          h.opens.compareTo(h.closes) >= 0) {
        out['opening_hours'] =
            '${weekdayNames[h.weekday - 1]}: type the hours as 08:00 to '
            '18:00, closing after opening.';
        break;
      }
    }
    if (enabled && openingHours.isEmpty) {
      out['opening_hours'] = 'Add the hours of at least one day.';
    }
    return out;
  }

  /// The full replacement a PUT carries.
  Map<String, dynamic> toBody() => {
    'enabled': enabled,
    'currency': currency,
    'rate_per_hour': ratePerHour.trim(),
    'increment_minutes': incrementMinutes,
    'min_minutes': minMinutes,
    'max_minutes': maxMinutes,
    'cleaning_buffer_minutes': bufferMinutes,
    'capacity': capacity,
    'deposit': deposit.trim().isEmpty ? null : deposit.trim(),
    'opening_hours': [
      for (final h in openingHours)
        {'weekday': h.weekday, 'opens': h.opens, 'closes': h.closes},
    ],
    'exceptions': [
      for (final e in exceptions)
        {
          'date': e['date'],
          'closed': e['closed'] == true,
          if (e['closed'] != true) 'opens': e['opens'],
          if (e['closed'] != true) 'closes': e['closes'],
          if (e['note'] != null) 'note': e['note'],
        },
    ],
    'fees': [
      for (final f in fees)
        {
          for (final key in const [
            'code',
            'label',
            'kind',
            'amount',
            'effective_from',
            'effective_to',
          ])
            if (f[key] != null) key: f[key],
        },
    ],
    'cancellation_policy': cancellationPolicy.trim(),
    'free_cancellation_hours': freeCancellationHours,
    'lead_time_hours': leadTimeHours,
    'horizon_days': horizonDays,
  };
}

/// The calendar, stay rules and hourly hire of the caller's listings.
class ListingExtrasRepository {
  ListingExtrasRepository(this._api);

  final ApiClient _api;

  String _path(String id) => '/v1/me/listings/${Uri.encodeComponent(id)}';

  Future<StayCalendar> calendar(String id) async =>
      StayCalendar.fromJson((await _api.get('${_path(id)}/availability')).body);

  /// Marks the nights [from]..[to] (inclusive) `AVAILABLE`, `BLOCKED` or
  /// `BOOKED`. Nothing here books or reserves anything for a guest.
  Future<StayCalendar> change(
    String id, {
    required DateTime from,
    required DateTime to,
    required String status,
    String? note,
  }) async {
    try {
      return StayCalendar.fromJson(
        (await _api.putJson('${_path(id)}/availability', {
          'changes': [
            {
              'from': dayWire(from),
              'to': dayWire(to),
              'status': status,
              if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            },
          ],
        })).body,
      );
    } on ApiFailure catch (failure) {
      final first = failure.fields.values.firstOrNull;
      throw first == null ? failure : failure.withMessage(first);
    }
  }

  Future<void> stayRules(String id, {int? minNights, int? maxGuests}) =>
      _api.patchJson('${_path(id)}/stay-rules', {
        'min_nights': ?minNights,
        'max_guests': ?maxGuests,
      });

  Future<HourlySettings> hourly(String id) async =>
      HourlySettings.fromJson((await _api.get('${_path(id)}/hourly')).body);

  Future<HourlySettings> saveHourly(String id, HourlySettings settings) async {
    try {
      return HourlySettings.fromJson(
        (await _api.putJson('${_path(id)}/hourly', settings.toBody())).body,
      );
    } on ApiFailure catch (failure) {
      throw failure.code == 'LISTING_NOT_ELIGIBLE'
          ? failure.withMessage(
              'This type of property cannot be let by the hour.',
            )
          : failure;
    }
  }
}
