import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'operations_data.dart';

/// What happened to our email after the provider accepted it: figures,
/// spikes, recent problems and the addresses we stopped emailing.
class AdminEmailDeliveriesScreen extends StatefulWidget {
  const AdminEmailDeliveriesScreen({super.key});

  @override
  State<AdminEmailDeliveriesScreen> createState() =>
      _AdminEmailDeliveriesScreenState();
}

class _AdminEmailDeliveriesScreenState
    extends State<AdminEmailDeliveriesScreen> {
  EmailDeliveryOverview? _overview;
  Object? _error;
  bool _loading = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.emailDelivery)) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final overview = await EmailDeliveriesAdmin(adminApi(context)).overview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.emailDelivery)) {
      return const AdminPageFrame(
        title: 'Email delivery',
        children: [
          RoleNoAccess(what: 'email delivery', roles: AdminRoles.emailDelivery),
        ],
      );
    }
    final overview = _overview;
    return AdminPageFrame(
      title: 'Email delivery',
      onRefresh: _load,
      children: [
        const AdminIntro(
          'Email delivery',
          'What happened to our email after the provider accepted it: '
              'delivered, bounced or marked as spam, the spikes, and the '
              'addresses we stopped emailing.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('email-check-again'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Check again'),
          ),
        ),
        const SizedBox(height: Space.x4),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (overview == null)
          const LoadingBlock('Loading the email figures')
        else ...[
          if (!overview.webhookConfigured)
            const AdminSection(
              key: Key('email-webhook-off'),
              title: 'Delivery reports are off',
              children: [
                Text(
                  'This server does not receive the email provider’s '
                  'delivery reports, so bounces and spam complaints are not '
                  'recorded and no address is suppressed. They are turned on '
                  'with the provider’s webhook signing secret in the '
                  'server’s settings (RESEND_WEBHOOK_SECRET).',
                ),
              ],
            ),
          _Figures(overview),
          _Spikes(overview.alerts),
          _Problems(overview.problems),
        ],
        const _Suppressions(),
      ],
    );
  }
}

class _Figures extends StatelessWidget {
  const _Figures(this.overview);
  final EmailDeliveryOverview overview;

  @override
  Widget build(BuildContext context) => AdminSection(
    title: 'Figures',
    children: [
      const Text(
        "Delivered, bounced and spam figures come from the provider's "
        'reports. Rates are of the messages accepted in the period.',
      ),
      _Period('Last 24 hours', overview.last24h, 'day'),
      _Period('Last 7 days', overview.last7d, 'week'),
    ],
  );
}

class _Period extends StatelessWidget {
  const _Period(this.title, this.counts, this.keyName);
  final String title;
  final EmailCounts counts;
  final String keyName;

  @override
  Widget build(BuildContext context) => Padding(
    key: Key('email-figures-$keyName'),
    padding: const EdgeInsets.only(top: Space.x4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        const SizedBox(height: Space.x2),
        FigureRow('Accepted by the provider', counts.accepted),
        FigureRow('Delivered', counts.delivered),
        FigureRow(
          'Bounced (${rateText(counts.bounceRate)})',
          counts.bounced,
          emphasis: true,
        ),
        FigureRow(
          'Marked as spam (${rateText(counts.complaintRate)})',
          counts.complained,
          emphasis: true,
        ),
        FigureRow('Delayed', counts.delayed),
        FigureRow('Not sent: suppressed', counts.suppressed),
        FigureRow('Refused by the provider', counts.failed, emphasis: true),
      ],
    ),
  );
}

/// One figure: its label and number on a line. An emphasised figure above
/// zero is shown in the danger colour.
class FigureRow extends StatelessWidget {
  const FigureRow(this.label, this.value, {super.key, this.emphasis = false});

