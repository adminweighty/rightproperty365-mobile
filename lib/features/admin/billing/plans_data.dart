import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_data.dart' show titleFromCode;
import '../kit/admin_countries.dart' show Country;
import '../kit/admin_format.dart';

/// Names of the plan limits.
const planFeatureLabels = {
  'MAX_ACTIVE_LISTINGS': 'Active listings',
  'MAX_FEATURED_LISTINGS': 'Featured listings',
  'MAX_TEAM_MEMBERS': 'Team members',
};

/// The limit every plan needs (or Unlimited).
const activeListingsFeature = 'MAX_ACTIVE_LISTINGS';

/// Who takes a plan, as shown in the list.
const subscriberKindLabels = {
  'INDIVIDUAL': 'For a person',
  'ORGANISATION': 'For an organisation',
  'ANY': 'For a person or an organisation',
};

/// The plan categories (API 0.70.0), in the order they are shown.
const planCategoryLabels = {
  'LISTINGS': 'Listings',
  'HOSTING': 'Hosts, venues and developments',
  'DIRECTORY': 'Directory profiles',
  'SEEKER': 'Property seekers',
  'CHECK': 'Checks and verification',
  'ADDON': 'Add-ons',
};

/// A category's name: the known label, else the API's, else the code in
/// words.
String planCategoryLabel(String code, [String? apiLabel]) =>
    planCategoryLabels[code] ??
    (apiLabel != null && apiLabel.isNotEmpty ? apiLabel : titleFromCode(code));

/// A limit's name: the known label, else the API's, else the code in words.
String featureLabel(String code, [String? apiLabel]) =>
    planFeatureLabels[code] ??
    (apiLabel != null && apiLabel.isNotEmpty ? apiLabel : titleFromCode(code));

/// One limit of a plan.
class PlanFeature {
  const PlanFeature({required this.code, this.label, this.limit});

  factory PlanFeature.fromJson(Map<String, dynamic> json) => PlanFeature(
    code: json['code'] as String? ?? '',
    label: json['label'] as String?,
    limit: (json['limit'] as num?)?.toInt(),
  );

  final String code;
  final String? label;

  /// Null: unlimited.
  final int? limit;
}

/// One price of a plan: an amount per currency and period.
class PlanPrice {
  const PlanPrice({
    required this.currency,
    required this.period,
    required this.amount,
    this.foundingAmount,
  });

  factory PlanPrice.fromJson(Map<String, dynamic> json) => PlanPrice(
    currency: json['currency_code'] as String? ?? '',
    period: json['period'] as String? ?? '',
    amount: '${json['amount'] ?? ''}',
    foundingAmount: switch (json['founding_amount']) {
      null => null,
      final Object a when '$a'.isEmpty => null,
      final Object a => '$a',
    },
  );

  final String currency;

  /// One of [planPeriods] (API 0.70.0), kept as sent even when unknown.
  final String period;

  /// A decimal string, such as "30.00".
  final String amount;

  /// The founding price beside [amount] (API 0.63.0), below it; null when
  /// there is none.
  final String? foundingAmount;

  Map<String, dynamic> toJson() => {
    'currency_code': currency,
    'period': period,
    'amount': amount,
    'founding_amount': ?foundingAmount,
  };
}

/// The founding offer (API 0.63.0): the first [places] subscribers pay a
/// package's founding price and keep it for [lockMonths].
class FoundingOffer {
  const FoundingOffer({
    this.enabled = false,
    this.places = 0,
    this.placesLeft = 0,
    this.taken = 0,
    this.lockMonths = 12,
  });

  factory FoundingOffer.fromJson(Map<String, dynamic> json) {
    final j = json['offer'] is Map<String, dynamic>
        ? json['offer'] as Map<String, dynamic>
        : json;
    return FoundingOffer(
      enabled: j['enabled'] == true,
      places: (j['places'] as num?)?.toInt() ?? 0,
      placesLeft: (j['places_left'] as num?)?.toInt() ?? 0,
      taken: (j['taken'] as num?)?.toInt() ?? 0,
      lockMonths: (j['lock_months'] as num?)?.toInt() ?? 12,
    );
  }

