import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'email_deliveries_screen.dart' show FigureRow;

/// After this long with a delivery nobody tried, the worker is probably
/// not running.
const unattemptedAlertSeconds = 15 * 60;

/// `GET /v1/admin/notifications/health` (FR-065), tolerating missing parts.
class NotificationHealth {
  const NotificationHealth({
    this.pushEnabled = false,
    this.provider = 'disabled',
    this.deliveries = const {},
    this.deadLetterBacklog = 0,
    this.oldestUnattemptedAt,
    this.oldestUnattemptedAgeSeconds,
    this.notificationsLast24h = 0,
    this.unreadTotal = 0,
  });

  factory NotificationHealth.fromJson(Map<String, dynamic> json) {
    int n(Object? v) => v is num && v >= 0 ? v.floor() : 0;
    final push = json['push'];
    final raw = json['deliveries'];
    final age = json['oldest_unattempted_age_seconds'];
    return NotificationHealth(
      pushEnabled: push is Map && push['enabled'] == true,
      provider: push is Map && push['provider'] is String
          ? push['provider'] as String
          : 'disabled',
      deliveries: {
        if (raw is Map)
          for (final channel in raw.entries)
            if (channel.value is Map)
              '${channel.key}': {
                for (final s in (channel.value as Map).entries)
                  '${s.key}': n(s.value),
              },
      },
      deadLetterBacklog: n(json['dead_letter_backlog']),
      oldestUnattemptedAt: json['oldest_unattempted_at'] as String?,
      oldestUnattemptedAgeSeconds: age is num
          ? age.floor().clamp(0, 1 << 40)
          : null,
      notificationsLast24h: n(json['notifications_last_24h']),
      unreadTotal: n(json['unread_total']),
    );
  }

  final bool pushEnabled;
  final String provider;

  /// Channel, then status, then how many.
  final Map<String, Map<String, int>> deliveries;
  final int deadLetterBacklog;
  final String? oldestUnattemptedAt;
  final int? oldestUnattemptedAgeSeconds;
  final int notificationsLast24h;
  final int unreadTotal;

  int get waiting =>
      (deliveries['PUSH']?['PENDING'] ?? 0) +
      (deliveries['EMAIL']?['PENDING'] ?? 0);

  /// The one-line verdict at the top of the screen.
  ({Tone tone, String title, String detail}) get verdict {
    final age = oldestUnattemptedAgeSeconds;
    if (age != null && age >= unattemptedAlertSeconds) {
      return (
        tone: Tone.danger,
        title: 'A notification has waited ${ageText(age)} without being tried.',
        detail:
            'Notifications are usually sent within a minute. The worker may '
            'be stopped: check that it is running and read its logs.',
      );
    }
    if (deadLetterBacklog > 0) {
      return (
        tone: Tone.warning,
        title:
            '$deadLetterBacklog '
            '${deadLetterBacklog == 1 ? 'notification was' : 'notifications were'} '
            'given up on.',
        detail:
            'Each was tried several times and failed every time. The '
            "worker's logs say why (an invalid device, or the provider "
            'refusing).',
      );
    }
    return (
      tone: Tone.success,
      title: 'Notifications are being delivered.',
      detail: 'Nothing is stuck and nothing has been given up on.',
    );
  }
}

/// "45 seconds", "12 minutes", "3 hours", "2 days".
String ageText(int seconds) {
  String plural(int n, String unit) => '$n $unit${n == 1 ? '' : 's'}';
  if (seconds < 60) return plural(seconds < 0 ? 0 : seconds, 'second');
  if (seconds < 3600) return plural(seconds ~/ 60, 'minute');
  if (seconds < 86400) return plural(seconds ~/ 3600, 'hour');
  return plural(seconds ~/ 86400, 'day');
}

const _channels = {'PUSH': 'Phone notifications', 'EMAIL': 'Email'};
const _statuses = {
  'PENDING': 'Waiting to be sent',
  'ATTEMPTED': 'Being sent',
  'PROVIDER_ACCEPTED': 'Handed to the provider',
  'FAILED': 'Failed, will be tried again',
  'DEAD': 'Given up',
};

