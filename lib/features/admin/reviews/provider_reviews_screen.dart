import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'provider_reviews_data.dart';

const _intro =
    'Reviews of service providers wait here until they are checked: publish '
    'those that keep to the rules, reject the rest with a reason. Reported '
    'reviews come back with every report: keep them published or hide them. '
    'The oldest are first.';

const _statusOptions = [
  SelectOption('PENDING', 'Waiting to be checked'),
  SelectOption('PUBLISHED', 'Published'),
  SelectOption('HIDDEN', 'Hidden'),
  SelectOption('REJECTED', 'Rejected'),
];

/// Reviews of service providers waiting to be checked, the reported ones,
/// and every review, with the moderation actions.
class AdminProviderReviewsScreen extends StatefulWidget {
  const AdminProviderReviewsScreen({super.key});

  @override
  State<AdminProviderReviewsScreen> createState() =>
      _AdminProviderReviewsScreenState();
}

class _AdminProviderReviewsScreenState
    extends State<AdminProviderReviewsScreen> {
  String _queue = 'NEW';
  String? _status;
  int _page = 1;
  ReviewPage? _data;
  Map<String, int> _counts = const {};
  Object? _error;
  bool _loading = false;
  bool _started = false;
  int _asked = 0;
  int _version = 0;
  Outcome? _outcome;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.reviewModeration)) _load();
  }

  ReviewModerationAdmin get _repo => ReviewModerationAdmin(adminApi(context));

  Future<void> _load() async {
    final ask = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _repo.list(
        queue: _queue,
        status: _status,
        page: _page,
      );
      if (!mounted || ask != _asked) return;
      setState(() {
        _data = data;
        _counts = data.counts;
        _loading = false;
        _version++;
      });
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _go({String? queue, String? status, bool keepStatus = true, int? page}) {
    setState(() {
      if (queue != null) _queue = queue;
      if (!keepStatus) _status = status;
      _page = page ?? 1;
      _data = null;
      _outcome = null;
    });
    _load();
  }

  void _done(Outcome outcome) {
    setState(() => _outcome = outcome);
    _load();
  }

  String _chip(String label, int? count) =>
      count == null ? label : '$label ($count)';

  Widget _empty(ReviewPage data) {
    if (data.total > 0) {
      return EmptyBlock(
        'There is no page ${data.page} of these reviews',
        key: const Key('reviews-empty'),
        actionLabel: 'Go to page 1',
        onAction: () => _go(page: 1),
      );
    }
    return EmptyBlock(
      switch (_queue) {
        'REPORTED' => 'No reported reviews',
        'NEW' => 'No new reviews to check',
        _ => 'No reviews here',
      },
      key: const Key('reviews-empty'),
      body: _queue == 'ALL'
          ? 'Try another status.'
          : 'Nothing is waiting for you right now.',
    );
  }

  List<Widget> _list() {
    final data = _data;
    final error = _error;
    if (error != null) return [LoadError(error, onRetry: _load)];
    if (data == null) return const [LoadingBlock('Loading reviews')];
    if (data.items.isEmpty) return [_empty(data)];
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: Space.x3),
        child: Text(
          '${plural(data.total, 'review')}'
          '${data.totalPages > 1 ? ', page ${data.page} of ${data.totalPages}' : ''}',
          key: const Key('reviews-count'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
      ),
      if (_loading) const LinearProgressIndicator(),
      for (final r in data.items)
        _ReviewCard(
          key: ValueKey('review-${r.id}-$_version'),
          review: r,
          repo: _repo,
          onDone: _done,
        ),
      PageSwitcher(
        page: data.page,
        pages: data.totalPages,
        label: 'Reviews',
        onPage: (p) => _go(page: p),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.reviewModeration)) {
      return const AdminPageFrame(
        title: 'Reviews',
        children: [
          RoleNoAccess(
            what: 'review moderation',
            roles: AdminRoles.reviewModeration,
          ),
        ],
      );
    }
    final outcome = _outcome;
    return AdminPageFrame(
      title: 'Reviews',
      onRefresh: _load,
      children: [
        const AdminIntro('Reviews', _intro),
        ChipBar<String>(
          label: 'Review queues',
          keyPrefix: 'review-queue',
          selected: _queue,
          choices: [
            (value: 'NEW', label: _chip('New', _counts['PENDING'])),
            (value: 'REPORTED', label: _chip('Reported', _counts['REPORTED'])),
            (value: 'ALL', label: 'All reviews'),
          ],
          onSelected: (q) => _go(queue: q),
        ),
        if (_queue != 'NEW') ...[
          SearchableSelectField<String>(
            key: ValueKey('review-status-$_queue'),
            label: 'Status',
            anyLabel: 'Any status',
            value: _status,
            options: _statusOptions,
            onChanged: (v) => _go(status: v, keepStatus: false),
          ),
          const SizedBox(height: Space.x3),
        ],
        if (outcome != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Notice(
              outcome.message,
              key: const Key('review-outcome'),
              tone: outcome.tone,
            ),
          ),
        ..._list(),
      ],
    );
  }
}