  final bool enabled;
  final int places;
  final int placesLeft;
  final int taken;
  final int lockMonths;

  /// "3 of 100 places taken, 97 left" (or ", offer is off").
  String get summary =>
      '$taken of $places places taken'
      '${enabled ? ', $placesLeft left' : ', offer is off'}';
}

/// A pricing package (the subscription plan, API 0.63.0) professionals and
/// organisations can take.
class SubscriptionPlan {
  const SubscriptionPlan({
    required this.id,
    required this.name,
    this.description = '',
    this.subscriberKind = 'INDIVIDUAL',
    this.eligibleRoles = const [],
    this.features = const [],
    this.benefits = const [],
    this.prices = const [],
    this.status = 'ACTIVE',
    this.sortOrder = 0,
    this.packageCode,
    this.code,
    this.category = 'LISTINGS',
    this.categoryLabel,
    this.unitLabel,
    this.minUnits = 1,
    this.maxUnits,
    this.offerEndsOn,
    this.createdAt = '',
    this.updatedAt = '',
    this.retiredAt,
  });

  factory SubscriptionPlan.fromJson(Map<String, dynamic> json) =>
      SubscriptionPlan(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['description'] as String? ?? '',
        subscriberKind: json['subscriber_kind'] as String? ?? 'INDIVIDUAL',
        eligibleRoles: [
          for (final r in (json['eligible_roles'] as List?) ?? const [])
            if (r is String) r,
        ],
        features: [
          for (final f in (json['features'] as List?) ?? const [])
            if (f is Map<String, dynamic>) PlanFeature.fromJson(f),
        ],
        benefits: [
          for (final b in (json['benefits'] as List?) ?? const [])
            if (b is String) b,
        ],
        prices: [
          for (final p in (json['prices'] as List?) ?? const [])
            if (p is Map<String, dynamic>) PlanPrice.fromJson(p),
        ],
        status: json['status'] as String? ?? 'ACTIVE',
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
        packageCode: json['package_code'] as String?,
        code: _text(json['code']),
        category: _text(json['category']) ?? 'LISTINGS',
        categoryLabel: _text(json['category_label']),
        unitLabel: _text(json['unit_label']),
        minUnits: (json['min_units'] as num?)?.toInt() ?? 1,
        maxUnits: (json['max_units'] as num?)?.toInt(),
        offerEndsOn: _text(json['offer_ends_on']),
        createdAt: json['created_at'] as String? ?? '',
        updatedAt: json['updated_at'] as String? ?? '',
        retiredAt: json['retired_at'] as String?,
      );

  final String id;
  final String name;
  final String description;

  /// `INDIVIDUAL`, `ORGANISATION` or `ANY` (API 0.70.0).
  final String subscriberKind;
  final List<String> eligibleRoles;
  final List<PlanFeature> features;
  final List<String> benefits;
  final List<PlanPrice> prices;

  /// `ACTIVE` (offered) or `RETIRED`.
  final String status;
  final int sortOrder;

  /// The listing package that enforces the limit; it follows this package
  /// (API 0.63.0) and is no longer typed by administrators.
  final String? packageCode;

  /// The plan's stable name, such as `FOUNDING_AGENT` (API 0.70.0); null
  /// on a hand-made plan.
  final String? code;

  /// One of [planCategoryLabels]' codes.
  final String category;
  final String? categoryLabel;

  /// What each price is per, such as "property"; null when the price is
  /// flat.
  final String? unitLabel;

  /// The fewest and the most units that can be bought; null: no upper
  /// limit.
  final int minUnits;
  final int? maxUnits;

  /// The last day the plan can be taken (`YYYY-MM-DD`); null: no end.
  final String? offerEndsOn;

