import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../kit/admin_widgets.dart';

/// The countries a Market Administrator looks after, from the roles in
/// `GET /v1/admin/overview` (the signed-in user keeps only role names).
/// Empty when the overview cannot be read: the API checks every change.
Future<List<String>> ownMarketCodes(ApiClient api) async {
  try {
    final body = (await api.get('/v1/admin/overview')).body;
    final codes = <String>{
      for (final r in (body['roles'] as List?) ?? const [])
        if (r is Map<String, dynamic> &&
            r['role'] == 'MARKET_ADMIN' &&
            r['market_code'] is String &&
            (r['market_code'] as String).isNotEmpty)
          r['market_code'] as String,
    };
    return codes.toList()..sort();
  } on ApiFailure {
    return const [];
  }
}

/// A failed change as a page message: the API's words with the trace id.
Outcome failureOutcome(Object error, {String? message, bool trace = true}) {
  if (error is ApiFailure) {
    return failed(
      message ?? error.message,
      detail: trace && error.traceId != null
          ? 'Reference: ${error.traceId}'
          : null,
    );
  }
  return failed(message ?? 'Something went wrong. Please try again.');
}

/// A page message shown when there is one.
class OutcomeNotice extends StatelessWidget {
  const OutcomeNotice(this.outcome, {super.key});

  final Outcome? outcome;

  @override
  Widget build(BuildContext context) {
    final o = outcome;
    if (o == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Notice(o.message, tone: o.tone, detail: o.detail),
    );
  }
}

/// Opens [screen] and, once the administrator comes back (also from a
/// screen that replaced it with [replaceSetupScreen]), runs [then].
Future<void> openSetupThen(
  BuildContext context,
  Widget screen,
  VoidCallback then,
) async {
  Object? result = await pushAdmin<Object?>(context, screen);
  while (result is Future) {
    result = await result;
  }
  then();
}

/// Replaces the current screen with [screen]; whoever opened the current
/// one hears when [screen] is closed (see [openSetupThen]).
void replaceSetupScreen(BuildContext context, Widget screen) {
  final route = MaterialPageRoute<Object?>(builder: (_) => screen);
  Navigator.of(context).pushReplacement(route, result: route.popped);
}

/// Upper-cases what is typed, for codes.
class UpperCaseFormatter extends TextInputFormatter {
  const UpperCaseFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