class _ReviewCard extends StatefulWidget {
  const _ReviewCard({
    super.key,
    required this.review,
    required this.repo,
    required this.onDone,
  });

  final ModeratedReview review;
  final ReviewModerationAdmin repo;
  final ValueChanged<Outcome> onDone;

  @override
  State<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends State<_ReviewCard> {
  final _reason = TextEditingController();
  final _focus = FocusNode();
  String? _problem;

  @override
  void dispose() {
    _reason.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _ask(String action) async {
    final r = widget.review;
    final found = moderationReasonProblem(action, _reason.text);
    if (found != null) {
      setState(() => _problem = found);
      _focus.requestFocus();
      return;
    }
    setState(() => _problem = null);
    final verb = moderationVerb(action, r.status);
    final reason = _reason.text.trim();
    Outcome? result;
    String? fieldProblem;
    await showReasonDialog(
      context,
      title: '$verb?',
      confirmLabel: 'Yes, ${verb.toLowerCase()}',
      busyLabel: 'Saving…',
      danger: action != 'PUBLISH',
      body: moderationExplained[action],
      after: moderationNeedsReason(action) && reason.isNotEmpty
          ? 'Reason: $reason'
          : null,
      onConfirm: (_) async {
        try {
          await widget.repo.moderate(r.id, action, reason);
          result = done(
            'The review by ${r.reviewerName} is '
            '${moderationDone(action, r.status)}.',
          );
          return null;
        } on ApiFailure catch (f) {
          if (f.status == 409) {
            result = warned(
              'Another moderator already changed this review. The queue has '
              'been refreshed.',
            );
            return null;
          }
          final field = f.fields['reason'];
          if (field != null) {
            fieldProblem = field;
            return null;
          }
          return DialogProblem(f.message);
        }
      },
    );
    if (!mounted) return;
    final outcome = result;
    if (outcome != null) {
      widget.onDone(outcome);
    } else if (fieldProblem != null) {
      setState(() => _problem = fieldProblem);
      _focus.requestFocus();
    }
  }

  Widget _decide(BuildContext context, ModeratedReview r) {
    final actions = r.actions;
    if (actions.isEmpty) {
      return const MetaText('Nothing to decide on this review.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: Key('reason-${r.id}'),
          controller: _reason,
          focusNode: _focus,
          minLines: 2,
          maxLines: 4,
          maxLength: moderationReasonMax + 50,
          onChanged: (_) => setState(() => _problem = null),
          decoration: InputDecoration(
            labelText: 'Reason (optional)',
            counterText: '',
            helperText:
                'Needed for everything but publishing; the reviewer (or, for '
                'a reply, the provider) is told it. '
                '${reasonCounterWords(_reason.text)}.',
            helperMaxLines: 4,
            errorText: _problem,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x3),
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x2,
          children: [
            for (final a in actions)
              Semantics(
                label:
                    '${moderationVerb(a, r.status)}: the review by '
                    '${r.reviewerName}',
                excludeSemantics: true,
                button: true,
                child: switch (a) {
                  'PUBLISH' => FilledButton(
                    key: Key('${a.toLowerCase()}-${r.id}'),
                    onPressed: () => _ask(a),
                    child: Text(moderationVerb(a, r.status)),
                  ),
                  'REJECT' => DangerButton(
                    key: Key('${a.toLowerCase()}-${r.id}'),
                    label: moderationVerb(a, r.status),
                    onPressed: () => _ask(a),
                  ),
                  _ => OutlinedButton(
                    key: Key('${a.toLowerCase()}-${r.id}'),
                    onPressed: () => _ask(a),
                    child: Text(moderationVerb(a, r.status)),
                  ),
                },
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.review;
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final when = r.publishedAt ?? r.createdAt;
    final kind = r.profileKind;
    final slug = r.profileSlug;
    final about = r.profileName == null
        ? 'About a profile that no longer exists'
        : 'About ${r.profileName}';
    final rest = [
      ?r.basisText,
      if (r.createdAt != null) 'written ${formatDay(r.createdAt)}',
    ].join(' · ');
    final removedAt = r.replyRemovedAt;
    final removedReason = r.replyRemovedReason;
    final modBy = r.moderationBy;
    final modAt = r.moderationAt;
    return AdminSection(
      title: r.reviewerName,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ToneBadge(r.statusText, tone: reviewStatusTone(r.status)),
        ),
        const SizedBox(height: Space.x1),
        Semantics(
          label: '${r.rating} out of 5 stars',
          excludeSemantics: true,
          child: Text(
            '${'★' * r.rating}${'☆' * (5 - r.rating)}',
            style: TextStyle(color: c.warning, fontSize: 18),
          ),
        ),
        if (when != null) MetaText(formatDay(when)),
        const SizedBox(height: Space.x2),
        Text(r.text),
        const SizedBox(height: Space.x3),
        if (r.profileName != null && kind != null && slug != null)
          LinkText(
            about,
            key: Key('profile-${r.id}'),
            onTap: () => AppScope.of(context).openLink(
              Uri.parse(
                '${AppConfig.webBaseUrl}/directory/'
                '${Uri.encodeComponent(kind)}/${Uri.encodeComponent(slug)}',
              ),
            ),
          )
        else
          MetaText(about),
        if (rest.isNotEmpty) MetaText(rest),
        MetaText(
          '${r.kindText}'
          '${r.authorName == null ? '' : ', written by ${r.authorName}'}'
          '${r.reviewerUserId == null ? '' : ' (account ${r.reviewerUserId})'}',
        ),
        if (r.moderationReason != null)
          MetaText(
            'Last decision${modBy == null ? '' : ' by $modBy'}'
            '${modAt == null ? '' : ', ${formatWhen(modAt)}'}: '
            '${r.moderationReason}',
          ),
        if (r.replyRemoved)
          MetaText(
            'The provider’s reply was removed'
            '${removedAt == null ? '' : ' ${formatWhen(removedAt)}'}'
            '${removedReason == null ? '.' : ': $removedReason'}',
          ),
        if (r.reportCount > 0) ...[
          const SizedBox(height: Space.x2),
          _Reports(review: r, repo: widget.repo),
        ],
        if (r.replyText != null) ...[
          const SizedBox(height: Space.x2),
          Container(
            key: Key('reply-${r.id}'),
            padding: const EdgeInsets.all(Space.x3),
            decoration: BoxDecoration(
              color: c.sunken,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reply from ${r.profileName ?? 'the provider'}',
                  style: text.titleSmall,
                ),
                const SizedBox(height: Space.x1),
                Text(r.replyText!),
              ],
            ),
          ),
        ],
        const Divider(height: Space.x6),
        _decide(context, r),
      ],
    );
  }
}

/// The open reports of a reported review, read from its detail.
class _Reports extends StatefulWidget {
  const _Reports({required this.review, required this.repo});

  final ModeratedReview review;
  final ReviewModerationAdmin repo;

  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  List<ReviewReport>? _reports;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await widget.repo.get(widget.review.id);
      if (mounted) setState(() => _reports = r.reports);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final n = widget.review.reportCount;
    final reports = _reports;
    final error = _error;
    return Container(
      key: Key('reports-${widget.review.id}'),
      padding: const EdgeInsets.all(Space.x3),
      decoration: BoxDecoration(
        color: c.warningSoft,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            n == 1 ? '1 open report' : '$n open reports',
            style: TextStyle(fontWeight: FontWeight.w600, color: c.warning),
          ),
          const SizedBox(height: Space.x1),
          if (error != null) ...[
            Text(
              error is ApiFailure
                  ? error.message
                  : 'Something went wrong. Please try again.',
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: Key('reports-retry-${widget.review.id}'),
                onPressed: _load,
                child: const Text('Try again'),
              ),
            ),
          ] else if (reports == null)
            const MetaText('Loading the reasons…')
          else
            for (final rep in reports)
              if (rep.open)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x1),
                  child: Text(
                    '“${rep.reason}”'
                    '${rep.createdAt == null ? '' : ', ${formatWhen(rep.createdAt)}'}',
                  ),
                ),
        ],
      ),
    );
  }
}
