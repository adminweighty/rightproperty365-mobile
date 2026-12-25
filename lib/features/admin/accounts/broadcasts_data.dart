import '../../../core/api/api_client.dart';
import '../kit/admin_format.dart';

/// An announcement (API 0.65.0): a notification an administrator wrote for
/// everybody signed in on the app. The API queues it; within a few seconds
/// each of those people has it in their notifications, and as a push on
/// their phone unless they switched announcements off.
class Broadcast {
  const Broadcast({
    required this.id,
    required this.title,
    required this.body,
    required this.link,
    required this.status,
    this.createdByName = '',
    this.createdAt = '',
    this.recipients = 0,
    this.sentAt,
  });

  factory Broadcast.fromJson(Map<String, dynamic> json) => Broadcast(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    link: json['link'] as String? ?? '',
    status: json['status'] as String? ?? 'QUEUED',
    createdByName: json['created_by_name'] as String? ?? '',
    createdAt: json['created_at'] as String? ?? '',
    recipients: (json['recipients'] as num?)?.toInt() ?? 0,
    sentAt: json['sent_at'] as String?,
  );

  final String id;
  final String title;
  final String body;

  /// A path in the app, for example `/listings`.
  final String link;

  /// `QUEUED` until the worker has sent it, then `SENT`.
  final String status;
  final String createdByName;
  final String createdAt;

  /// People who got it in their notifications (0 until sent). Never how
  /// many saw it.
  final int recipients;
  final String? sentAt;

  bool get sent => status == 'SENT';
}

/// How long each part of an announcement may be; the API says.
class BroadcastLimits {
  const BroadcastLimits({this.title = 120, this.body = 200, this.link = 300});

  factory BroadcastLimits.fromJson(Map<String, dynamic>? json) {
    const fallback = BroadcastLimits();
    int read(String key, int otherwise) {
      final n = (json?[key] as num?)?.toInt();
      return n == null || n <= 0 ? otherwise : n;
    }

    return BroadcastLimits(
      title: read('title', fallback.title),
      body: read('body', fallback.body),
      link: read('link', fallback.link),
    );
  }

  final int title;
  final int body;
  final int link;
}

/// One page of sent announcements, with what the form needs to know.
class BroadcastPage {
  const BroadcastPage({
    required this.page,
    required this.pushEnabled,
    required this.limits,
  });

  factory BroadcastPage.fromJson(Map<String, dynamic> json) => BroadcastPage(
    page: Paged.fromJson(json, Broadcast.fromJson),
    // Only an explicit false means the server has no push provider.
    pushEnabled: json['push_enabled'] as bool? ?? true,
    limits: BroadcastLimits.fromJson(json['limits'] as Map<String, dynamic>?),
  );

  final Paged<Broadcast> page;

  /// False when the server has no push provider: an announcement then
  /// reaches the notifications list only.
  final bool pushEnabled;
  final BroadcastLimits limits;
}

/// Where a tap on the announcement can lead: pages the app and the website
/// both have (the website's `BROADCAST_LINKS`).
const broadcastLinks = [
  (value: '/account/notifications', label: 'The notifications list'),
  (value: '/', label: 'The home page'),
  (value: '/listings', label: 'All listings'),
  (value: '/listings?deal=sale', label: 'Property for sale'),
  (value: '/listings?deal=rent', label: 'Property to rent'),
  (value: '/directory', label: 'The professionals directory'),
  (value: '/pricing', label: 'Pricing'),
];

/// What is wrong with a link an administrator typed, or null when it is
/// fine.
String? broadcastLinkProblem(String link, [int max = 300]) {
  if (!link.startsWith('/') || link.startsWith('//')) {
    return 'Start with a single /, for example /listings.';
  }
  if (RegExp(r'\s|\\').hasMatch(link)) return 'A link cannot contain spaces.';
  if (link.length > max) return 'Keep the link to $max characters.';
  return null;
}

/// What is wrong with an announcement before it is sent, by field (`title`,
/// `body`, `link`); empty when it can go.
Map<String, String> broadcastProblems({
  required String title,
  required String body,
  required String link,
  required BroadcastLimits limits,
}) {
  final t = title.trim();
  final b = body.trim();
  return {
    if (t.isEmpty)
      'title': 'Write a title.'
    else if (t.length > limits.title)
      'title': 'Keep the title to ${limits.title} characters.',
    if (b.isEmpty)
      'body': 'Write a message.'
    else if (b.length > limits.body)
      'body': 'Keep the message to ${limits.body} characters.'
    else if (RegExp(r'[\r\n]').hasMatch(b))
      'body': 'The message is one paragraph: remove the line breaks.',
    'link': ?broadcastLinkProblem(link, limits.link),
  };
}

/// Announcements, for SUPER_ADMIN and PLATFORM_ADMIN.
class BroadcastsAdmin {
  const BroadcastsAdmin(this.api);
  final ApiClient api;

  static const _path = '/v1/admin/notifications/broadcasts';

  /// Sent announcements, newest first, with the limits and whether push is
  /// set up.
  Future<BroadcastPage> list({int page = 1}) async => BroadcastPage.fromJson(
    (await api.get(withQuery(_path, {'page': page}))).body,
  );

  /// Queues an announcement for everybody on the app. It cannot be changed
  /// or recalled.
  Future<Broadcast> send({
    required String title,
    required String body,
    required String link,
  }) async => Broadcast.fromJson(
    (await api.postJson(_path, {
      'title': title.trim(),
      'body': body.trim(),
      'link': link,
    })).body,
  );
}