String _words(String code) => code.isEmpty
    ? code
    : code[0] + code.substring(1).toLowerCase().replaceAll('_', ' ');

/// Who may read it (the website's `NOTIFICATION_HEALTH_ROLES`).
const notificationHealthRoles = [
  PlatformRole.superAdmin,
  PlatformRole.platformAdmin,
  PlatformRole.support,
];

/// Whether notifications are getting out: what is stuck, what was given
/// up on, and the deliveries by channel and result.
class AdminNotificationHealthScreen extends StatefulWidget {
  const AdminNotificationHealthScreen({super.key});

  @override
  State<AdminNotificationHealthScreen> createState() =>
      _AdminNotificationHealthScreenState();
}

class _AdminNotificationHealthScreenState
    extends State<AdminNotificationHealthScreen> {
  static const _title = 'Notification health';
  NotificationHealth? _health;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, notificationHealthRoles)) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final ApiClient api = adminApi(context);
      final health = NotificationHealth.fromJson(
        (await api.get('/v1/admin/notifications/health')).body,
      );
      if (mounted) setState(() => _health = health);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, notificationHealthRoles)) {
      return const AdminPageFrame(
        title: _title,
        children: [
          RoleNoAccess(
            what: 'notification health',
            roles: notificationHealthRoles,
          ),
        ],
      );
    }
    final h = _health;
    return AdminPageFrame(
      title: _title,
      onRefresh: _load,
      children: [
        const AdminIntro(
          _title,
          'Whether notifications reach people: what is waiting, what '
          'failed, and what was given up on. Pull down to read it again.',
        ),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (h == null)
          const LoadingBlock('Loading notification health')
        else ...[
          Notice(
            h.verdict.title,
            key: const Key('health-verdict'),
            tone: h.verdict.tone,
            detail: h.verdict.detail,
          ),
          const SizedBox(height: Space.x3),
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ToneBadge(
                h.pushEnabled
                    ? 'Phone notifications are on'
                    : 'Phone notifications are off',
                tone: h.pushEnabled ? Tone.success : Tone.neutral,
              ),
              Text(
                h.pushEnabled
                    ? 'Sent through ${h.provider}.'
                    : 'No push provider is set on this server, so people '
                          'only see notifications inside the app and by '
                          'email.',
              ),
            ],
          ),
          AdminSection(
            title: 'At a glance',
            children: [
              FigureRow(
                'Notifications in the last 24 hours',
                h.notificationsLast24h,
              ),
              FigureRow('Unread, everybody', h.unreadTotal),
              FigureRow('Given up on', h.deadLetterBacklog, emphasis: true),
              FigureRow('Waiting to be tried', h.waiting),
              if (h.oldestUnattemptedAt != null)
                MetaText(
                  'The oldest one not tried yet has waited '
                  '${h.oldestUnattemptedAgeSeconds == null ? '' : '${ageText(h.oldestUnattemptedAgeSeconds!)}, '}'
                  'since ${formatWhen(h.oldestUnattemptedAt)}.',
                ),
            ],
          ),
          AdminSection(
            title: 'Deliveries by result',
            children: [
              const Text(
                'Each notification is delivered once per device. A failed '
                'delivery is tried again; after several failures it is '
                'given up on.',
              ),
              const SizedBox(height: Space.x2),
              if (h.deliveries.isEmpty)
                const Text('Nothing has been sent yet.'),
              for (final channel in h.deliveries.keys.toList()..sort())
                for (final status in [
                  ..._statuses.keys.where(h.deliveries[channel]!.containsKey),
                  ...(h.deliveries[channel]!.keys
                      .where((s) => !_statuses.containsKey(s))
                      .toList()
                    ..sort()),
                ])
                  FigureRow(
                    '${_channels[channel] ?? _words(channel)}: '
                    '${_statuses[status] ?? _words(status)}',
                    h.deliveries[channel]![status]!,
                    key: Key('health-$channel-$status'),
                    emphasis: status == 'DEAD' || status == 'FAILED',
                  ),
            ],
          ),
        ],
      ],
    );
  }
}
