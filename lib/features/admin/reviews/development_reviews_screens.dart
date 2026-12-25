import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_nav.dart';
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'development_reviews_data.dart';

/// What an administrator who does not review projects sees.
class _NotAReviewer extends StatelessWidget {
  const _NotAReviewer();

  @override
  Widget build(BuildContext context) => EmptyBlock(
    'Your role does not review development projects',
    body:
        'Projects are reviewed by Moderators, Platform Administrators, Super '
        'Administrators and, for their own countries, Market Administrators.',
    actionLabel: 'Back to the overview',
    onAction: () => Navigator.of(context).maybePop(),
  );
}

/// The development reviews queue: projects developers submitted, oldest
/// submission first.
class AdminDevelopmentReviewsScreen extends StatefulWidget {
  const AdminDevelopmentReviewsScreen({super.key});

  @override
  State<AdminDevelopmentReviewsScreen> createState() =>
      _AdminDevelopmentReviewsScreenState();
}

class _AdminDevelopmentReviewsScreenState
    extends State<AdminDevelopmentReviewsScreen> {
  final _list = GlobalKey<PagedListState<ManagedDevelopment>>();
  String _status = 'PENDING_REVIEW';
  String _statusDraft = 'PENDING_REVIEW';
  String? _market;
  String? _marketDraft;
  int _clears = 0;
  bool _forbidden = false;
  List<Country> _countries = const [];

  DevelopmentReviewsAdmin get _repo =>
      DevelopmentReviewsAdmin(adminApi(context));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final list = await adminCountries(adminApi(context));
      if (mounted) setState(() => _countries = list);
    });
  }

  Future<Paged<ManagedDevelopment>> _load(int page) async {
    try {
      return await _repo.list(status: _status, market: _market, page: page);
    } on ApiFailure catch (f) {
      if (f.status == 403 && mounted) setState(() => _forbidden = true);
      rethrow;
    }
  }

  Future<void> _open(ManagedDevelopment d) async {
    await pushAdmin(context, AdminDevelopmentReviewScreen(id: d.id));
    if (mounted) await _list.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    if (_forbidden || !adminMay(context, AdminRoles.developmentReview)) {
      return const AdminPageFrame(
        title: 'Development reviews',
        children: [_NotAReviewer()],
      );
    }
    return AdminPageFrame(
      title: 'Development reviews',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro(
          'Development reviews',
          'Projects developers have submitted, oldest submission first. '
              'Nothing is public until you approve it; a rejected project can '
              'be changed and submitted again.',
        ),
        SearchableSelectField<String>(
          key: ValueKey('development-status-$_clears'),
          label: 'Status',
          value: _statusDraft,
          options: [
            for (final s in developmentQueueStatuses)
              SelectOption(s, moderationLabel(s)),
          ],
          onChanged: (v) => setState(() => _statusDraft = v ?? _statusDraft),
        ),
        const SizedBox(height: Space.x3),
        SearchableSelectField<String>(
          key: ValueKey('development-market-$_clears'),
          label: 'Country',
          anyLabel: 'Any country',
          value: _marketDraft,
          options: countryOptions(_countries),
          onChanged: (v) => setState(() => _marketDraft = v),
        ),
        const SizedBox(height: Space.x3),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('development-filter'),
            onPressed: () => setState(() {
              _status = _statusDraft;
              _market = _marketDraft;
            }),
            child: const Text('Filter'),
          ),
        ),
        const SizedBox(height: Space.x3),
        PagedList<ManagedDevelopment>(
          key: _list,
          filters: (_status, _market),
          load: _load,
          itemBuilder: (context, d) => _row(d),
          loadingLabel: 'Loading projects',
          noun: ('project', 'projects'),
          pagesLabel: 'Project pages',
          empty: _market != null
              ? EmptyBlock(
                  'No projects match those filters',
                  actionLabel: 'Clear filters',
                  onAction: () => setState(() {
                    _market = null;
                    _marketDraft = null;
                    _statusDraft = _status;
                    _clears++;
                  }),
                )
              : EmptyBlock(
                  _status == 'PENDING_REVIEW'
                      ? 'No projects are waiting for review'
                      : 'No projects are '
                            '${moderationLabel(_status).toLowerCase()}',
                ),
        ),
      ],
    );
  }

  Widget _row(ManagedDevelopment d) => AdminRow(
    key: Key('development-${d.id}'),
    title: d.title,
    onTap: () => _open(d),
    badges: [
      ToneBadge(
        moderationLabel(d.moderationStatus),
        tone: moderationTone(d.moderationStatus),
      ),
      if (d.marketName.isNotEmpty) ToneBadge(d.marketName),
    ],
    lines: [
      MetaText(
        d.submittedAt != null
            ? 'Submitted ${formatWhen(d.submittedAt)}'
            : 'Updated ${formatWhen(d.updatedAt)}',
      ),
      Text(d.placeText),
      Text(d.developerText),
      MetaText(
        '${plural(d.phases.length, 'phase')}, '
        '${plural(d.unitTypeCount, 'unit type')}',
      ),
      MetaText(plural(d.photos.length, 'photo')),
    ],
  );
}