  bool get perUnit => unitLabel != null;

  /// "Per property, 1 to 10" / "Per room, 3 or more"; empty for a flat
  /// price.
  String get unitsText {
    if (unitLabel == null) return '';
    final range = maxUnits == null
        ? '$minUnits or more'
        : maxUnits == minUnits
        ? '$minUnits'
        : '$minUnits to $maxUnits';
    return 'Per $unitLabel, $range';
  }

  final String createdAt;
  final String updatedAt;
  final String? retiredAt;

  bool get retired => status == 'RETIRED';

  /// The limit with [code], if the plan has it.
  PlanFeature? feature(String code) {
    for (final f in features) {
      if (f.code == code) return f;
    }
    return null;
  }
}

/// The plan list with what the editor offers: limits and roles.
class AdminPlans {
  const AdminPlans({
    this.plans = const [],
    this.featureCodes = const [],
    this.professionalRoles = const [],
  });

  factory AdminPlans.fromJson(Map<String, dynamic> json) => AdminPlans(
    plans: [
      for (final p in (json['plans'] as List?) ?? const [])
        if (p is Map<String, dynamic>) SubscriptionPlan.fromJson(p),
    ],
    featureCodes: [
      for (final c in (json['feature_codes'] as List?) ?? const [])
        if (c is String) c,
    ],
    professionalRoles: [
      for (final r in (json['professional_roles'] as List?) ?? const [])
        if (r is String) r,
    ],
  );

  final List<SubscriptionPlan> plans;
  final List<String> featureCodes;
  final List<String> professionalRoles;
}

String? _text(Object? v) => v is String && v.isNotEmpty ? v : null;

/// "Offered" or "Retired".
String planStatusLabel(String status) =>
    status == 'RETIRED' ? 'Retired' : 'Offered';

/// The periods a price can be for (API 0.70.0), shortest first.
const planPeriods = [
  'ONE_OFF',
  'WEEKLY',
  'FORTNIGHTLY',
  'MONTHLY',
  'TWO_MONTHS',
  'QUARTERLY',
  'YEARLY',
];

const _periodWords = {
  'ONE_OFF': 'one-off',
  'WEEKLY': 'weekly',
  'FORTNIGHTLY': 'fortnightly',
  'MONTHLY': 'monthly',
  'TWO_MONTHS': 'every 2 months',
  'QUARTERLY': 'quarterly',
  'YEARLY': 'yearly',
};

/// Where [period] sorts: shortest first, a period this app does not know
/// last.
int planPeriodRank(String period) {
  final i = planPeriods.indexOf(period);
  return i < 0 ? planPeriods.length : i;
}

/// "quarterly", "every 2 months"; a period this app does not know is its
/// code in words ("six monthly").
String planPeriodWord(String period) =>
    _periodWords[period] ?? period.toLowerCase().replaceAll('_', ' ');

/// [planPeriodWord] with a capital: "Quarterly".
String planPeriodLabel(String period) {
  final word = planPeriodWord(period);
  return word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);
}

/// "USD 30.00 quarterly · USD 100.00 yearly", by currency then the
/// shortest period first; "No prices" when there are none.
String planPricesText(List<PlanPrice> prices) {
  if (prices.isEmpty) return 'No prices';
  final sorted = [...prices]
    ..sort((a, b) {
      final byCurrency = a.currency.compareTo(b.currency);
      return byCurrency != 0
          ? byCurrency
          : planPeriodRank(a.period) - planPeriodRank(b.period);
    });
  return [
    for (final p in sorted)
      '${moneyText(p.amount, p.currency)} ${planPeriodWord(p.period)}',
  ].join(' · ');
}

/// "Founding USD 199.00 quarterly" for the prices that have a founding
/// price, joined with " · "; empty when none has.
String planFoundingText(List<PlanPrice> prices) => [
  for (final p in prices)
    if (p.foundingAmount != null)
      'Founding ${moneyText(p.foundingAmount!, p.currency)} '
          '${planPeriodWord(p.period)}',
].join(' · ');

