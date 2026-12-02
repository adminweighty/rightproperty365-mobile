import 'package:material_ui/material_ui.dart' show ValueNotifier;

import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart' show Tone;

/// The country a package is sold in, with its currency.
class PackageMarket {
  const PackageMarket({
    required this.code,
    required this.name,
    required this.currency,
    required this.minorUnit,
  });

  factory PackageMarket.fromJson(Map<String, dynamic>? json) {
    final j = json ?? const {};
    final code = j['code'] as String? ?? '';
    return PackageMarket(
      code: code,
      name: j['name'] as String? ?? code,
      currency: j['currency'] as String? ?? '',
      minorUnit: (j['minor_unit'] as num?)?.toInt() ?? 2,
    );
  }

  final String code;
  final String name;
  final String currency;

  /// Decimal places of the currency.
  final int minorUnit;
}

/// A price of a package for one billing term.
class PackagePrice {
  const PackagePrice({
    required this.billingTerm,
    required this.billingTermLabel,
    required this.amount,
    required this.currency,
    required this.minorUnit,
    this.sample = false,
  });

  factory PackagePrice.fromJson(Map<String, dynamic> j) => PackagePrice(
    billingTerm: j['billing_term'] as String? ?? '',
    billingTermLabel: j['billing_term_label'] as String? ?? '',
    amount: '${j['amount'] ?? ''}',
    currency: j['currency'] as String? ?? '',
    minorUnit: (j['minor_unit'] as num?)?.toInt() ?? 2,
    sample: j['sample'] as bool? ?? false,
  );

  final String billingTerm;
  final String billingTermLabel;

  /// A decimal string, never a float.
  final String amount;
  final String currency;
  final int minorUnit;

  /// Written by the development seed, not an approved price.
  final bool sample;
}

/// A short reference to a package.
class PackageRef {
  const PackageRef({
    required this.id,
    required this.code,
    required this.name,
    required this.listingLimit,
    required this.active,
    this.unlimited = false,
  });

  factory PackageRef.fromJson(Map<String, dynamic>? json) {
    final j = json ?? const {};
    return PackageRef(
      id: j['id'] as String? ?? '',
      code: j['code'] as String? ?? '',
      name: j['name'] as String? ?? '',
      listingLimit: (j['listing_limit'] as num?)?.toInt() ?? 0,
      active: j['active'] as bool? ?? false,
      unlimited: j['unlimited'] == true,
    );
  }

  final String id;
  final String code;
  final String name;
  final int listingLimit;
  final bool active;

  /// No listing limit (API 0.63.0); [listingLimit] means nothing then.
  final bool unlimited;
}

/// "10 active listings", or "No listing limit" for an unlimited package.
String packageLimitText(
  int limit, {
  bool unlimited = false,
  String noun = 'active listing',
}) => unlimited ? 'No listing limit' : plural(limit, noun);

/// A listing package: how many listings an account may have live at once
/// in one country, and its prices.
class ListingPackage {
  const ListingPackage({
    required this.id,
    required this.code,
    required this.name,
    required this.market,
    required this.listingLimit,
    this.description = '',
    this.active = true,
    this.isDefault = false,
    this.sort = 100,
    this.prices = const [],
    this.currentAssignments = 0,
    this.createdAt = '',
    this.updatedAt = '',
    this.canEdit = false,
    this.canDelete = false,
    this.unlimited = false,
    this.planId,
  });

  factory ListingPackage.fromJson(Map<String, dynamic> j) {
    final can = j['can'] as Map<String, dynamic>? ?? const {};
    return ListingPackage(
      id: j['id'] as String? ?? '',
      code: j['code'] as String? ?? '',
      name: j['name'] as String? ?? '',
      market: PackageMarket.fromJson(j['market'] as Map<String, dynamic>?),
      listingLimit: (j['listing_limit'] as num?)?.toInt() ?? 0,
      description: j['description'] as String? ?? '',
      active: j['active'] as bool? ?? false,
      isDefault: j['is_default'] as bool? ?? false,
      sort: (j['sort'] as num?)?.toInt() ?? 0,
      prices: [
        for (final p in (j['prices'] as List?) ?? const [])
          if (p is Map<String, dynamic>) PackagePrice.fromJson(p),
      ],
      currentAssignments: (j['current_assignments'] as num?)?.toInt() ?? 0,
      createdAt: j['created_at'] as String? ?? '',
      updatedAt: j['updated_at'] as String? ?? '',
      canEdit: can['edit'] as bool? ?? false,
      canDelete: can['delete'] as bool? ?? false,
      unlimited: j['unlimited'] == true,
      planId: j['plan_id'] as String?,
    );
  }

