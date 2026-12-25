import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/widgets/searchable_select.dart';
import '../admin_links.dart';
import '../billing/packages_data.dart' show assignmentDates, packageLimitText;
import '../kit/admin_countries.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'listing_reviews_data.dart';

const _queueIntro =
    'New listings and changes to public listings, oldest submission first. '
    'Nothing is public until you approve it; visitors keep seeing the '
    'approved version of a public listing while its changes wait.';

const _kindOptions = [
  SelectOption('NEW', 'New listings'),
  SelectOption('EDIT', 'Changes to public listings'),
];

/// What an administrator whose role does not review listings sees.
class _NotAReviewer extends StatelessWidget {
  const _NotAReviewer();

  @override
  Widget build(BuildContext context) => EmptyBlock(
    'Your role does not review listings',
    key: const Key('not-a-reviewer'),
    body:
        'Listings are reviewed by Moderators, Platform Administrators, Super '
        'Administrators and, for their own countries, Market Administrators.',
    actionLabel: 'Back to the overview',
    onAction: () => Navigator.of(context).maybePop(),
  );
}

/// New listings and changes to public listings waiting for a reviewer,
/// oldest first, with filters.
class AdminListingReviewsScreen extends StatefulWidget {
  const AdminListingReviewsScreen({super.key});

  @override
  State<AdminListingReviewsScreen> createState() =>
      _AdminListingReviewsScreenState();
}

class _AdminListingReviewsScreenState extends State<AdminListingReviewsScreen> {
  final _list = GlobalKey<PagedListState<ListingQueueItem>>();
  final _search = TextEditingController();
  String _status = reviewQueueStatuses.first;
  String? _kind;
  String? _country;
  String _q = '';
  String _draftStatus = reviewQueueStatuses.first;
  String? _draftKind;
  String? _draftCountry;
  int _formVersion = 0;
  bool _forbidden = false;
  List<Country> _countries = const [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _loadCountries();
  }

