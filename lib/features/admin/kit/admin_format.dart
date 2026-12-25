import 'dart:math' show Random;

import '../../../core/viewer_time.dart';
import '../admin_data.dart' show titleFromCode;

/// Builds `path?a=1&b=2`, leaving out null and empty values.
String withQuery(String path, Map<String, Object?> query) {
  final parts = [
    for (final e in query.entries)
      if (e.value != null && '${e.value}'.isNotEmpty)
        '${e.key}=${Uri.encodeQueryComponent('${e.value}')}',
  ];
  return parts.isEmpty ? path : '$path?${parts.join('&')}';
}

/// One page of a list the API pages by number.
class Paged<T> {
  const Paged(this.items, {this.page = 1, this.pageSize = 20, this.total = 0});

  /// Reads `{items, page, page_size, total}`; [read] turns one item.
  factory Paged.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) read, {
    String key = 'items',
  }) {
    final items = [
      for (final i in (json[key] as List?) ?? const [])
        if (i is Map<String, dynamic>) read(i),
    ];
    return Paged(
      items,
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['page_size'] as num?)?.toInt() ?? 20,
      total: (json['total'] as num?)?.toInt() ?? items.length,
    );
  }

  final List<T> items;
  final int page;
  final int pageSize;
  final int total;

  /// `ceil(total / page_size)`, at least 1.
  int get totalPages {
    final size = pageSize <= 0 ? 20 : pageSize;
    final pages = (total + size - 1) ~/ size;
    return pages < 1 ? 1 : pages;
  }
}

/// "1 account" / "3 accounts".
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

/// A decimal string as whole minor units ("30.5", 2 → 3050), exactly; null
/// when it is not a plain decimal.
BigInt? toMinor(String amount, [int decimals = 2]) {
  final m = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(amount.trim());
  if (m == null) return null;
  var fraction = m[3] ?? '';
  if (fraction.length > decimals) return null;
  fraction = fraction.padRight(decimals, '0');
  final value = BigInt.parse('${m[2]}$fraction');
  return m[1] == '-' ? -value : value;
}

/// Minor units back to a decimal string with [decimals] places.
String fromMinor(BigInt minor, [int decimals = 2]) {
  final negative = minor.isNegative;
  final digits = minor.abs().toString().padLeft(decimals + 1, '0');
  final whole = digits.substring(0, digits.length - decimals);
  final fraction = digits.substring(digits.length - decimals);
  return '${negative ? '-' : ''}$whole${decimals == 0 ? '' : '.$fraction'}';
}

/// "USD 1,030.00": exact (never through a float), thousands grouped, with
/// [decimals] places. Anything that is not a decimal is shown as it came.
String moneyText(String amount, String currency, {int decimals = 2}) {
  final m = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(amount.trim());
  if (m == null) return '$currency $amount'.trim();
  final whole = m[2]!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final grouped = whole.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  var fraction = m[3] ?? '';
  fraction = fraction.length >= decimals
      ? fraction
      : fraction.padRight(decimals, '0');
  return '$currency ${m[1]}$grouped${fraction.isEmpty ? '' : '.$fraction'}'
      .trim();
}

/// A plain `YYYY-MM-DD` day, as `DateTime.utc`.
DateTime? parseDay(String? day) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(day ?? '');
  if (m == null) return null;
  return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// `YYYY-MM-DD` of a UTC day.
String isoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "16 Nov 2026". A `YYYY-MM-DD` value is a calendar day and is never
/// shifted; an instant is shown in the market's time zone.
String formatDay(String? value) {
  if (value == null || value.isEmpty) return '';
  final day = parseDay(value);
  if (day != null) return '${day.day} ${_months[day.month - 1]} ${day.year}';
  final at = DateTime.tryParse(value);
  return at == null ? value : ViewerTime.marketDay(at.toUtc());
}

/// A UTC day as "16 Nov 2026", not shifted.
String formatUtcDay(String? value) {
  final at = parseDay(value) ?? DateTime.tryParse(value ?? '')?.toUtc();
  if (at == null) return value ?? '';
  return '${at.day} ${_months[at.month - 1]} ${at.year}';
}

/// "16 Nov 2026, 14:05" in the viewer's chosen time.
String formatWhen(String? value) {
  final at = DateTime.tryParse(value ?? '');
  return at == null ? (value ?? '') : ViewerTime.stamp(at.toUtc());
}

/// "Draft", "Out for signing": a code in sentence case.
String sentenceFromCode(String code) {
  if (code.isEmpty) return 'Unknown';
  final words = code.toLowerCase().replaceAll('_', ' ');
  return words[0].toUpperCase() + words.substring(1);
}

/// The API's field message with its label in front when it reads as the
/// rest of a sentence ("must be a number" → "Amount must be a number.").
String fieldText(String label, String message) {
  final first = message.trim().split(RegExp(r'\s+')).first.toLowerCase();
  const joins = {
    'is',
    'must',
    'cannot',
    'can',
    'the',
    'a',
    'an',
    'at',
    'each',
    'one',
    'codes',
  };
  if (!joins.contains(first)) return message;
  final text = '$label $message';
  return text.endsWith('.') ? text : '$text.';
}

/// Platform role names.
const platformRoleLabels = {
  'SUPER_ADMIN': 'Super Administrator',
  'PLATFORM_ADMIN': 'Platform Administrator',
  'MARKET_ADMIN': 'Market Administrator',
  'FINANCE_ADMIN': 'Finance Administrator',
  'CONTENT_ADMIN': 'Content Administrator',
  'MODERATOR': 'Moderator',
  'SUPPORT': 'Support',
};

/// The plural names used in "It is for …".
const platformRoleGroupNames = {
  'SUPER_ADMIN': 'Super Administrators',
  'PLATFORM_ADMIN': 'Platform Administrators',
  'MARKET_ADMIN': 'Market Administrators',
  'FINANCE_ADMIN': 'Finance Administrators',
  'CONTENT_ADMIN': 'Content Administrators',
  'MODERATOR': 'Moderators',
  'SUPPORT': 'Support',
};

/// "A, B and C".
String joinAnd(List<String> words) => switch (words.length) {
  0 => '',
  1 => words.single,
  _ => '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}',
};

/// A role's name: an administrator role, else the API's code in words.
String roleName(String code) => platformRoleLabels[code] ?? titleFromCode(code);

/// A fresh random UUID (version 4) for an `Idempotency-Key` header.
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}