/// "Live listings: Unlimited" (or a number, or "Not set"), with the
/// founding prices when there are any.
String planLimitText(SubscriptionPlan plan) {
  final f = plan.feature(activeListingsFeature);
  final limit = f == null
      ? 'Not set'
      : f.limit == null
      ? 'Unlimited'
      : '${f.limit}';
  final founding = planFoundingText(plan.prices);
  return 'Live listings: $limit${founding.isEmpty ? '' : ' · $founding'}';
}

/// What a plan error code means; anything else is the API's message.
const planActionMessages = {
  'PLAN_NOT_ELIGIBLE': 'This plan is not offered to your approved roles.',
  'NOT_ORGANISATION_OWNER':
      'Only the principal (owner) of the organisation can take a plan for it.',
  'SUBSCRIPTION_PENDING_EXISTS':
      'There is already a request waiting for payment. Pay that invoice, or '
      'withdraw it first.',
  'SUBSCRIPTION_ACTIVE_EXISTS':
      'There is already a subscription in force or paid for later. Renew it '
      'when renewal opens.',
  'PLAN_NOT_AVAILABLE': 'This plan is no longer offered.',
  'PLAN_OFFER_ENDED':
      'The offer for this plan has ended, so it can no longer be taken.',
  'PRICE_NOT_AVAILABLE':
      'This plan has no price in that currency for that period.',
  'PLAN_NOT_FOUND': 'We could not find that plan.',
  'PLAN_RETIRED': 'This plan was retired, so it cannot be changed.',
  'RENEWAL_NOT_OPEN':
      'Renewal opens 30 days before the end of the current period.',
  'SUBSCRIPTION_NOT_FOUND': 'We could not find that subscription.',
  'SUBSCRIPTION_STATE_CONFLICT':
      'The subscription has changed since this page loaded. It has been '
      'loaded again.',
  'PAYMENT_AMOUNT_TOO_LOW':
      'The amount received must cover the invoice amount.',
  'RATE_LIMITED':
      'That was a lot of changes at once. Please wait a minute and try again.',
};

/// The words for a failed plan request.
String planActionMessage(Object failure) {
  if (failure is ApiFailure) {
    return planActionMessages[failure.code] ?? failure.message;
  }
  return 'Something went wrong. Please try again.';
}

/// The editor's labels for the API's field names.
const planFieldLabels = {
  'name': 'Name',
  'description': 'Description',
  'subscriber_kind': 'Who takes it',
  'eligible_roles': 'Roles',
  'features': 'Limits',
  'benefits': 'Benefits',
  'prices': 'Prices',
  'sort_order': 'Sort order',
  'package_code': 'Listing package code',
  'code': 'Code',
  'category': 'Category',
  'unit_label': 'Priced per',
  'min_units': 'Fewest units',
  'max_units': 'Most units',
  'offer_ends_on': 'Offer ends on',
};

const _commonCurrencies = ['USD', 'ZAR', 'GBP', 'EUR', 'ZWG'];

/// The currencies a price can be in: those of the countries, the common
/// ones first (USD, ZAR, GBP, EUR, ZWG) and the rest A to Z. USD is always
/// there. Each is found by its countries' names too.
List<SelectOption<String>> planCurrencyOptions(List<Country> countries) {
  final names = <String, List<String>>{'USD': []};
  for (final c in countries) {
    final code = c.currency.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(code)) continue;
    names.putIfAbsent(code, () => []).add(c.name);
  }
  final codes = names.keys.toList()
    ..sort((a, b) {
      final ia = _commonCurrencies.indexOf(a);
      final ib = _commonCurrencies.indexOf(b);
      if (ia >= 0 || ib >= 0) {
        if (ia < 0) return 1;
        if (ib < 0) return -1;
        return ia - ib;
      }
      return a.compareTo(b);
    });
  return [
    for (final code in codes)
      SelectOption(code, code, keywords: names[code]!.join(' ')),
  ];
}

