import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../../markets/data/market.dart';
import '../admin_data.dart' show countryName;

/// A country an administrator can filter by.
typedef Country = ({String code, String name, String currency});

List<Country>? _kept;

/// Every country, by name: `GET /v1/countries` (`/v1/markets` on an older
/// API), read once. When neither answers, the countries the app knows.
Future<List<Country>> adminCountries(ApiClient api) async {
  final kept = _kept;
  if (kept != null) return kept;
  List<Country> read(Map<String, dynamic> body) => [
    for (final c in (body['data'] as List?) ?? const [])
      if (c is Map<String, dynamic> &&
          RegExp(r'^[A-Z]{2}$').hasMatch('${c['code']}'))
        (
          code: '${c['code']}',
          name: c['name'] as String? ?? countryName('${c['code']}'),
          currency: c['currency_code'] as String? ?? '',
        ),
  ];
  List<Country> list;
  try {
    list = read((await api.get('/v1/countries')).body);
  } on ApiFailure catch (f) {
    if (f.status != 404) return _known();
    try {
      list = read((await api.get('/v1/markets')).body);
    } on ApiFailure {
      return _known();
    }
  }
  if (list.isEmpty) return _known();
  list.sort((a, b) => a.name.compareTo(b.name));
  return _kept = list;
}

List<Country> _known() => [
  for (final m in markets) (code: m.code, name: m.name, currency: m.currency),
]..sort((a, b) => a.name.compareTo(b.name));

/// Forgets the countries read, for tests.
void forgetAdminCountries() => _kept = null;

/// The countries as choices, found by name or code.
List<SelectOption<String>> countryOptions(List<Country> countries) => [
  for (final c in countries) SelectOption(c.code, c.name, keywords: c.code),
];