/// One project under review: everything the developer entered, and the
/// decision.
class AdminDevelopmentReviewScreen extends StatefulWidget {
  const AdminDevelopmentReviewScreen({super.key, required this.id});

  final String id;

  @override
  State<AdminDevelopmentReviewScreen> createState() =>
      _AdminDevelopmentReviewScreenState();
}

class _AdminDevelopmentReviewScreenState
    extends State<AdminDevelopmentReviewScreen> {
  ManagedDevelopment? _dev;
  Object? _error;
  Outcome? _notice;
  String? _sideError;
  String? _reasonError;
  final _reason = TextEditingController();

  DevelopmentReviewsAdmin get _repo =>
      DevelopmentReviewsAdmin(adminApi(context));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    setState(() => _error = null);
    try {
      final dev = await _repo.read(widget.id);
      if (mounted) setState(() => _dev = dev);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _openLink(String url) => AppScope.of(context).openLink(Uri.parse(url));

  /// Runs [act] from a confirm dialog and sorts out what its failure means.
  Future<void> _decide({
    required String title,
    required String body,
    required String confirmLabel,
    required String busyLabel,
    required bool danger,
    required String doneText,
    required Future<ManagedDevelopment> Function() act,
  }) async {
    ManagedDevelopment? result;
    var conflict = false;
    String? reasonError;
    String? sideError;
    await showReasonDialog(
      context,
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      busyLabel: busyLabel,
      danger: danger,
      onConfirm: (_) async {
        try {
          result = await act();
          return null;
        } on ApiFailure catch (f) {
          if (f.code == 'DEVELOPMENT_STATE_CONFLICT') {
            conflict = true;
            return null;
          }
          final reason = f.fields['reason'];
          if (reason != null) {
            reasonError = reason;
            return null;
          }
          sideError = f.code == 'SELF_REVIEW_FORBIDDEN'
              ? selfReviewText
              : f.message;
          return DialogProblem(sideError!);
        }
      },
    );
    if (!mounted) return;
    setState(() {
      _sideError = sideError;
      _reasonError = reasonError;
      if (result != null) {
        _dev = result;
        _notice = done(doneText);
        _reason.clear();
      } else if (conflict) {
        _notice = warned(developmentConflictText);
      }
    });
    if (result != null || conflict) {
      final scroll = PrimaryScrollController.maybeOf(context);
      if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
    }
    if (conflict) await _read();
  }

  Future<void> _approve() => _decide(
    title: 'Approve and publish this project?',
    body:
        'It becomes public at once, with its photos, on its own page and on '
        'the developer’s profile.',
    confirmLabel: 'Yes, publish it',
    busyLabel: 'Publishing…',
    danger: false,
    doneText: 'Approved. The project and its photos are public now.',
    act: () => _repo.approve(widget.id),
  );

  Future<void> _reject() async {
    final reason = _reason.text.trim();
    final length = reason.runes.length;
    final problem = reason.isEmpty
        ? 'Write the reason. The developer sees it on their project.'
        : length > 1000
        ? 'Keep the reason to 1000 characters or fewer (it has $length).'
        : null;
    setState(() => _reasonError = problem);
    if (problem != null) return;
    await _decide(
      title: 'Reject this project?',
      body:
          'The developer sees your reason. They can change the project and '
          'submit it again.',
      confirmLabel: 'Yes, reject it',
      busyLabel: 'Rejecting…',
      danger: true,
      doneText:
          'Rejected. The developer sees your reason and can change the '
          'project and submit it again.',
      act: () => _repo.reject(widget.id, reason),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dev = _dev;
    final error = _error;
    return AdminPageFrame(
      title: 'Development review',
      onRefresh: _read,
      children: [
        if (error is ApiFailure && error.status == 403)
          const _NotAReviewer()
        else if (error != null)
          LoadError(error, onRetry: _read)
        else if (dev == null)
          const LoadingBlock('Loading the project')
        else
          ..._page(dev),
      ],
    );
  }

  List<Widget> _page(ManagedDevelopment d) {
    final text = Theme.of(context).textTheme;
    return [
      Wrap(
        spacing: Space.x1,
        runSpacing: Space.x1,
        children: [
          ToneBadge(
            moderationLabel(d.moderationStatus),
            tone: moderationTone(d.moderationStatus),
          ),
          if (d.marketName.isNotEmpty) ToneBadge(d.marketName),
        ],
      ),
      const SizedBox(height: Space.x2),
      Semantics(header: true, child: Text(d.title, style: text.headlineSmall)),
      const SizedBox(height: Space.x1),
      MetaText(
        'By ${d.developerText}'
        '${d.submittedAt == null ? '' : ' · Submitted ${formatWhen(d.submittedAt)}'}'
        '${d.reviewedAt == null ? '' : ' · Last reviewed ${formatWhen(d.reviewedAt)}'}',
      ),
      if (d.moderationStatus == 'PUBLISHED')
        LinkText(
          'View the public page',
          key: const Key('development-public'),
          onTap: () => _openLink(
            '${AppConfig.webBaseUrl}/developments/'
            '${d.marketCode.toLowerCase()}/${d.slug}',
          ),
        ),
      const SizedBox(height: Space.x3),
      if (_notice != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(_notice!.message, tone: _notice!.tone),
        ),
      if (d.moderationStatus == 'REJECTED' && d.reviewReason != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Notice(
            'The reason given when it was rejected',
            tone: Tone.danger,
            detail: d.reviewReason,
          ),
        ),
      AdminSection(
        title: 'Summary and description',
        children: [
          Text(d.summary.isEmpty ? 'No summary.' : d.summary),
          const SizedBox(height: Space.x2),
          Text(d.description.isEmpty ? 'No description.' : d.description),
        ],
      ),
      _location(d),
      AdminSection(
        title: 'Status and completion',
        children: [
          Text(
            [
              constructionLabel(d.status),
              ?completionText(d.status.code, d.completion),
            ].join(' · '),
          ),
        ],
      ),
      _photos(d),
      AdminSection(
        title: 'Amenities',
        children: [
          if (d.amenities.isEmpty)
            const Text('None given.')
          else
            Wrap(
              spacing: Space.x1,
              runSpacing: Space.x1,
              children: [for (final a in d.amenities) ToneBadge(a)],
            ),
        ],
      ),
      AdminSection(
        title: 'Investment highlights',
        children: [
          if (d.highlights.isEmpty)
            const Text('None given.')
          else ...[
            if (d.disclaimer.isNotEmpty)
              MetaText('Shown with: ${d.disclaimer}'),
            const SizedBox(height: Space.x2),
            for (final h in d.highlights) LabelValue(h.label, h.value),
          ],
        ],
      ),
      AdminSection(
        title: 'Video',
        children: [
          if (d.videoUrl == null)
            const Text('None given.')
          else
            LinkText(
              'Watch on YouTube',
              key: const Key('development-video'),
              onTap: () => _openLink(d.videoUrl!),
            ),
        ],
      ),
      _phases(d),
      AdminSection(
        title: 'Linked listings',
        children: [
          if (d.linkedListings.isEmpty) const Text('None given.'),
          for (final l in d.linkedListings)
            Text(
              '${l.title} (${l.reference}, '
              '${l.public ? 'public' : 'not public'})',
            ),
        ],
      ),
      _decision(d),
    ];
  }

  Widget _location(ManagedDevelopment d) {
    final lat = d.latitude, lng = d.longitude;
    return AdminSection(
      title: 'Location',
      children: [
        Text(d.fullPlaceText),
        const SizedBox(height: Space.x1),
        if (lat == null || lng == null)
          const MetaText('No position on the map.')
        else ...[
          MetaText(
            '$lat, $lng · '
            '${d.exact ? 'Shown publicly as an exact pin' : 'Shown publicly as an area of about 1 km'}',
          ),
          LinkText(
            'Open in OpenStreetMap',
            key: const Key('development-map'),
            onTap: () => _openLink(
              'https://www.openstreetmap.org/?mlat=$lat&mlon=$lng'
              '#map=16/$lat/$lng',
            ),
          ),
        ],
      ],
    );
  }

  Widget _photos(ManagedDevelopment d) {
    final c = context.colors;
    return AdminSection(
      title: 'Photos (${d.photos.length})',
      children: [
        if (d.photos.isEmpty) const Text('None given.'),
        Wrap(
          spacing: Space.x3,
          runSpacing: Space.x3,
          children: [
            for (final (i, p) in d.photos.indexed)
              SizedBox(
                key: Key('development-photo-${p.id}'),
                width: 140,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _PhotoThumb(
                      url: p.url,
                      alt: p.alt.isEmpty
                          ? 'Photo ${i + 1}, not described'
                          : p.alt,
                    ),
                    const SizedBox(height: Space.x1),
                    p.alt.isEmpty
                        ? Text(
                            'No description',
                            style: TextStyle(color: c.danger),
                          )
                        : MetaText(p.alt),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _phases(ManagedDevelopment d) => AdminSection(
    title: 'Phases and unit types',
    children: [
      if (d.phases.isEmpty) const Text('None given.'),
      for (final p in d.phases)
        Padding(
          key: Key('development-phase-${p.id}'),
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Space.x2,
                runSpacing: Space.x1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    p.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  ToneBadge(
                    constructionLabel(p.status),
                    tone: constructionTone(p.status.code),
                  ),
                ],
              ),
              if (completionText(p.status.code, p.completion) case final t?)
                MetaText(t),
              if (p.unitTypes.isEmpty) const Text('No unit types.'),
              for (final u in p.unitTypes)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x1),
                  child: Text(u.line),
                ),
            ],
          ),
        ),
    ],
  );

  Widget _decision(ManagedDevelopment d) => AdminSection(
    title: 'Decision',
    children: [
      if (d.moderationStatus != 'PENDING_REVIEW')
        const Text(
          'This project is not waiting for review, so there is nothing to '
          'decide. It comes back to the queue when the developer submits it.',
        )
      else ...[
        const Text(
          'Check that the text has no contact details, the photos are of the '
          'project and described, and the figures are presented as the '
          'developer’s own.',
        ),
        const SizedBox(height: Space.x3),
        if (_sideError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: Notice(_sideError!, tone: Tone.danger),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('development-approve'),
            onPressed: _approve,
            child: const Text('Approve and publish'),
          ),
        ),
        const SizedBox(height: Space.x4),
        TextField(
          key: const Key('development-reason'),
          controller: _reason,
          minLines: 5,
          maxLines: 5,
          maxLength: 1000,
          decoration: InputDecoration(
            labelText: 'Reason for rejecting',
            helperText: 'Say what to change. The developer sees it.',
            helperMaxLines: 3,
            errorText: _reasonError,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: Space.x2),
        Align(
          alignment: Alignment.centerLeft,
          child: DangerButton(
            key: const Key('development-reject'),
            label: 'Reject',
            onPressed: _reject,
          ),
        ),
      ],
    ],
  );
}

/// A small photo, fetched with the administrator's session when its address
/// is on the API.
class _PhotoThumb extends StatefulWidget {
  const _PhotoThumb({required this.url, required this.alt});

  final String url;
  final String alt;

  @override
  State<_PhotoThumb> createState() => _PhotoThumbState();
}

class _PhotoThumbState extends State<_PhotoThumb> {
  Future<Uint8List>? _bytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.url.startsWith('/')) {
      _bytes ??= adminApi(context).getBytes(widget.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final broken = ColoredBox(
      color: c.sunken,
      child: Center(
        child: Icon(Icons.image_not_supported_outlined, color: c.subtle),
      ),
    );
    Widget image;
    if (_bytes == null) {
      image = Image.network(
        widget.url,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => broken,
      );
    } else {
      image = FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, snap) {
          final data = snap.data;
          if (snap.hasError) return broken;
          if (data == null) return ColoredBox(color: c.sunken);
          return Image.memory(
            data,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => broken,
          );
        },
      );
    }
    return Semantics(
      image: true,
      label: widget.alt,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.md),
        child: SizedBox(
          width: 140,
          height: 100,
          child: ExcludeSemantics(child: image),
        ),
      ),
    );
  }
}
