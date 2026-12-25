import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'broadcasts_data.dart';

/// "Another page…" in the list of where a tap leads.
const _custom = 'custom';

/// App notifications (API 0.65.0): write a notification for everybody
/// signed in on the app, and see the ones already sent. The website's
/// `/admin/notifications`.
class AdminBroadcastsScreen extends StatefulWidget {
  const AdminBroadcastsScreen({super.key});

  @override
  State<AdminBroadcastsScreen> createState() => _AdminBroadcastsScreenState();
}

class _AdminBroadcastsScreenState extends State<AdminBroadcastsScreen> {
  BroadcastPage? _data;
  Object? _error;
  bool _loading = false;
  bool _started = false;
  int _page = 1;
  int _asked = 0;
  Timer? _again;

  final _title = TextEditingController();
  final _body = TextEditingController();
  final _customLink = TextEditingController(text: '/');
  String _choice = broadcastLinks.first.value;
  Map<String, String> _errors = const {};
  bool _sending = false;
  Outcome? _notice;

  String get _link => _choice == _custom ? _customLink.text.trim() : _choice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.broadcast)) _load();
  }

  @override
  void dispose() {
    _again?.cancel();
    _title.dispose();
    _body.dispose();
    _customLink.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ask = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await BroadcastsAdmin(adminApi(context)).list(page: _page);
      if (!mounted || ask != _asked) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _go(int page) {
    _page = page;
    _load();
  }

  bool _check(BroadcastLimits limits) {
    final problems = broadcastProblems(
      title: _title.text,
      body: _body.text,
      link: _link,
      limits: limits,
    );
    setState(() => _errors = problems);
    return problems.isEmpty;
  }

  /// Checks the words, asks once more (it cannot be recalled), then sends.
  Future<void> _review(BroadcastLimits limits) async {
    setState(() => _notice = null);
    if (!_check(limits)) return;
    final title = _title.text.trim();
    final body = _body.text.trim();
    final link = _link;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('broadcast-confirm'),
        title: const Text('Send this to everybody on the app?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: Space.x1),
              Text(body),
              const SizedBox(height: Space.x1),
              Text('A tap opens $link'),
              const SizedBox(height: Space.x3),
              const Text('It cannot be changed or recalled.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('broadcast-keep-editing'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            key: const Key('broadcast-send'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, send it'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _sending = true);
    try {
      await BroadcastsAdmin(adminApi(context))
          .send(title: title, body: body, link: link);
      if (!mounted) return;
      _title.clear();
      _body.clear();
      setState(() {
        _sending = false;
        _errors = const {};
        _notice = done('Sent. It reaches phones within a few seconds.');
      });
      _page = 1;
      unawaited(_load());
      // The API sends within a few seconds: look again shortly, so
      // "Sending" becomes "Sent".
      _again?.cancel();
      _again = Timer(const Duration(seconds: 8), () {
        if (mounted) _load();
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      final fields = {
        for (final key in const ['title', 'body', 'link'])
          if (f.fields[key] != null) key: f.fields[key]!,
      };
      setState(() {
        _sending = false;
        _errors = fields;
        _notice = fields.isEmpty
            ? failed(
                f.message,
                detail: f.traceId == null ? null : 'Reference: ${f.traceId}',
              )
            : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.broadcast)) {
      return const AdminPageFrame(
        title: 'App notifications',
        children: [
          RoleNoAccess(what: 'app notifications', roles: AdminRoles.broadcast),
        ],
      );
    }
    final data = _data;
    return AdminPageFrame(
      title: 'App notifications',
      onRefresh: _load,
      children: [
        const AdminIntro(
          'App notifications',
          'Send a notification to everybody who uses the mobile app. People '
              'are also told, without anything written here, when a new '
              'property is approved.',
        ),
        if (_error != null && data == null)
          LoadError(_error!, onRetry: _load)
        else if (data == null)
          const LoadingBlock('Loading the notifications')
        else ...[
          _compose(data),
          _sent(data),
        ],
      ],
    );
  }

  Widget _compose(BroadcastPage data) {
    final limits = data.limits;
    final notice = _notice;
    return AdminSection(
      title: 'Write a notification',
      children: [
        const Text(
          'It goes to everybody who is signed in on the mobile app: into '
          'their notifications, and as a pop-up on their phone unless they '
          'switched announcements off. It cannot be changed or recalled once '
          'sent.',
        ),
        if (!data.pushEnabled) ...[
          const SizedBox(height: Space.x3),
          const Notice(
            'Push is not set up on this server.',
            key: Key('broadcast-push-off'),
            tone: Tone.warning,
            detail:
                'A notification sent now appears in people\'s notifications '
                'list, but does not pop up on their phones.',
          ),
        ],
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('broadcast-title'),
          controller: _title,
          enabled: !_sending,
          maxLength: limits.title,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Title',
            errorText: _errors['title'],
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('broadcast-body'),
          controller: _body,
          enabled: !_sending,
          maxLength: limits.body,
          // One paragraph: the keyboard offers no new line.
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          minLines: 2,
          maxLines: 5,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Message',
            helperText: 'One short paragraph.',
            errorText: _errors['body'],
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: const Key('broadcast-link'),
          label: 'A tap opens',
          value: _choice,
          enabled: !_sending,
          options: [
            for (final l in broadcastLinks) SelectOption(l.value, l.label),
            const SelectOption(_custom, 'Another page…'),
          ],
          onChanged: (v) =>
              setState(() => _choice = v ?? broadcastLinks.first.value),
        ),
        if (_choice == _custom) ...[
          const SizedBox(height: Space.x3),
          TextField(
            key: const Key('broadcast-custom-link'),
            controller: _customLink,
            enabled: !_sending,
            maxLength: limits.link,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Page address',
              helperText:
                  'The part after the site name, for example '
                  '/listings/sunny-cottage.',
              helperMaxLines: 3,
              errorText: _errors['link'],
              errorMaxLines: 3,
            ),
          ),
        ] else if (_errors['link'] != null) ...[
          const SizedBox(height: Space.x2),
          Notice(_errors['link']!, tone: Tone.danger),
        ],
        const SizedBox(height: Space.x3),
        _PhonePreview(title: _title.text, body: _body.text),
        if (notice != null) ...[
          const SizedBox(height: Space.x3),
          Notice(
            notice.message,
            key: const Key('broadcast-notice'),
            tone: notice.tone,
            detail: notice.detail,
          ),
        ],
        const SizedBox(height: Space.x3),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('broadcast-review'),
            onPressed: _sending ? null : () => _review(limits),
            icon: const Icon(Icons.send_outlined),
            label: Text(_sending ? 'Sending…' : 'Review and send'),
          ),
        ),
      ],
    );
  }

  Widget _sent(BroadcastPage data) {
    final page = data.page;
    return AdminSection(
      title: 'Sent',
      children: [
        Text(
          '${page.total} in all. "People" is how many received it, not how '
          'many opened it.',
          key: const Key('broadcast-count'),
          style: TextStyle(color: context.colors.muted),
        ),
        const SizedBox(height: Space.x3),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) LoadError(_error!, onRetry: _load),
        if (page.items.isEmpty)
          const EmptyBlock('Nothing has been sent yet.')
        else
          for (final b in page.items)
            AdminRow(
              key: Key('broadcast-${b.id}'),
              title: b.title,
              badges: [
                ToneBadge(
                  b.sent ? 'Sent' : 'Sending',
                  tone: b.sent ? Tone.success : Tone.info,
                ),
              ],
              lines: [
                Text(b.body),
                MetaText(
                  [
                    formatWhen(b.createdAt),
                    if (b.createdByName.isNotEmpty) 'by ${b.createdByName}',
                    if (b.sent) plural(b.recipients, 'person', 'people'),
                    'opens ${b.link}',
                  ].join(' · '),
                ),
              ],
            ),
        PageSwitcher(
          page: page.page,
          pages: page.totalPages,
          onPage: _go,
          label: 'Pages of sent notifications',
        ),
      ],
    );
  }
}

/// The notification as a phone shows it, so the words are checked before
/// they are sent.
class _PhonePreview extends StatelessWidget {
  const _PhonePreview({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final shownTitle = title.trim().isEmpty ? 'Your title' : title.trim();
    final shownBody = body.trim().isEmpty ? 'Your message' : body.trim();
    return Semantics(
      container: true,
      label: 'How it will look on a phone: $shownTitle. $shownBody',
      child: ExcludeSemantics(
        child: Container(
          key: const Key('broadcast-preview'),
          padding: const EdgeInsets.all(Space.x3),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.notifications_active_outlined, color: c.primary),
              const SizedBox(width: Space.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('RightProperty365 · now', style: text.bodySmall),
                    Text(shownTitle, style: text.titleSmall),
                    Text(shownBody, style: text.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