  final String id;
  final String code;
  final String name;
  final PackageMarket market;
  final int listingLimit;
  final String description;
  final bool active;
  final bool isDefault;
  final int sort;
  final List<PackagePrice> prices;
  final int currentAssignments;
  final String createdAt;
  final String updatedAt;
  final bool canEdit;
  final bool canDelete;

  /// No listing limit (API 0.63.0).
  final bool unlimited;

  /// The pricing package this one mirrors, when it follows one.
  final String? planId;

  /// The price for [term], if any.
  PackagePrice? priceFor(String term) {
    for (final p in prices) {
      if (p.billingTerm == term) return p;
    }
    return null;
  }
}

/// The packages and the countries the caller may manage.
class AdminPackages {
  const AdminPackages(this.items, {this.markets});

  factory AdminPackages.fromJson(Map<String, dynamic> j) => AdminPackages([
    for (final p in (j['items'] as List?) ?? const [])
      if (p is Map<String, dynamic>) ListingPackage.fromJson(p),
  ], markets: (j['markets'] as List?)?.map((m) => '$m').toList());

  /// Ordered by country code, sort and name.
  final List<ListingPackage> items;

  /// Country codes the caller may manage; null means every country.
  final List<String>? markets;

  /// Whether the caller may manage [code].
  bool manages(String code) => markets == null || markets!.contains(code);
}

/// The assignment in force for a country, as the usage shows it.
class UsageAssignment {
  const UsageAssignment({
    required this.id,
    required this.startsOn,
    this.endsOn,
    this.source = '',
    this.package,
  });

  factory UsageAssignment.fromJson(Map<String, dynamic> j) => UsageAssignment(
    id: j['id'] as String? ?? '',
    startsOn: j['starts_on'] as String? ?? '',
    endsOn: j['ends_on'] as String?,
    source: j['source'] as String? ?? '',
    package: j['package'] is Map<String, dynamic>
        ? PackageRef.fromJson(j['package'] as Map<String, dynamic>)
        : null,
  );

  final String id;
  final String startsOn;
  final String? endsOn;
  final String source;

  /// Set for a scheduled assignment.
  final PackageRef? package;
}

/// How many listings an account has live in one country against its
/// package's limit.
class MarketUsage {
  const MarketUsage({
    required this.market,
    this.package,
    this.basis = 'NONE',
    this.assignment,
    this.scheduled,
    this.limit,
    this.used = 0,
    this.remaining,
    this.atLimit = false,
    this.overLimit = false,
    this.overBy = 0,
    this.graceUntil,
    this.message = '',
  });

  factory MarketUsage.fromJson(Map<String, dynamic> j) => MarketUsage(
    market: PackageMarket.fromJson(j['market'] as Map<String, dynamic>?),
    package: j['package'] is Map<String, dynamic>
        ? PackageRef.fromJson(j['package'] as Map<String, dynamic>)
        : null,
    basis: j['basis'] as String? ?? 'NONE',
    assignment: j['assignment'] is Map<String, dynamic>
        ? UsageAssignment.fromJson(j['assignment'] as Map<String, dynamic>)
        : null,
    scheduled: j['scheduled'] is Map<String, dynamic>
        ? UsageAssignment.fromJson(j['scheduled'] as Map<String, dynamic>)
        : null,
    limit: (j['limit'] as num?)?.toInt(),
    used: (j['used'] as num?)?.toInt() ?? 0,
    remaining: (j['remaining'] as num?)?.toInt(),
    atLimit: j['at_limit'] as bool? ?? false,
    overLimit: j['over_limit'] as bool? ?? false,
    overBy: (j['over_by'] as num?)?.toInt() ?? 0,
    graceUntil: j['grace_until'] as String?,
    message: j['message'] as String? ?? '',
  );