  Future<void> _loadCountries() async {
    final list = await adminCountries(adminApi(context));
    if (mounted) setState(() => _countries = list);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _filtered => _kind != null || _country != null || _q.isNotEmpty;

  void _apply() => setState(() {
    _status = _draftStatus;
    _kind = _draftKind;
    _country = _draftCountry;
    _q = _search.text.trim();
  });

  void _clear() => setState(() {
    _kind = _draftKind = null;
    _country = _draftCountry = null;
    _q = '';
    _search.clear();
    _draftStatus = _status;
    _formVersion++;
  });

  Future<Paged<ListingQueueItem>> _load(int page) async {
    try {
      return await ListingReviewsAdmin(adminApi(context)).queue(
        status: _status,
        kind: _kind,
        country: _country,
        q: _q,
        page: page,
      );
    } on ApiFailure catch (f) {
      if (f.status == 403 && mounted) setState(() => _forbidden = true);
      rethrow;
    }
  }

  Future<void> _open(ListingQueueItem item) async {
    await openAdminListingReview(context, item.id);
    await _list.currentState?.reload();
  }

  Widget _row(BuildContext context, ListingQueueItem item) {
    final kind = reviewKindBadge(item.reviewKind);
    final shown = item.shownStatus;
    final photos = [
      plural(item.photoCount, 'photo'),
      if (item.pendingPhotoCount > 0)
        '${item.pendingPhotoCount} waiting for review',
    ].join(', ');
    return AdminRow(
      key: Key('listing-review-${item.id}'),
      title: item.title.isEmpty ? 'Untitled listing' : item.title,
      onTap: () => _open(item),
      badges: [
        if (kind != null) ToneBadge(kind.$1, tone: kind.$2),
        ToneBadge(listingStatusText(shown), tone: listingStatusTone(shown)),
        if (item.countryName.isNotEmpty) ToneBadge(item.countryName),
      ],
      lines: [
        MetaText(
          item.submittedAt != null
              ? 'Submitted ${formatWhen(item.submittedAt)}'
              : 'Updated ${formatWhen(item.updatedAt)}',
        ),
        Text('Reference ${item.reference}'),
        Text(
          '${item.advertiser.name} '
          '(${item.advertiser.verified ? 'Verified' : 'Not verified'})',
        ),
        MetaText(photos),
      ],
    );
  }

  Widget _empty() {
    if (_filtered) {
      return EmptyBlock(
        'No listings match those filters',
        key: const Key('listing-queue-empty'),
        actionLabel: 'Clear filters',
        onAction: _clear,
      );
    }
    return EmptyBlock(
      _status == 'PENDING_REVIEW'
          ? 'No listings are waiting for review'
          : 'No listings are ${listingStatusText(_status).toLowerCase()}',
      key: const Key('listing-queue-empty'),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_forbidden) {
      return const AdminPageFrame(
        title: 'Listing reviews',
        children: [_NotAReviewer()],
      );
    }
    return AdminPageFrame(
      title: 'Listing reviews',
      onRefresh: () async => _list.currentState?.reload(),
      children: [
        const AdminIntro('Listing reviews', _queueIntro),
        KeyedSubtree(
          key: ValueKey('listing-filters-$_formVersion'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SearchableSelectField<String>(
                key: const Key('listing-status'),
                label: 'Status',
                value: _draftStatus,
                options: [
                  for (final s in reviewQueueStatuses)
                    SelectOption(s, listingStatusText(s)),
                ],
                onChanged: (v) => _draftStatus = v ?? _draftStatus,
              ),
              const SizedBox(height: Space.x3),
              SearchableSelectField<String>(
                key: const Key('listing-kind'),
                label: 'Kind of review',
                anyLabel: 'New listings and changes',
                value: _draftKind,
                options: _kindOptions,
                onChanged: (v) => _draftKind = v,
              ),
              const SizedBox(height: Space.x3),
              SearchableSelectField<String>(
                key: ValueKey('listing-country-${_countries.length}'),
                label: 'Country',
                anyLabel: 'Any country',
                value: _draftCountry,
                options: countryOptions(_countries),
                onChanged: (v) => _draftCountry = v,
              ),
              const SizedBox(height: Space.x3),
              TextField(
                key: const Key('listing-search'),
                controller: _search,
                maxLength: 100,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _apply(),
                decoration: const InputDecoration(
                  labelText: 'Search',
                  hintText: 'Title or reference',
                  counterText: '',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: Space.x3),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: const Key('listing-filter'),
                  onPressed: _apply,
                  child: const Text('Filter'),
                ),
              ),
              const SizedBox(height: Space.x4),
            ],
          ),
        ),
        PagedList<ListingQueueItem>(
          key: _list,
          filters: (_status, _kind, _country, _q),
          load: _load,
          itemBuilder: _row,
          loadingLabel: 'Loading listings',
          noun: ('listing', 'listings'),
          empty: _empty(),
        ),
      ],
    );
  }
}

/// One listing under review: what changes, how it will look, its history,
/// and the decision.
class AdminListingReviewScreen extends StatefulWidget {
  const AdminListingReviewScreen({super.key, required this.id});

  final String id;

  @override
  State<AdminListingReviewScreen> createState() =>
      _AdminListingReviewScreenState();
}

class _AdminListingReviewScreenState extends State<AdminListingReviewScreen> {
  AdminListing? _listing;
  ListingLabels _labels = const ListingLabels();
  Object? _error;
  Outcome? _outcome;
  bool _started = false;