  final String label;
  final int value;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final strong = emphasis && value > 0;
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(vertical: Space.x1),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: emphasis
                    ? text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)
                    : text.bodyMedium,
              ),
            ),
            const SizedBox(width: Space.x2),
            Text(
              '$value',
              style: text.titleMedium?.copyWith(
                color: strong ? c.danger : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Spikes extends StatelessWidget {
  const _Spikes(this.alerts);
  final List<EmailAlert> alerts;

  @override
  Widget build(BuildContext context) => AdminSection(
    title: 'Spikes',
    children: [
      const Text(
        'Checked every 5 minutes over the last hour: at least 5 bounces that '
        'are 5% or more of the email accepted, or at least 3 spam complaints '
        'that are 0.1% or more.',
      ),
      const SizedBox(height: Space.x3),
      if (alerts.isEmpty) const Text('No spike in the last 7 days.'),
      for (final a in alerts)
        Padding(
          key: Key('alert-${a.id}'),
          padding: const EdgeInsets.only(bottom: Space.x2),
          child: Notice(
            '${a.label}: ${a.events} in the hour to ${formatWhen(a.windowEnd)}',
            tone: Tone.warning,
            detail:
                'Out of ${plural(a.accepted, 'email')} accepted in that hour. '
                'Check what was sent then and to whom; a list that is out of '
                'date or a template that looks like spam are the usual '
                'causes.',
          ),
        ),
    ],
  );
}

class _Problems extends StatelessWidget {
  const _Problems(this.problems);
  final List<EmailProblem> problems;

  @override
  Widget build(BuildContext context) => AdminSection(
    title: 'Recent problems',
    children: [
      const Text(
        'The latest 50. Addresses are never stored: each recipient is shown '
        'as the start of its fingerprint.',
      ),
      const SizedBox(height: Space.x3),
      if (problems.isEmpty)
        const Text(
          'No email has bounced, been marked as spam or been refused.',
        ),
      for (final (i, p) in problems.indexed)
        AdminRow(
          key: Key('problem-$i'),
          title: emailKindLabel(p.kind),
          lines: [
            Text(p.whatHappened),
            Text(
              'Recipient: ${p.recipient}',
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            MetaText(formatWhen(p.updatedAt)),
          ],
        ),
    ],
  );
}

class _Suppressions extends StatefulWidget {
  const _Suppressions();

  @override
  State<_Suppressions> createState() => _SuppressionsState();
}

class _SuppressionsState extends State<_Suppressions> {
  final _email = TextEditingController();
  List<EmailSuppression>? _items;
  bool _lookedUp = false;
  bool _loading = false;
  String? _fieldError;
  String? _done;

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final email = _email.text.trim();
    setState(() {
      _loading = true;
      _fieldError = null;
      _done = null;
    });
    try {
      final items = await EmailDeliveriesAdmin(adminApi(context))
          .suppressions(email: email);
      if (!mounted) return;
      setState(() {
        _items = items;
        _lookedUp = email.isNotEmpty;
        _loading = false;
      });
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _fieldError = f.fields['email'] ?? f.message;
        _loading = false;
      });
    }
  }

  String get _status {
    final n = _items!.length;
    if (n == 0) {
      return _lookedUp
          ? 'This address is not suppressed.'
          : 'No address is suppressed.';
    }
    return '${plural(n, 'suppressed address', 'suppressed addresses')}.';
  }

  Future<void> _clear(EmailSuppression s) async {
    final api = EmailDeliveriesAdmin(adminApi(context));
    var message = 'The address can be emailed again.';
    final why = s.reason == 'COMPLAINT'
        ? 'This person marked our email as spam. Clear it only if they '
              'asked to receive email again.'
        : 'This address bounced permanently. Clear it only if the person '
              'fixed their mailbox.';
    final cleared = await showReasonDialog(
      context,
      title: 'Email this address again?',
      body: '$why The change is recorded in the audit log.',
      reasonLabel: 'Why',
      reasonMin: 5,
      reasonMax: 500,
      emptyReason: 'Say why, in at least 5 characters.',
      shortReason: 'Say why, in at least 5 characters.',
      longReason: 'Keep it to 500 characters.',
      confirmLabel: 'Clear the suppression',
      busyLabel: 'Clearing…',
      onConfirm: (input) async {
        try {
          if (!await api.clear(s.hash, input.reason)) {
            message = 'It was already cleared.';
          }
          return null;
        } on ApiFailure catch (f) {
          final field = f.fields['reason'];
          return field != null
              ? DialogProblem(field, field: 'reason')
              : DialogProblem(f.message);
        }
      },
    );
    if (!cleared || !mounted) return;
    setState(() {
      _items = [
        for (final i in _items ?? const <EmailSuppression>[])
          if (i.hash != s.hash) i,
      ];
      _done = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final typed = _email.text.trim().isNotEmpty;
    return AdminSection(
      title: 'Suppressed addresses',
      children: [
        const Text(
          'After a permanent bounce or a spam complaint we stop emailing an '
          'address, except for sign-in codes, password and address changes '
          'and account notices. Look an address up, or list the latest 200.',
        ),
        const SizedBox(height: Space.x3),
        TextField(
          key: const Key('suppression-email'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) {
            if (!_loading) _find();
          },
          decoration: InputDecoration(
            labelText: 'Email address',
            helperText: 'Optional',
            errorText: _fieldError,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('suppression-go'),
            onPressed: _loading ? null : _find,
            child: Text(typed ? 'Look up' : 'List the latest'),
          ),
        ),
        if (_loading) const LoadingBlock('Loading the suppressed addresses'),
        if (_done != null) ...[
          const SizedBox(height: Space.x3),
          Notice(_done!, key: const Key('suppression-done')),
        ],
        if (items != null && !_loading) ...[
          const SizedBox(height: Space.x3),
          Text(
            _status,
            key: const Key('suppression-status'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: Space.x3),
          for (final s in items)
            AdminRow(
              key: Key('suppression-${s.hash}'),
              title: s.fingerprint,
              mono: true,
              lines: [
                Text('Why: ${s.reasonLabel}'),
                MetaText('Since ${formatWhen(s.updatedAt)}'),
              ],
              trailing: OutlinedButton(
                key: Key('clear-${s.hash}'),
                onPressed: () => _clear(s),
                child: const Text('Clear'),
              ),
            ),
        ],
      ],
    );
  }
}