  final PackageMarket market;
  final PackageRef? package;

  /// ASSIGNED, DEFAULT or NONE.
  final String basis;
  final UsageAssignment? assignment;
  final UsageAssignment? scheduled;
  final int? limit;
  final int used;
  final int? remaining;
  final bool atLimit;
  final bool overLimit;
  final int overBy;
  final String? graceUntil;
  final String message;

  /// Whether a limit applies at all.
  bool get limited => limit != null && basis != 'NONE';

  /// over, full, near or ok.
  String get state {
    final l = limit;
    if (!limited || l == null) return 'ok';
    if (used > l) return 'over';
    if (used == l) return 'full';
    if (l > 0 && used * 100 >= l * 80) return 'near';
    return 'ok';
  }
}

/// A package given to an account for a period.
class PackageAssignment {
  const PackageAssignment({
    required this.id,
    required this.accountName,
    required this.marketCode,
    required this.package,
    required this.startsOn,
    this.endsOn,
    this.source = '',
    this.note = '',
    this.status = '',
    this.assignedBy = '',
    this.createdAt = '',
    this.cancelledAt,
  });

  factory PackageAssignment.fromJson(Map<String, dynamic> j) =>
      PackageAssignment(
        id: j['id'] as String? ?? '',
        accountName:
            (j['account'] as Map<String, dynamic>?)?['name'] as String? ?? '',
        marketCode: j['market_code'] as String? ?? '',
        package: PackageRef.fromJson(j['package'] as Map<String, dynamic>?),
        startsOn: j['starts_on'] as String? ?? '',
        endsOn: j['ends_on'] as String?,
        source: j['source'] as String? ?? '',
        note: j['note'] as String? ?? '',
        status: j['status'] as String? ?? '',
        assignedBy:
            (j['assigned_by'] as Map<String, dynamic>?)?['name'] as String? ??
            '',
        createdAt: j['created_at'] as String? ?? '',
        cancelledAt: j['cancelled_at'] as String?,
      );

  final String id;
  final String accountName;
  final String marketCode;
  final PackageRef package;

  /// `YYYY-MM-DD` UTC days; the end is inclusive.
  final String startsOn;
  final String? endsOn;

  /// ADMIN or INVOICE.
  final String source;
  final String note;

  /// SCHEDULED, CURRENT, ENDED or CANCELLED.
  final String status;
  final String assignedBy;
  final String createdAt;
  final String? cancelledAt;
}

/// One account's packages: usage per country and the history.
class AdminAccountPackage {
  const AdminAccountPackage({
    required this.accountName,
    required this.kind,
    this.markets = const [],
    this.assignments = const [],
  });

  factory AdminAccountPackage.fromJson(Map<String, dynamic> j) {
    final account = j['account'] as Map<String, dynamic>? ?? const {};
    return AdminAccountPackage(
      accountName: account['name'] as String? ?? '',
      kind: account['kind'] as String? ?? '',
      markets: [
        for (final m in (j['markets'] as List?) ?? const [])
          if (m is Map<String, dynamic>) MarketUsage.fromJson(m),
      ],
      assignments: [
        for (final a in (j['assignments'] as List?) ?? const [])
          if (a is Map<String, dynamic>) PackageAssignment.fromJson(a),
      ],
    );
  }

  final String accountName;

  /// ORGANISATION or DIRECT_OWNER.
  final String kind;
  final List<MarketUsage> markets;
  final List<PackageAssignment> assignments;
}

/// An account found by the search on the packages list.
class AccountMatch {
  const AccountMatch({required this.id, required this.name, this.email = ''});

  factory AccountMatch.fromJson(Map<String, dynamic> j) => AccountMatch(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    email: j['email'] as String? ?? '',
  );

  final String id;
  final String name;
  final String email;
}

