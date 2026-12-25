/// The person's own time zone for showing times (API 0.62.0), saved to the
/// account so the website and the app agree.
library;

import '../../../core/api/api_client.dart';
import '../../../core/viewer_time.dart';

class TimeZoneRepository {
  TimeZoneRepository(this._api);

  final ApiClient _api;

  static const _path = '/v1/me/time-zone';

  static TimeZoneSetting _read(ApiResponse r) =>
      TimeZoneSetting.fromJson(r.body['time_zone'] ?? r.body);

  Future<TimeZoneSetting> current() async => _read(await _api.get(_path));

  /// Throws [ApiFailure]; a zone the API does not know says so plainly.
  Future<TimeZoneSetting> save(TimeZoneSetting setting) async {
    try {
      return _read(await _api.putJson(_path, setting.toJson()));
    } on ApiFailure catch (failure) {
      if (failure.fields.containsKey('zone')) {
        throw failure.withMessage('Choose a time zone from the list.');
      }
      rethrow;
    }
  }
}
