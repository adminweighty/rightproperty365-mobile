import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../core/push/push_messaging.dart';
import 'notification_links.dart';

/// The bell with the unread count; opens the notification centre.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final centre = AppScope.of(context).notificationCentre;
    return ListenableBuilder(
      listenable: centre,
      builder: (context, _) {
        final unread = centre.unreadCount;
        return IconButton(
          key: const Key('notification-bell'),
          tooltip: unread == 0
              ? 'Notifications'
              : 'Notifications, $unread unread',
          icon: unread == 0
              ? const Icon(Icons.notifications_outlined)
              : Badge.count(
                  count: unread,
                  child: const Icon(Icons.notifications_outlined),
                ),
          onPressed: () => context.push(Routes.notifications),
        );
      },
    );
  }
}

/// Handles pushes for the whole app: a tap (from the background or from
/// closed) opens the same screen as the in-app item; a push that arrives on
/// screen, which the phone shows nothing for, updates the count and pops up
/// in the app: an administrator's announcement as a dialog, anything else
/// (a new listing, an enquiry) as a short banner. Everything also works
/// with no push at all.
class PushHandler {
  PushHandler({
    required this.services,
    required this.router,
    required this.messenger,
  });

  final AppServices services;
  final GoRouter router;
  final GlobalKey<ScaffoldMessengerState> messenger;
  final _subscriptions = <StreamSubscription<PushMessage>>[];

  Future<void> start() async {
    _subscriptions
      ..add(services.push.opened.listen(open))
      ..add(services.push.received.listen(_show));
    final launch = await services.push.launchMessage();
    if (launch != null) await open(launch);
  }

  Future<void> open(PushMessage message) async {
    final centre = services.notificationCentre;
    if (!services.auth.signedIn) {
      router.push(Routes.signIn);
      return;
    }
    final id = message.notificationId;
    if (id != null) {
      unawaited(
        services.notifications
            .markRead(id)
            .then((r) => centre.setUnread(r.unreadCount))
            .catchError((Object _) {}),
      );
    }
    final link = message.link;
    if (link == null || message.type == 'SUMMARY') {
      router.push(Routes.notifications);
    } else {
      await openNotificationLink(router, services, link);
    }
  }

  void _show(PushMessage message) {
    unawaited(services.notificationCentre.refresh());
    final title = message.title;
    if (title == null) return;
    // Above whatever screen is open.
    final context = router.routerDelegate.navigatorKey.currentContext;
    if (message.type == 'ANNOUNCEMENT' && context != null) {
      unawaited(_announce(context, message, title));
      return;
    }
    messenger.currentState?.showSnackBar(
      SnackBar(
        key: const Key('push-banner'),
        duration: const Duration(seconds: 8),
        content: Text([title, ?message.body].join('\n')),
        action: SnackBarAction(label: 'Open', onPressed: () => open(message)),
      ),
    );
  }

  /// An announcement on screen: the administrator's words, Open and a way
  /// to put it aside (it stays unread in the notification centre).
  Future<void> _announce(
    BuildContext context,
    PushMessage message,
    String title,
  ) async {
    final body = message.body;
    final wanted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('announcement-dialog'),
        icon: const Icon(Icons.campaign_outlined),
        title: Text(title),
        content: body == null ? null : SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            key: const Key('announcement-dismiss'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('announcement-open'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    if (wanted == true) await open(message);
  }

  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
  }
}