/// The billing terms in the API's order: code, label, "per" words.
const billingTerms = [
  (code: 'MONTHLY', label: 'Monthly', per: 'a month'),
  (code: 'QUARTERLY', label: 'Quarterly', per: 'every 3 months'),
  (code: 'ANNUAL', label: 'Annual', per: 'a year'),
];

/// Assignment status words and tones.
const assignmentStatuses = {
  'CURRENT': ('Current', Tone.success),
  'SCHEDULED': ('Starts later', Tone.info),
  'ENDED': ('Ended', Tone.neutral),
  'CANCELLED': ('Cancelled', Tone.warning),
};

/// "USD 1,250.00" from the decimal string, padded to [minorUnit] places.
String formatPrice(String amount, String currency, int minorUnit) =>
    moneyText(amount, currency, decimals: minorUnit);

/// "USD 25.00 a month".
String priceWithTerm(PackagePrice price) {
  String per = '';
  for (final t in billingTerms) {
    if (t.code == price.billingTerm) per = t.per;
  }
  final word = per.isNotEmpty
      ? per
      : (price.billingTermLabel.isNotEmpty
            ? price.billingTermLabel.toLowerCase()
            : price.billingTerm.toLowerCase());
  return '${formatPrice(price.amount, price.currency, price.minorUnit)} $word';
}

/// "15 Jan 2027 to 14 Feb 2027" or "From 15 Jan 2027, open-ended".
String assignmentDates(String startsOn, String? endsOn) =>
    endsOn == null || endsOn.isEmpty
    ? 'From ${formatUtcDay(startsOn)}, open-ended'
    : '${formatUtcDay(startsOn)} to ${formatUtcDay(endsOn)}';

/// "1 decimal place" / "2 decimal places".
String decimalPlaces(int n) => plural(n, 'decimal place');

/// What is wrong with a typed price, or null when it can be sent. An empty
/// price is fine (the term is not offered).
String? priceProblem(String raw, String currency, int decimals) {
  final value = raw.replaceAll(RegExp(r'\s'), '');
  if (value.isEmpty) return null;
  if (value.contains(',')) {
    return 'Enter the price without commas, with a full stop for the '
        'decimals, for example 1250.50.';
  }
  if (value.startsWith('-')) return 'Enter a price above zero.';
  final m = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(value);
  if (m == null) return 'Enter the price in figures, for example 1250.50.';
  final fraction = m[2] ?? '';
  if (fraction.length > decimals) {
    return decimals == 0
        ? '$currency has no decimal places. Enter a whole number.'
        : '$currency prices have at most ${decimalPlaces(decimals)}.';
  }
  final whole = m[1]!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (whole.length > 14) return 'That price is too large.';
  if (toMinor(value, decimals) == BigInt.zero) {
    return 'Enter a price above zero.';
  }
  return null;
}