/// What loading the fees schedule did. [skipped] are the codes of retired
/// packages, which are never changed.
typedef FeeScheduleResult = ({
  String version,
  int created,
  int updated,
  int retired,
  List<String> skipped,
});

/// The subscription plans, as administrators manage them. Throws
/// [ApiFailure].
class PlansAdmin {
  PlansAdmin(this._api);
  final ApiClient _api;

  static const _base = '/v1/admin/subscription-plans';

  /// Every plan (retired too), with the limits and roles on offer.
  Future<AdminPlans> list() async =>
      AdminPlans.fromJson((await _api.get(_base)).body);

  Future<SubscriptionPlan> get(String id) async =>
      _plan((await _api.get('$_base/${Uri.encodeComponent(id)}')).body);

  Future<SubscriptionPlan> create(Map<String, dynamic> body) async =>
      _plan((await _api.postJson(_base, body)).body);

  Future<SubscriptionPlan> update(String id, Map<String, dynamic> body) async =>
      _plan(
        (await _api.patchJson('$_base/${Uri.encodeComponent(id)}', body)).body,
      );

  Future<SubscriptionPlan> retire(String id) async =>
      _plan((await _api.post('$_base/${Uri.encodeComponent(id)}/retire')).body);

  /// Writes the fees and pricing schedule as packages, found by their
  /// code: loading again changes them in place (API 0.70.0). With
  /// [retireOthers] every package made by hand is retired; subscriptions
  /// already taken on one run to their end.
  Future<FeeScheduleResult> loadSchedule({required bool retireOthers}) async {
    final body = (await _api.postJson('$_base/schedule', {
      'retire_others': retireOthers,
    })).body;
    final s = body['schedule'] as Map<String, dynamic>? ?? body;
    int n(String key) => (s[key] as num?)?.toInt() ?? 0;
    return (
      version: s['version'] as String? ?? '',
      created: n('created'),
      updated: n('updated'),
      retired: n('retired'),
      skipped: [
        for (final code in (s['skipped'] as List?) ?? const []) '$code',
      ],
    );
  }

  /// The names of the account roles (`GET /v1/reference`, set
  /// `account_roles`). Empty when it cannot be read.
  Future<Map<String, String>> roleLabels() async {
    try {
      final body = (await _api.get('/v1/reference')).body;
      final data = body['data'];
      final sets =
          body['sets'] ?? (data is Map<String, dynamic> ? data['sets'] : null);
      final roles = sets is Map<String, dynamic> ? sets['account_roles'] : null;
      return {
        for (final r in (roles is List ? roles : const []))
          if (r is Map<String, dynamic> && r['code'] is String)
            r['code'] as String: r['label'] as String? ?? '',
      };
    } on ApiFailure {
      return const {};
    }
  }

  static const _founding = '/v1/admin/founding-offer';

  /// The founding offer (read like the plans).
  Future<FoundingOffer> founding() async =>
      FoundingOffer.fromJson((await _api.get(_founding)).body);

  /// Changes the founding offer (SUPER_ADMIN, FINANCE_ADMIN and
  /// PLATFORM_ADMIN).
  Future<FoundingOffer> setFounding({
    required bool enabled,
    required int places,
    required int lockMonths,
  }) async => FoundingOffer.fromJson(
    (await _api.putJson(_founding, {
      'enabled': enabled,
      'places': places,
      'lock_months': lockMonths,
    })).body,
  );

  static SubscriptionPlan _plan(Map<String, dynamic> body) =>
      SubscriptionPlan.fromJson(
        body['plan'] is Map<String, dynamic>
            ? body['plan'] as Map<String, dynamic>
            : body,
      );
}

/// A role's name from [labels], else the code in words.
String accountRoleLabel(String code, Map<String, String> labels) {
  final label = labels[code];
  return label != null && label.isNotEmpty ? label : titleFromCode(code);
}
