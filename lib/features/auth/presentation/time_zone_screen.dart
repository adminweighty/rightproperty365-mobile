import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/market_time.dart';
import '../../../core/viewer_time.dart';
import '../../../core/widgets/searchable_select.dart';
import 'auth_screens.dart' show FailureBox;

/// "UTC+02:00" for [zone] at [utc] (the phone's own offset for null).
String utcOffset(String? zone, DateTime utc) {
  final local = zone == null ? utc.toLocal() : MarketTime.inZone(utc, zone);
  final minutes = local.timeZoneOffset.inMinutes;
  final sign = minutes < 0 ? '-' : '+';
  final h = (minutes.abs() ~/ 60).toString().padLeft(2, '0');
  final m = (minutes.abs() % 60).toString().padLeft(2, '0');
  return 'UTC$sign$h:$m';
}

/// Account Management → Time zone (API 0.62.0): how times are shown.
class TimeZoneScreen extends StatefulWidget {
  const TimeZoneScreen({super.key, this.now});

  /// The moment the examples show; now when null.
  final DateTime? now;

  @override
  State<TimeZoneScreen> createState() => _TimeZoneScreenState();
}

class _TimeZoneScreenState extends State<TimeZoneScreen> {
  late TimeZoneSetting _saved = ViewerTime.setting;
  late TimeZoneMode _mode = _saved.mode;
  late String? _zone = _saved.zone;
  bool _busy = false;
  ApiFailure? _failure;
  List<SelectOption<String>>? _options;

  DateTime get _now => (widget.now ?? DateTime.now()).toUtc();

  List<SelectOption<String>> get _zones => _options ??= [
    for (final z in ViewerTime.zones())
      SelectOption(
        z,
        '${z.replaceAll('_', ' ')} (${utcOffset(z, _now)})',
        keywords: MarketTime.zoneName(z),
      ),
  ];

  TimeZoneSetting get _chosen => TimeZoneSetting(
    mode: _mode,
    zone: _mode == TimeZoneMode.zone ? _zone : null,
    marketCode: _saved.marketCode,
    marketZone: _saved.marketZone,
  );

  bool get _canSave =>
      !_busy &&
      _chosen != _saved &&
      (_mode != TimeZoneMode.zone || _zone != null);

  Future<void> _save() async {
    final services = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final saved = await services.timeZone.save(_chosen);
      final user = services.auth.user;
      if (user != null) services.auth.userChanged(user.withTimeZone(saved));
      if (!mounted) return;
      setState(() => _saved = saved);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Times now show in ${ViewerTime.label}.')),
        );
    } on ApiFailure catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _example(String? zone) {
    final local = zone == null ? _now.toLocal() : MarketTime.inZone(_now, zone);
    return 'Now ${DateFormat('HH:mm').format(local)}, ${utcOffset(zone, _now)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final market = _saved.marketZone;
    final marketName = MarketTime.zoneName(market);
    return Scaffold(
      appBar: AppBar(title: const Text('Time zone')),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          Text(
            'Choose the clock your messages, notices and history are shown '
            'in. It is saved to your account, so the website shows the same.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: Space.x2),
          Text(
            'Appointments, viewings and bookings always show the time where '
            'they happen, with your time beside it when it differs. Due '
            'dates, reports and "today" stay in $marketName time.',
            style: text.bodyMedium?.copyWith(color: c.muted),
          ),
          const SizedBox(height: Space.x4),
          RadioGroup<TimeZoneMode>(
            groupValue: _mode,
            onChanged: (m) => setState(() => _mode = m ?? _mode),
            child: Column(
              children: [
                RadioListTile<TimeZoneMode>(
                  key: const Key('tz-market'),
                  value: TimeZoneMode.market,
                  contentPadding: EdgeInsets.zero,
                  title: Text('Market time (default): $marketName'),
                  subtitle: Text(_example(market)),
                ),
                RadioListTile<TimeZoneMode>(
                  key: const Key('tz-device'),
                  value: TimeZoneMode.device,
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Use my device's time zone"),
                  subtitle: Text(
                    '${_example(ViewerTime.deviceZone)}. Follows this phone '
                    'when you travel.',
                  ),
                ),
                RadioListTile<TimeZoneMode>(
                  key: const Key('tz-zone'),
                  value: TimeZoneMode.zone,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Choose a time zone'),
                  subtitle: _zone == null ? null : Text(_example(_zone)),
                ),
              ],
            ),
          ),
          if (_mode == TimeZoneMode.zone) ...[
            const SizedBox(height: Space.x2),
            SearchableSelectField<String>(
              key: const Key('tz-pick'),
              label: 'Time zone',
              value: _zone,
              options: _zones,
              onChanged: (z) => setState(() => _zone = z),
            ),
          ],
          if (_failure != null) ...[
            const SizedBox(height: Space.x3),
            if (_failure!.fields.isEmpty)
              FailureBox(_failure!)
            else
              Text(
                _failure!.message,
                key: const Key('tz-failure'),
                style: text.bodyLarge?.copyWith(color: c.danger),
              ),
          ],
          const SizedBox(height: Space.x4),
          FilledButton(
            key: const Key('tz-save'),
            onPressed: _canSave ? _save : null,
            child: Text(_busy ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}