/// The price as sent: spaces removed, leading zeros dropped.
String cleanPrice(String raw) =>
    raw.replaceAll(RegExp(r'\s'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');

const _zeroDecimal = {
  'BIF', 'CLP', 'DJF', 'GNF', 'ISK', 'JPY', 'KMF', 'KRW', 'PYG', 'RWF', //
  'UGX', 'UYI', 'VND', 'VUV', 'XAF', 'XOF', 'XPF',
};
const _threeDecimal = {'BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'};

/// The usual decimal places of [currency]: 2 unless it is known otherwise.
int currencyDecimals(String currency) => _zeroDecimal.contains(currency)
    ? 0
    : _threeDecimal.contains(currency)
    ? 3
    : 2;

/// Error codes in plain words.
const packageMessage = {
  'PACKAGE_CODE_TAKEN':
      'Another package in this country already has that code.',
  'PACKAGE_IN_USE':
      'This package has been assigned to an account, so it cannot be '
      'deleted. Deactivate it instead.',
  'PACKAGE_IS_DEFAULT':
      "This is the country's default package. Make another package the "
      'default first.',
  'PACKAGE_INACTIVE': 'This package is not active, so it cannot be assigned.',
  'PACKAGE_MARKET_FORBIDDEN':
      'You can only manage packages of your own countries.',
  'PACKAGE_NOT_FOUND': 'We could not find that package.',
  'PACKAGE_ASSIGNMENT_NOT_FOUND':
      'There is no current or scheduled package to end in that country.',
  'PACKAGE_ACCOUNT_NOT_FOUND': 'We could not find that listing account.',
  'ORGANISATION_NOT_FOUND': 'We could not find that organisation.',
  'USER_NOT_FOUND': 'We could not find that account.',
  'MARKET_NOT_FOUND': 'We could not find that country.',
};

/// The words for a failure: [packageMessage], else the API's message.
String packageErrorText(Object error) {
  if (error is! ApiFailure) return 'Something went wrong. Please try again.';
  return packageMessage[error.code] ?? error.message;
}

/// Ticks when a package is created, saved or deleted, so the list reloads.
final packagesChanged = ValueNotifier<int>(0);

/// The listing packages API for administrators.
class PackagesAdmin {
  const PackagesAdmin(this.api);
  final ApiClient api;

  /// Every package the caller may see. [includeInactive] is only sent when
  /// false.
  Future<AdminPackages> list({
    String? marketCode,
    bool? includeInactive,
  }) async {
    final r = await api.get(
      withQuery('/v1/admin/packages', {
        'market_code': marketCode,
        'include_inactive': includeInactive == false ? 'false' : null,
      }),
    );
    return AdminPackages.fromJson(r.body);
  }

  Future<ListingPackage> get(String id) async {
    final r = await api.get('/v1/admin/packages/$id');
    return ListingPackage.fromJson(
      r.body['package'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<ListingPackage> create(Map<String, dynamic> body) async {
    final r = await api.postJson('/v1/admin/packages', body);
    return ListingPackage.fromJson(
      r.body['package'] as Map<String, dynamic>? ?? const {},
    );
  }

  /// [body] without `code` and `market_code`; `prices` replaces them all.
  Future<ListingPackage> update(String id, Map<String, dynamic> body) async {
    final r = await api.patchJson('/v1/admin/packages/$id', body);
    return ListingPackage.fromJson(
      r.body['package'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<void> delete(String id) => api.delete('/v1/admin/packages/$id');

  String _account(String id, bool organisation) =>
      '/v1/admin/${organisation ? 'organisations' : 'users'}/$id/package';

  /// An organisation's package, or a direct owner's.
  Future<AdminAccountPackage> account(String id, bool organisation) async {
    final r = await api.get(_account(id, organisation));
    return AdminAccountPackage.fromJson(r.body);
  }

  /// Gives the account [packageId] from [startsOn] (empty: today).
  Future<(PackageAssignment, MarketUsage)> assign(
    String id,
    bool organisation, {
    required String packageId,
    String? startsOn,
    String? endsOn,
    String note = '',
  }) async {
    final r = await api.postJson(_account(id, organisation), {
      'package_id': packageId,
      if (startsOn != null && startsOn.isNotEmpty) 'starts_on': startsOn,
      'ends_on': (endsOn == null || endsOn.isEmpty) ? null : endsOn,
      if (note.isNotEmpty) 'note': note,
    });
    return (
      PackageAssignment.fromJson(
        r.body['assignment'] as Map<String, dynamic>? ?? const {},
      ),
      MarketUsage.fromJson(
        r.body['usage'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }

  /// Ends the current package in [marketCode] and cancels a scheduled one.
  Future<MarketUsage> end(
    String id,
    bool organisation, {
    required String marketCode,
    String note = '',
  }) async {
    final r = await api.postJson('${_account(id, organisation)}/end', {
      'market_code': marketCode,
      if (note.isNotEmpty) 'note': note,
    });
    return MarketUsage.fromJson(
      r.body['usage'] as Map<String, dynamic>? ?? const {},
    );
  }

  /// The first page of accounts matching [q].
  Future<List<AccountMatch>> findAccounts(String q) async {
    final r = await api.get(
      withQuery('/v1/admin/users', {'q': q, 'page': 1, 'page_size': 20}),
    );
    return Paged.fromJson(r.body, AccountMatch.fromJson).items;
  }
}