  ListingReviewsAdmin get _repo => ListingReviewsAdmin(adminApi(context));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
    _loadLabels();
  }

  Future<void> _loadLabels() async {
    final labels = await _repo.labels();
    if (mounted) setState(() => _labels = labels);
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final listing = await _repo.get(widget.id);
      if (mounted) setState(() => _listing = listing);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _listing = null;
        });
      }
    }
  }

  Future<void> _decide(String decision) async {
    final l = _listing!;
    final edit = l.isEdit;
    final warning = l.quotaWarning;
    switch (decision) {
      case 'approve':
        await showReasonDialog(
          context,
          title: 'Approve this listing?',
          confirmLabel: 'Yes, approve it',
          busyLabel: 'Approving…',
          body: edit
              ? 'The changes and new photos become public at once. The '
                    'listing keeps its publication dates. The advertiser is '
                    'emailed.'
              : 'The listing is published for 90 days from now and every '
                    'photo becomes public. The advertiser is emailed.',
          extra: warning == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: Space.x3),
                  child: Notice(warning, tone: Tone.warning),
                ),
          onConfirm: (_) => _send(decision, ''),
        );
      default:
        final reject = decision == 'reject';
        await showReasonDialog(
          context,
          title: reject
              ? 'Reject this listing?'
              : 'Ask the advertiser for changes',
          confirmLabel: reject ? 'Yes, reject it' : 'Send the request',
          busyLabel: reject ? 'Rejecting…' : 'Sending…',
          danger: true,
          body: !reject
              ? 'Say what needs to change. The advertiser sees this on the '
                    'listing and it is emailed to them.'
              : edit
              ? 'The changes and their new photos are dropped. The approved '
                    'version stays public. The advertiser sees your reason '
                    'and it is emailed to them.'
              : 'A rejected listing cannot be changed or published again; '
                    'the advertiser can only delete it. They see your reason '
                    'and it is emailed to them.',
          reasonLabel: 'Reason',
          reasonHint: 'Plain text, up to 1000 characters.',
          reasonMin: 1,
          reasonMax: 1 << 30,
          emptyReason:
              'Write the reason. The advertiser sees it and it is emailed to '
              'them.',
          onConfirm: (input) => _send(decision, input.reason),
        );
    }
  }

  Future<DialogProblem?> _send(String decision, String reason) async {
    final l = _listing!;
    final length = reason.runes.length;
    if (decision != 'approve' && length > 1000) {
      return DialogProblem(
        'Keep the reason to 1000 characters or fewer (it has $length).',
        field: 'reason',
      );
    }
    try {
      final updated = await switch (decision) {
        'approve' => _repo.approve(l.id),
        'request_changes' => _repo.requestChanges(l.id, reason),
        _ => _repo.reject(l.id, reason),
      };
      if (!mounted) return null;
      setState(() {
        _listing = updated;
        _outcome = done(switch (decision) {
          'approve' => 'Approved.',
          'request_changes' =>
            'Changes were requested. The advertiser has been emailed the '
                'reason.',
          _ => 'Rejected. The advertiser has been emailed the reason.',
        });
      });
      return null;
    } on ApiFailure catch (f) {
      if (f.code == 'LISTING_QUOTA_REACHED') {
        setState(
          () => _outcome = failed(
            quotaReachedReviewerMessage(
              f.details,
              advertiser: l.advertiserName,
            ),
          ),
        );
        unawaited(_load());
        return null;
      }
      if (f.code == 'LISTING_PACKAGE_REQUIRED') {
        setState(
          () => _outcome = failed(
            packageRequiredReviewerMessage(
              f.details,
              advertiser: l.advertiserName,
            ),
          ),
        );
        unawaited(_load());
        return null;
      }
      if (f.status == 409) {
        setState(
          () => _outcome = warned(
            '${f.message} The listing has been loaded again.',
          ),
        );
        unawaited(_load());
        return null;
      }
      if (f.code == 'SELF_REVIEW_FORBIDDEN') {
        return const DialogProblem(
          "You can't review a listing from your own organisation. Another "
          'reviewer must decide it.',
        );
      }
      final field = f.fields['reason'];
      if (field != null) return DialogProblem(field, field: 'reason');
      return DialogProblem(f.message);
    }
  }

  List<Widget> _body(BuildContext context, AdminListing l) {
    final text = Theme.of(context).textTheme;
    final kind = reviewKindBadge(l.reviewKind);
    final (statusText, statusTone) = l.badge;
    final outcome = _outcome;
    return [
      if (outcome != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Notice(
            outcome.message,
            key: const Key('listing-outcome'),
            tone: outcome.tone,
            detail: outcome.detail,
          ),
        ),
      Wrap(
        spacing: Space.x1,
        runSpacing: Space.x1,
        children: [
          if (kind != null) ToneBadge(kind.$1, tone: kind.$2),
          ToneBadge(statusText, tone: statusTone),
        ],
      ),
      const SizedBox(height: Space.x2),
      MetaText('Reference ${l.reference}'),
      const SizedBox(height: Space.x1),
      Semantics(
        header: true,
        child: Text(
          l.content.title.isEmpty ? 'Untitled listing' : l.content.title,
          style: text.headlineSmall,
        ),
      ),
      const SizedBox(height: Space.x1),
      Text(
        '${l.advertiserName} '
        '(${l.advertiserVerified ? 'Verified' : 'Not verified'})'
        '${l.submittedAt == null ? '' : ' · Submitted ${formatWhen(l.submittedAt)}'}',
      ),
      const SizedBox(height: Space.x4),
      if (l.flags.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Notice(
            'Worth a closer look',
            key: const Key('listing-flags'),
            tone: Tone.warning,
            detail: [for (final f in l.flags) '• ${f.line}'].join('\n'),
          ),
        ),
      if (l.isEdit) _changes(context, l),
      _preview(context, l),
      _decision(context, l),
      if (l.timeline.isNotEmpty) _history(l),
    ];
  }

  Widget _decision(BuildContext context, AdminListing l) {
    final c = context.colors;
    final usage = l.packageUsage;
    final warning = l.quotaWarning;
    final org = l.organisationId;
    return AdminSection(
      key: const Key('listing-decision'),
      title: 'Decision',
      children: [
        if (!l.ready) ...[
          const Text('Not complete:'),
          for (final m in l.missing)
            Padding(
              padding: const EdgeInsets.only(left: Space.x2, top: Space.x1),
              child: Text('• $m'),
            ),
          const SizedBox(height: Space.x3),
        ],
        if (usage != null) ...[
          Semantics(
            header: true,
            child: Text(
              "The advertiser's package",
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const SizedBox(height: Space.x2),
          _UsageMeter(usage: usage),
          if (l.ownerType == 'organisation' && org != null)
            LinkText(
              'Their package and history',
              key: const Key('listing-package'),
              onTap: () =>
                  openAdminAccountPackage(context, id: org, organisation: true),
            ),
          const SizedBox(height: Space.x3),
        ],
        if (warning != null && l.decisions.contains('approve')) ...[
          Container(
            key: const Key('listing-quota-warning'),
            padding: const EdgeInsets.all(Space.x3),
            decoration: BoxDecoration(
              color: c.warningSoft,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Package full',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: c.warning,
                  ),
                ),
                const SizedBox(height: Space.x1),
                Text(warning),
              ],
            ),
          ),
          const SizedBox(height: Space.x3),
        ],
        if (l.decisions.isEmpty)
          const Text('Nothing is waiting for a decision on this listing.')
        else
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              if (l.decisions.contains('approve'))
                FilledButton.icon(
                  key: const Key('decide-approve'),
                  icon: const Icon(Icons.check),
                  label: const Text('Approve'),
                  onPressed: () => _decide('approve'),
                ),
              if (l.decisions.contains('request_changes'))
                OutlinedButton(
                  key: const Key('decide-request_changes'),
                  onPressed: () => _decide('request_changes'),
                  child: const Text('Request changes'),
                ),
              if (l.decisions.contains('reject'))
                DangerButton(
                  key: const Key('decide-reject'),
                  label: 'Reject',
                  onPressed: () => _decide('reject'),
                ),
            ],
          ),
      ],
    );
  }

  Widget _changes(BuildContext context, AdminListing l) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final live = l.live;
    final video = l.changes.any((ch) => isVideoField(ch.field));
    final place = l.changes.any((ch) => isLocationField(ch.field));
    final waiting = [
      for (final p in l.photos)
        if (p.waiting) p,
    ];
    Widget sub(String title) => Padding(
      padding: const EdgeInsets.only(top: Space.x3, bottom: Space.x2),
      child: Semantics(
        header: true,
        child: Text(title, style: text.titleSmall),
      ),
    );
    return AdminSection(
      key: const Key('listing-changes'),
      title: 'What changes',
      children: [
        const Text('Visitors see the column “Public now” until you approve.'),
        const SizedBox(height: Space.x3),
        if (l.changes.isEmpty)
          const Text('No field changes. Only the photos changed.')
        else
          for (final ch in l.changes)
            Container(
              key: Key('change-${ch.field}'),
              margin: const EdgeInsets.only(bottom: Space.x2),
              padding: const EdgeInsets.all(Space.x3),
              decoration: BoxDecoration(
                color: c.sunken,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    listingFieldLabels[ch.field] ?? ch.field,
                    style: text.titleSmall,
                  ),
                  const SizedBox(height: Space.x2),
                  LabelValue(
                    'Public now',
                    describeValue(
                      ch.field,
                      ch.before,
                      _labels,
                      period: live?.pricePeriod,
                    ),
                  ),
                  LabelValue(
                    'Proposed',
                    describeValue(
                      ch.field,
                      ch.after,
                      _labels,
                      period: l.content.pricePeriod,
                    ),
                  ),
                ],
              ),
            ),
        if (video) ...[
          sub('Video tour'),
          _VideoBlock(
            label: 'Public now',
            id: live?.youtubeVideoId,
            start: live?.youtubeStartSeconds,
          ),
          const SizedBox(height: Space.x3),
          _VideoBlock(
            label: 'Proposed',
            id: l.content.youtubeVideoId,
            start: l.content.youtubeStartSeconds,
          ),
        ],
        if (place) ...[
          sub('Location on the map'),
          _LocationBlock(label: 'Public now', content: live),
          const SizedBox(height: Space.x3),
          _LocationBlock(label: 'Proposed', content: l.content),
        ],
        const SizedBox(height: Space.x3),
        Text(
          '${plural(l.photosAdded, 'new photo')} · '
          '${plural(l.altsChanged, 'photo description')} changed',
        ),
        for (final p in waiting)
          Padding(
            padding: const EdgeInsets.only(top: Space.x1),
            child: Text(
              p.alt.isEmpty ? 'Not described' : p.alt,
              key: Key('waiting-photo-${p.id}'),
              style: p.alt.isEmpty ? TextStyle(color: c.danger) : null,
            ),
          ),
      ],
    );
  }

  String? _photoUrl(AdminListing l, ManagedPhoto? p) {
    if (p == null || !l.isPublic || p.waiting) return null;
    final url = p.largeUrl ?? p.url;
    if (url.startsWith('https://') || url.startsWith('http://')) return url;
    if (url.startsWith('/assets/')) return '${AppConfig.webBaseUrl}$url';
    if (url.startsWith('/')) return '${AppConfig.apiBaseUrl}$url';
    return null;
  }

  Widget _preview(BuildContext context, AdminListing l) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final content = l.content;
    final lab = _labels;
    final cover = l.photos.isEmpty ? null : l.photos.first;
    final coverUrl = _photoUrl(l, cover);
    final place = <String>[];
    for (final part in [
      content.suburb == null
          ? null
          : ListingLabels.label(lab.suburbs, content.suburb),
      content.city == null
          ? content.cityName
          : ListingLabels.label(lab.cities, content.city),
      content.regionName,
      content.country == null
          ? null
          : ListingLabels.label(lab.countries, content.country),
    ]) {
      final t = part?.trim() ?? '';
      if (t.isEmpty) continue;
      if (place.isNotEmpty && place.last.toLowerCase() == t.toLowerCase()) {
        continue;
      }
      place.add(t);
    }
    final stay = content.isShortStay;
    final facts = [
      if (stay && content.maxGuests != null) 'Sleeps ${content.maxGuests}',
      if (content.bedrooms != null) '${content.bedrooms} bedrooms',
      if (content.bathrooms != null) '${content.bathrooms} bathrooms',
      if (content.floorArea != null) '${formatArea(content.floorArea!)} floor',
      if (content.landArea != null) '${formatArea(content.landArea!)} land',
      if (stay && content.minNights != null)
        '${describeValue('min_nights', content.minNights, lab)} minimum',
    ];
    final lat = content.latitude;
    final lng = content.longitude;
    Widget sub(String title) => Padding(
      padding: const EdgeInsets.only(top: Space.x4, bottom: Space.x2),
      child: Semantics(
        header: true,
        child: Text(title, style: text.titleSmall),
      ),
    );
    return AdminSection(
      key: const Key('listing-preview'),
      title: l.isEdit ? 'How it will look after approval' : 'How it will look',
      children: [
        if (cover == null)
          Container(
            padding: const EdgeInsets.all(Space.x6),
            decoration: BoxDecoration(
              color: c.sunken,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            alignment: Alignment.center,
            child: Text('No photo yet', style: TextStyle(color: c.subtle)),
          )
        else if (coverUrl != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(Radii.md),
            child: Image.network(
              coverUrl,
              key: const Key('listing-cover'),
              semanticLabel: cover.alt.isEmpty ? null : cover.alt,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const Text('The photo could not be shown.'),
            ),
          ),
        const SizedBox(height: Space.x3),
        Wrap(
          spacing: Space.x1,
          runSpacing: Space.x1,
          children: [
            if (content.deal != null)
              ToneBadge(
                ListingLabels.label(lab.deals, content.deal),
                tone: Tone.primary,
              ),
            if (content.category != null)
              ToneBadge(ListingLabels.label(lab.categories, content.category)),
            if (content.propertyType != null)
              ToneBadge(
                ListingLabels.label(lab.propertyTypes, content.propertyType),
              ),
          ],
        ),
        const SizedBox(height: Space.x2),
        Text(
          describeValue(
            'price',
            content.price,
            lab,
            period: content.pricePeriod,
          ),
          key: const Key('listing-price'),
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          content.title.isEmpty ? 'Untitled listing' : content.title,
          style: text.titleLarge,
        ),
        if (place.isNotEmpty) MetaText(place.join(', ')),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: Space.x2),
          Text(
            facts.join(' · '),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: Space.x2),
        MetaText(
          lat != null && lng != null
              ? 'On the map at ${lat.toStringAsFixed(6)}, '
                    '${lng.toStringAsFixed(6)}, shown as: '
                    '${locationPrecisionText(content.locationPrecision).toLowerCase()}.'
              : 'Not on the map.',
        ),
        if (content.summary.isNotEmpty) ...[
          const SizedBox(height: Space.x3),
          Text(
            content.summary,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: Space.x3),
        Text(
          content.description.isEmpty
              ? 'No description yet.'
              : content.description,
        ),
        if (content.features.isNotEmpty) ...[
          sub('Features'),
          Wrap(
            spacing: Space.x1,
            runSpacing: Space.x1,
            children: [
              for (final f in content.features)
                ToneBadge(ListingLabels.label(lab.features, f)),
            ],
          ),
        ],
        if (isYouTubeId(content.youtubeVideoId)) ...[
          sub('Video tour'),
          _VideoBlock(
            label: 'Shown as a poster; visitors press play',
            id: content.youtubeVideoId,
            start: content.youtubeStartSeconds,
          ),
        ],
        if (l.photos.isNotEmpty) ...[
          sub('Photo descriptions'),
          for (final (i, p) in l.photos.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x1),
              child: Wrap(
                key: Key('photo-${p.id}'),
                spacing: Space.x2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${i + 1}. '),
                        TextSpan(
                          text: p.alt.isEmpty ? 'Not described' : p.alt,
                          style: p.alt.isEmpty
                              ? TextStyle(color: c.danger)
                              : null,
                        ),
                      ],
                    ),
                  ),
                  if (p.waiting)
                    const ToneBadge('Waiting for review', tone: Tone.info),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _history(AdminListing l) => AdminSection(
    key: const Key('listing-history'),
    title: 'History',
    children: [
      for (final t in l.timeline)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  timelineText(t.action, t.reviewKind),
                  if (t.toStatus != null) listingStatusText(t.toStatus!),
                ].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              MetaText('${t.actorText} · ${formatWhen(t.at)}'),
              if (t.reason != null) Text(t.reason!),
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final listing = _listing;
    final error = _error;
    List<Widget> children;
    if (listing != null) {
      children = _body(context, listing);
    } else if (error is ApiFailure && error.status == 403) {
      children = const [_NotAReviewer()];
    } else if (error is ApiFailure && error.status == 404) {
      children = [
        EmptyBlock(
          'We could not find that listing',
          key: const Key('listing-not-found'),
          body:
              'It may have been deleted, or it is in a country you do not '
              'review.',
          actionLabel: 'Back to listing reviews',
          onAction: () => Navigator.of(context).maybePop(),
        ),
      ];
    } else if (error != null) {
      children = [LoadError(error, onRetry: _load)];
    } else {
      children = const [LoadingBlock('Loading the listing')];
    }
    return AdminPageFrame(
      title: 'Listing review',
      onRefresh: listing == null ? null : _load,
      children: children,
    );
  }
}

/// The advertiser's package in the listing's country: how much is used.
class _UsageMeter extends StatelessWidget {
  const _UsageMeter({required this.usage});

  final MarketUsage usage;

  @override
  Widget build(BuildContext context) {
    final u = usage;
    final c = context.colors;
    final name = u.package?.name;
    final limit = u.limit;
    final color = switch (u.state) {
      'over' || 'full' => c.danger,
      'near' => c.warning,
      _ => c.success,
    };
    final (badge, tone) = switch (u.basis) {
      'ASSIGNED' => ('Assigned', Tone.primary),
      'DEFAULT' => ('The standard package in this country', Tone.neutral),
      _ => ('No package', Tone.neutral),
    };
    final assignment = u.assignment;
    final scheduled = u.scheduled;
    final left = limit == null
        ? ''
        : u.used > limit
        ? '${u.used - limit} over the limit'
        : (u.used == limit ? 'None left' : '${limit - u.used} left');
    return Column(
      key: const Key('listing-usage'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${u.market.name} · '
          '${name == null ? 'No package' : '$name package'}',
        ),
        const SizedBox(height: Space.x1),
        Align(
          alignment: Alignment.centerLeft,
          child: ToneBadge(badge, tone: tone),
        ),
        const SizedBox(height: Space.x2),
        if (!u.limited || limit == null)
          Text(
            u.package?.unlimited ?? false
                ? '${plural(u.used, 'active listing')}. The $name package '
                      'has no listing limit.'
                : '${plural(u.used, 'active listing')}. No listing limit '
                      'applies in this country.',
          )
        else ...[
          Semantics(
            label: '${u.used} of $limit used',
            child: LinearProgressIndicator(
              value: limit == 0 ? 1 : (u.used / limit).clamp(0, 1),
              color: color,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: Space.x2),
          Text(
            '${u.used} of $limit active '
            '${limit == 1 ? 'listing' : 'listings'} used · $left',
          ),
          if (u.message.isNotEmpty) ...[
            const SizedBox(height: Space.x1),
            MetaText(u.message),
          ],
        ],
        if (assignment != null) ...[
          const SizedBox(height: Space.x1),
          MetaText(assignmentDates(assignment.startsOn, assignment.endsOn)),
        ],
        if (scheduled != null)
          MetaText(
            'From ${formatUtcDay(scheduled.startsOn)}: '
            '${scheduled.package?.name ?? ''} '
            '(${packageLimitText(scheduled.package?.listingLimit ?? 0, unlimited: scheduled.package?.unlimited ?? false)}).',
          ),
      ],
    );
  }
}

/// A video tour for the reviewer: its poster, id and start, and a link to
/// watch it on YouTube. Nothing plays here.
class _VideoBlock extends StatelessWidget {
  const _VideoBlock({required this.label, this.id, this.start});

  final String label;
  final String? id;
  final num? start;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final video = id;
    final labelText = Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c.muted),
    );
    if (video == null || !isYouTubeId(video)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [labelText, const Text('No video')],
      );
    }
    final seconds = start;
    final starts = startText(seconds) ?? 'From the start';
    final watch = Uri.parse(
      'https://www.youtube.com/watch?v=$video'
      '${seconds != null && seconds > 0 ? '&t=${seconds.floor()}s' : ''}',
    );
    return Column(
      key: Key('video-$label'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        labelText,
        const SizedBox(height: Space.x1),
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.md),
          child: Image.network(
            'https://i.ytimg.com/vi/$video/hqdefault.jpg',
            semanticLabel: 'Poster of the video $video',
            errorBuilder: (_, _, _) => Container(
              padding: const EdgeInsets.all(Space.x4),
              color: c.sunken,
              child: Text(
                'The poster could not be shown. The video may be private, '
                'removed or not embeddable.',
                style: TextStyle(color: c.muted),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.x1),
        MetaText('Video $video · $starts'),
        LinkText(
          'Watch on YouTube',
          key: Key('watch-$label'),
          onTap: () => AppScope.of(context).openLink(watch),
        ),
      ],
    );
  }
}

/// Where a listing is on the map, with a link to check it.
class _LocationBlock extends StatelessWidget {
  const _LocationBlock({required this.label, this.content});

  final String label;
  final ListingContent? content;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lat = content?.latitude;
    final lng = content?.longitude;
    final precision = content?.locationPrecision ?? 'EXACT';
    final decimals = precision == 'APPROXIMATE' ? 2 : 6;
    return Column(
      key: Key('location-$label'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: c.muted),
        ),
        if (lat == null || lng == null)
          const Text('Not on the map')
        else ...[
          Text(
            '${lat.toStringAsFixed(decimals)}, '
            '${lng.toStringAsFixed(decimals)}',
          ),
          MetaText(locationPrecisionText(precision)),
          LinkText(
            'Check it on OpenStreetMap',
            key: Key('osm-$label'),
            onTap: () {
              final a = lat.toStringAsFixed(6);
              final b = lng.toStringAsFixed(6);
              AppScope.of(context).openLink(
                Uri.parse(
                  'https://www.openstreetmap.org/?mlat=$a&mlon=$b'
                  '#map=16/$a/$b',
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
