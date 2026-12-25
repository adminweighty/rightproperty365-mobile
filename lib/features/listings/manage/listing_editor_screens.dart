import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/badge.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/searchable_select.dart';
import '../../workspace/workspace.dart';
import 'listing_editor.dart';

const _ownerValue = '__owner__';

String _plain(ApiFailure failure) => failure.isNetwork
    ? 'We could not reach the service. Check your connection and try again.'
    : failure.message;

/// Starts a listing: who it is for, the country and a title. The draft is
/// then filled in on the editor.
class NewListingScreen extends StatefulWidget {
  const NewListingScreen({super.key});

  @override
  State<NewListingScreen> createState() => _NewListingScreenState();
}

class _NewListingScreenState extends State<NewListingScreen> {
  Future<({Workspace workspace, EditorOptions options})>? _load;
  final _title = TextEditingController();
  String? _owner;
  String? _country;
  bool _sending = false;
  Map<String, String> _errors = const {};
  String? _failure;

  Future<({Workspace workspace, EditorOptions options})> _read() async {
    final services = AppScope.of(context);
    final options = services.listingEditor.options();
    final workspace = await services.workspace.load();
    final choices = _choices(workspace);
    if (choices.length == 1) {
      _owner = choices.first.value;
      _country ??= _marketOf(workspace, _owner);
    }
    return (workspace: workspace, options: await options);
  }

  static List<SelectOption<String>> _choices(Workspace w) => [
    for (final o in w.organisations)
      if (o.canManageListings) SelectOption(o.id, '${o.name} (${o.roleLabel})'),
    if (w.directOwner)
      const SelectOption(_ownerValue, 'Yourself, as the owner of the property'),
  ];

  static String? _marketOf(Workspace w, String? owner) {
    for (final o in w.organisations) {
      if (o.id == owner && o.marketCode.isNotEmpty) return o.marketCode;
    }
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create(int choices) async {
    final found = <String, String>{
      if (choices > 1 && _owner == null)
        'owner': 'Choose who the listing is for.',
      if (_country == null) 'country': 'Choose the country the property is in.',
      if (_title.text.trim().length > maxListingTitle)
        'title': 'Keep the title to $maxListingTitle characters or fewer.',
    };
    setState(() {
      _errors = found;
      _failure = null;
    });
    if (found.isNotEmpty) return;
    setState(() => _sending = true);
    final router = GoRouter.of(context);
    try {
      final listing = await AppScope.of(context).listingEditor.create(
        country: _country!,
        title: _title.text,
        organisationId: choices > 1 && _owner != _ownerValue ? _owner : null,
        asDirectOwner: choices > 1 && _owner == _ownerValue,
      );
      if (!mounted) return;
      router.pushReplacement(Routes.editListing(listing.id));
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _errors = {
          for (final e in failure.fields.entries)
            switch (e.key) {
              'organisation_id' || 'as_direct_owner' => 'owner',
              final k => k,
            }: e.value,
        };
        _failure = failure.fields.isEmpty ? _plain(failure) : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Add a listing')),
      body: AsyncView<({Workspace workspace, EditorOptions options})>(
        future: _load!,
        onRetry: () => setState(() {
          _load = _read();
        }),
        builder: (context, loaded) {
          final choices = _choices(loaded.workspace);
          if (choices.isEmpty) {
            return const MessageView(
              key: Key('new-listing-not-allowed'),
              icon: Icons.home_work_outlined,
              title: 'You cannot add listings yet',
              body:
                  'Listings are added by verified agencies and other property '
                  'businesses, and by approved Landlords and Property Sellers '
                  '(Vendors). If your application is still being reviewed, '
                  'you can add listings once it is approved.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              Text(
                'Start with the basics. You add the details and photos next, '
                'then send the listing for review.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: Space.x4),
              if (choices.length > 1) ...[
                SearchableSelectField<String>(
                  key: const Key('new-listing-owner'),
                  label: 'Who the listing is for',
                  options: choices,
                  value: _owner,
                  onChanged: (v) => setState(() {
                    _owner = v;
                    _country ??= _marketOf(loaded.workspace, v);
                  }),
                ),
                _FieldError(_errors['owner']),
                const SizedBox(height: Space.x3),
              ],
              SearchableSelectField<String>(
                key: ValueKey('new-listing-country-$_country'),
                label: 'Country',
                options: [
                  for (final c in loaded.options.countries)
                    SelectOption(c.code, c.name, keywords: c.code),
                ],
                value: _country,
                onChanged: (v) => setState(() => _country = v),
              ),
              _FieldError(_errors['country']),
              const SizedBox(height: Space.x3),
              TextField(
                key: const Key('new-listing-title'),
                controller: _title,
                maxLength: maxListingTitle,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Title (you can add it later)',
                  errorText: _errors['title'],
                ),
              ),
              if (_failure != null) ...[
                const SizedBox(height: Space.x2),
                _Problem(_failure!, key: const Key('new-listing-failure')),
              ],
              const SizedBox(height: Space.x4),
              FilledButton(
                key: const Key('new-listing-create'),
                onPressed: _sending ? null : () => _create(choices.length),
                child: Text(_sending ? 'Creating…' : 'Create the draft'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);

  final String? message;

  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: Space.x1, left: Space.x3),
          child: Semantics(
            liveRegion: true,
            child: Text(
              message!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ),
        );
}

class _Problem extends StatelessWidget {
  const _Problem(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(Space.x3),
      decoration: BoxDecoration(
        color: context.colors.dangerSoft,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
    ),
  );
}

/// The listing form: the details, the photos, what is still missing and
/// "Send for review".
class ListingEditorScreen extends StatefulWidget {
  const ListingEditorScreen({super.key, required this.id});

  final String id;

  @override
  State<ListingEditorScreen> createState() => _ListingEditorScreenState();
}

class _ListingEditorScreenState extends State<ListingEditorScreen> {
  Future<void>? _load;
  late EditorOptions _options;
  late EditableListing _listing;

  final _text = {
    for (final key in const [
      'title',
      'summary',
      'description',
      'price',
      'city_name',
      'region_name',
      'bedrooms',
      'bathrooms',
      'floor_area',
      'land_area',
      'max_guests',
      'min_nights',
      'youtube_url',
      'latitude',
      'longitude',
    ])
      key: TextEditingController(),
  };
  String? _deal;
  String? _category;
  String? _type;
  String? _currency;
  String? _country;
  String? _city;
  String? _suburb;
  List<String> _features = const [];
  bool _approximate = false;

  /// Bumped when a picker's value is changed by the form, so it redraws.
  int _picks = 0;

  bool _busy = false;
  String? _photoBusy;
  Map<String, String> _errors = const {};
  ({String message, bool ok})? _note;

  ListingEditorRepository get _repo => AppScope.of(context).listingEditor;

  Future<void> _read() async {
    final options = _repo.options();
    final listing = await _repo.load(widget.id);
    _options = await options;
    _fill(listing);
  }

  void _fill(EditableListing listing) {
    _listing = listing;
    final c = listing.content;
    String n(int? v) => v == null ? '' : '$v';
    final values = {
      'title': c.title,
      'summary': c.summary,
      'description': c.description,
      'price': c.priceAmount,
      'city_name': c.cityName,
      'region_name': c.regionName,
      'bedrooms': n(c.bedrooms),
      'bathrooms': n(c.bathrooms),
      'floor_area': n(c.floorArea),
      'land_area': n(c.landArea),
      'max_guests': n(c.maxGuests),
      'min_nights': n(c.minNights),
      'youtube_url': c.youtubeUrl,
      'latitude': c.latitude == null ? '' : '${c.latitude}',
      'longitude': c.longitude == null ? '' : '${c.longitude}',
    };
    for (final e in values.entries) {
      _text[e.key]!.text = e.value;
    }
    _deal = c.deal;
    _category = c.category;
    _type = c.propertyType;
    _currency = c.currency;
    _country = c.country;
    _city = c.city;
    _suburb = c.suburb;
    _features = [...c.features];
    _approximate = c.approximate;
    _picks++;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _shortStay => _category == shortStayCategory;

  /// The form as content, with what cannot be read as a number named in
  /// [problems].
  ListingContent _current(Map<String, String> problems) {
    String t(String key) => _text[key]!.text;
    int? whole(String key, String label) {
      final raw = t(key).trim();
      if (raw.isEmpty) return null;
      final value = int.tryParse(raw);
      if (value == null || value < 0) {
        problems[key] = 'Type $label as a whole number.';
      }
      return value;
    }

    double? degrees(String key) {
      final raw = t(key).trim().replaceAll(',', '.');
      if (raw.isEmpty) return null;
      final value = double.tryParse(raw);
      if (value == null) problems['latitude'] = 'Type the pin as two numbers.';
      return value == null ? null : double.parse(value.toStringAsFixed(6));
    }

    final hasCities = _options.citiesOf(_country).isNotEmpty;
    return ListingContent(
      title: t('title'),
      summary: t('summary'),
      description: t('description'),
      deal: _deal,
      category: _category,
      propertyType: _type,
      priceAmount: t('price'),
      currency: _currency,
      pricePeriod: switch (_deal) {
        'rent' => _shortStay ? 'night' : 'month',
        _ => null,
      },
      country: _country,
      city: hasCities ? _city : null,
      suburb: hasCities ? _suburb : null,
      cityName: hasCities ? '' : t('city_name'),
      regionName: hasCities ? '' : t('region_name'),
      bedrooms: whole('bedrooms', 'the bedrooms'),
      bathrooms: whole('bathrooms', 'the bathrooms'),
      floorArea: whole('floor_area', 'the floor area'),
      landArea: whole('land_area', 'the land area'),
      features: _features,
      maxGuests: _shortStay ? whole('max_guests', 'the guests') : null,
      minNights: _shortStay ? whole('min_nights', 'the nights') : null,
      youtubeUrl: t('youtube_url'),
      latitude: degrees('latitude'),
      longitude: degrees('longitude'),
      approximate: _approximate,
    );
  }

  /// Saves what changed. True when the listing on the server now matches
  /// the form.
  Future<bool> _save({bool quiet = false}) async {
    final problems = <String, String>{};
    final content = _current(problems);
    problems.addAll(contentProblems(content));
    if (problems.isNotEmpty) {
      setState(() {
        _errors = problems;
        _note = (
          message: 'Check the fields marked below, then save again.',
          ok: false,
        );
      });
      return false;
    }
    final changes = content.changesFrom(_listing.content);
    if (changes.isEmpty) {
      if (!quiet) {
        setState(() {
          _errors = const {};
          _note = (
            message: 'Nothing has changed since the last save.',
            ok: true,
          );
        });
      }
      return true;
    }
    setState(() {
      _busy = true;
      _errors = const {};
      _note = null;
    });
    try {
      final saved = await _repo.save(widget.id, changes);
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _fill(saved);
        _note = quiet ? null : (message: 'Saved.', ok: true);
      });
      return true;
    } on ApiFailure catch (failure) {
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _errors = failure.fields;
        _note = (
          message: failure.fields.isEmpty
              ? _plain(failure)
              : 'Check the fields marked below, then save again.',
          ok: false,
        );
      });
      return false;
    }
  }

  Future<void> _submit() async {
    if (!await _save(quiet: true) || !mounted) return;
    setState(() => _busy = true);
    try {
      final sent = await _repo.submit(widget.id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _fill(sent);
        _note = (
          message: sent.status == 'PUBLISHED' && sent.changesLabel == null
              ? 'Your listing is published.'
              : 'Sent for review. We will tell you when it has been checked.',
          ok: true,
        );
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (
          message: failure.fields.isEmpty
              ? _plain(failure)
              : 'Still missing: ${failure.fields.values.join(' ')}',
          ok: false,
        );
      });
    }
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this draft?'),
        content: const Text(
          'The draft and its photos are deleted. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('listing-delete-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final router = GoRouter.of(context);
    setState(() => _busy = true);
    try {
      await _repo.delete(widget.id);
      if (!mounted) return;
      router.go(Routes.myListings);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  // ---- Photos ---------------------------------------------------------------

  Future<void> _photo(
    String busy,
    Future<EditableListing> Function() action,
    String done,
  ) async {
    setState(() {
      _photoBusy = busy;
      _note = null;
    });
    try {
      final listing = await action();
      if (!mounted) return;
      setState(() {
        _photoBusy = null;
        // Only the photos and what is missing: the form keeps what was typed.
        _listing = EditableListing(
          id: listing.id,
          reference: listing.reference,
          status: listing.status,
          statusLabel: listing.statusLabel,
          public: listing.public,
          content: _listing.content,
          photos: listing.photos,
          photoLimit: listing.photoLimit,
          ready: listing.ready,
          missing: listing.missing,
          canEdit: listing.canEdit,
          actions: listing.actions,
          reviewReason: listing.reviewReason,
          changesLabel: listing.changesLabel,
          quotaWarning: listing.quotaWarning,
        );
        _note = (message: done, ok: true);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _photoBusy = null;
        _note = (message: _plain(failure), ok: false);
      });
    }
  }

  Future<void> _addPhoto({required bool camera}) async {
    final file = await AppScope.of(
      context,
    ).pickApplicationFile(camera: camera, accept: const ['jpg', 'png', 'webp']);
    if (file == null || !mounted) return;
    await _photo(
      'add',
      () => _repo.addPhoto(widget.id, file),
      'Photo added. Say what it shows, so everyone can follow.',
    );
  }

  Future<void> _describe(ManagedPhoto photo) async {
    final controller = TextEditingController(text: photo.alt);
    final alt = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('What the photo shows'),
        content: TextField(
          key: const Key('photo-alt-field'),
          controller: controller,
          maxLength: 250,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Description',
            helperText: 'For example "Kitchen with granite counters".',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('photo-alt-save'),
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (alt == null || !mounted) return;
    await _photo(
      photo.id,
      () => _repo.describePhoto(widget.id, photo.id, alt),
      'Description saved.',
    );
  }

  Future<void> _removePhoto(ManagedPhoto photo) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this photo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('photo-remove-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _photo(
      photo.id,
      () => _repo.deletePhoto(widget.id, photo.id),
      'Photo removed.',
    );
  }

  Future<void> _makeCover(ManagedPhoto photo) => _photo(
    photo.id,
    () => _repo.orderPhotos(widget.id, [
      photo.id,
      for (final p in _listing.photos)
        if (p.id != photo.id) p.id,
    ]),
    'That photo is now the cover.',
  );

  // ---- Features and the pin -------------------------------------------------

  Future<void> _pickFeatures() async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) =>
          _FeatureSheet(options: _options.features, selected: _features),
    );
    if (picked != null && mounted) setState(() => _features = picked);
  }

  Future<void> _useMyPosition() async {
    final located = await AppScope.of(context).locate();
    if (!mounted) return;
    setState(() {
      if (located.latitude == null) {
        _errors = {
          ..._errors,
          'latitude': located.problem ?? 'We could not find where you are.',
        };
      } else {
        _text['latitude']!.text = located.latitude!.toStringAsFixed(6);
        _text['longitude']!.text = located.longitude!.toStringAsFixed(6);
        _errors = {..._errors}..remove('latitude');
      }
    });
  }

  // ---- The form -------------------------------------------------------------

  Widget _field(
    String key,
    String label, {
    int lines = 1,
    int? maxLength,
    String? helper,
    TextInputType? keyboard,
    bool digits = false,
    bool enabled = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: TextField(
      key: Key('listing-$key'),
      controller: _text[key],
      enabled: enabled,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 6,
      maxLength: maxLength,
      keyboardType: digits ? TextInputType.number : keyboard,
      inputFormatters: digits ? [FilteringTextInputFormatter.digitsOnly] : null,
      textCapitalization: keyboard == null && !digits
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 3,
        errorText: _errors[key],
        errorMaxLines: 4,
        alignLabelWithHint: lines > 1,
      ),
    ),
  );

  Widget _select(
    String key,
    String label,
    List<RefItem> items,
    String? value,
    ValueChanged<String?> onChanged, {
    bool enabled = true,
    String? anyLabel,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchableSelectField<String>(
          key: ValueKey('listing-$key-$_picks'),
          label: label,
          enabled: enabled,
          anyLabel: anyLabel,
          options: [for (final i in items) SelectOption(i.code, i.label)],
          value: items.any((i) => i.code == value) ? value : null,
          onChanged: (v) => setState(() => onChanged(v)),
        ),
        _FieldError(_errors[key]),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit listing')),
    body: AsyncView<void>(
      future: _load!,
      onRetry: () => setState(() {
        _load = _read();
      }),
      builder: (context, _) => _form(context),
    ),
  );

  Widget _form(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final l = _listing;
    final on = l.editable && !_busy;
    final cities = _options.citiesOf(_country);
    final suburbs = _options.suburbsOf(_city);
    final currencies = _options.currenciesOf(_country);
    final featureLabels = {for (final f in _options.features) f.code: f.label};
    return ListView(
      padding: const EdgeInsets.all(Space.x4),
      children: [
        Wrap(
          spacing: Space.x2,
          runSpacing: Space.x1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppBadge(
              l.statusLabel.isEmpty ? l.status : l.statusLabel,
              key: const Key('listing-status'),
              tone: switch (l.status) {
                'PUBLISHED' => BadgeTone.success,
                'PENDING_REVIEW' => BadgeTone.accent,
                _ => BadgeTone.neutral,
              },
            ),
            if (l.changesLabel case final label?)
              AppBadge('Changes: $label', tone: BadgeTone.accent),
            if (l.reference.isNotEmpty)
              Text('Ref ${l.reference}', style: text.bodySmall),
          ],
        ),
        if (l.reviewReason case final reason?) ...[
          const SizedBox(height: Space.x3),
          _Problem(
            'Our reviewer asked: $reason',
            key: const Key('listing-review-reason'),
          ),
        ],
        if (l.quotaWarning case final warning?) ...[
          const SizedBox(height: Space.x3),
          _Problem(warning, key: const Key('listing-quota-warning')),
        ],
        if (!l.editable) ...[
          const SizedBox(height: Space.x3),
          Text(
            l.status == 'PENDING_REVIEW'
                ? 'This listing is with our reviewers. You can change it '
                      'again when they have answered.'
                : 'You can read this listing but not change it.',
            key: const Key('listing-read-only'),
            style: text.bodyMedium,
          ),
        ],
        if (_note case final note?) ...[
          const SizedBox(height: Space.x3),
          Semantics(
            liveRegion: true,
            child: Text(
              note.message,
              key: const Key('listing-note'),
              style: text.bodyLarge?.copyWith(
                color: note.ok ? null : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        const SizedBox(height: Space.x4),
        const SectionHeading('The property'),
        const SizedBox(height: Space.x3),
        _field('title', 'Title', maxLength: maxListingTitle, enabled: on),
        _field(
          'summary',
          'Summary (one or two lines)',
          lines: 2,
          maxLength: maxListingSummary,
          enabled: on,
        ),
        _field(
          'description',
          'Description',
          lines: 5,
          maxLength: maxListingDescription,
          helper: 'At least $minListingDescription characters.',
          enabled: on,
        ),
        _select('category', 'Category', _options.categories, _category, (v) {
          _category = v;
          if (_shortStay) _deal = 'rent';
          if (!_options.typesOf(v).any((t) => t.code == _type)) _type = null;
          _picks++;
        }, enabled: on),
        _select(
          'deal',
          'For sale or to rent',
          _shortStay
              ? [
                  for (final d in _options.deals)
                    if (d.code == 'rent') d,
                ]
              : _options.deals,
          _deal,
          (v) => _deal = v,
          enabled: on,
        ),
        _select(
          'property_type',
          'Property type',
          _options.typesOf(_category),
          _type,
          (v) => _type = v,
          enabled: on,
        ),
        const SectionHeading('Price'),
        const SizedBox(height: Space.x3),
        _field(
          'price',
          switch (_deal) {
            'rent' => _shortStay ? 'Price per night' : 'Rent per month',
            _ => 'Price',
          },
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          enabled: on,
        ),
        _select(
          'currency',
          'Currency',
          [for (final code in currencies) RefItem(code, code)],
          _currency,
          (v) => _currency = v,
          enabled: on,
        ),
        const SectionHeading('Where it is'),
        const SizedBox(height: Space.x3),
        _select(
          'country',
          'Country',
          [for (final x in _options.countries) RefItem(x.code, x.name)],
          _country,
          (v) {
            if (v == null || v == _country) return;
            _country = v;
            _city = null;
            _suburb = null;
            _text['city_name']!.clear();
            _text['region_name']!.clear();
            final allowed = _options.currenciesOf(v);
            if (!allowed.contains(_currency)) {
              _currency = allowed.isEmpty ? null : allowed.first;
            }
            _picks++;
          },
          enabled: on,
        ),
        if (cities.isNotEmpty) ...[
          _select('city', 'City or town', cities, _city, (v) {
            _city = v;
            _suburb = null;
            _picks++;
          }, enabled: on),
          if (suburbs.isNotEmpty)
            _select(
              'suburb',
              'Suburb',
              suburbs,
              _suburb,
              (v) => _suburb = v,
              enabled: on,
              anyLabel: 'No suburb',
            ),
        ] else ...[
          _field('city_name', 'City or town', enabled: on),
          _field('region_name', 'Province or region', enabled: on),
        ],
        const SectionHeading('Details'),
        const SizedBox(height: Space.x3),
        _field('bedrooms', 'Bedrooms', digits: true, enabled: on),
        _field('bathrooms', 'Bathrooms', digits: true, enabled: on),
        _field('floor_area', 'Floor area (m²)', digits: true, enabled: on),
        _field('land_area', 'Land area (m²)', digits: true, enabled: on),
        if (_shortStay) ...[
          _field('max_guests', 'Guests it sleeps', digits: true, enabled: on),
          _field(
            'min_nights',
            'Shortest stay (nights)',
            digits: true,
            enabled: on,
          ),
        ],
        Text('Features', style: text.labelLarge),
        const SizedBox(height: Space.x2),
        if (_features.isEmpty)
          Text('None chosen.', style: text.bodyMedium?.copyWith(color: c.muted))
        else
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x1,
            children: [
              for (final f in _features) AppBadge(featureLabels[f] ?? f),
            ],
          ),
        _FieldError(_errors['features']),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('listing-features'),
            onPressed: on ? _pickFeatures : null,
            icon: const Icon(Icons.checklist),
            label: const Text('Choose features'),
          ),
        ),
        const SizedBox(height: Space.x3),
        const SectionHeading('Video and map'),
        const SizedBox(height: Space.x3),
        _field(
          'youtube_url',
          'YouTube video link (optional)',
          keyboard: TextInputType.url,
          enabled: on,
        ),
        _field(
          'latitude',
          'Map pin: latitude (optional)',
          keyboard: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          enabled: on,
        ),
        _field(
          'longitude',
          'Map pin: longitude',
          keyboard: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          enabled: on,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('listing-pin-here'),
            onPressed: on ? _useMyPosition : null,
            icon: const Icon(Icons.my_location),
            label: const Text('I am at the property: use where I am'),
          ),
        ),
        SwitchListTile(
          key: const Key('listing-approximate'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Show only the area, not the exact spot'),
          value: _approximate,
          onChanged: on ? (v) => setState(() => _approximate = v) : null,
        ),
        const SizedBox(height: Space.x2),
        FilledButton(
          key: const Key('listing-save'),
          onPressed: on ? _save : null,
          child: Text(_busy ? 'Working…' : 'Save'),
        ),
        const SizedBox(height: Space.x5),
        SectionHeading('Photos (${l.photos.length} of ${l.photoLimit})'),
        const SizedBox(height: Space.x2),
        Text(
          'JPEG, PNG or WebP, up to 15 MB each. The first photo is the cover. '
          'Where a photo was taken is removed before it is shown.',
          style: text.bodySmall?.copyWith(color: c.muted),
        ),
        const SizedBox(height: Space.x3),
        for (final (index, photo) in l.photos.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: BrandCard(
              key: Key('photo-${photo.id}'),
              child: Padding(
                padding: const EdgeInsets.all(Space.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.md),
                          child: SizedBox(
                            width: 96,
                            height: 72,
                            child: Image.network(
                              photo.url,
                              fit: BoxFit.cover,
                              semanticLabel: photo.alt.isEmpty
                                  ? 'Photo ${index + 1}'
                                  : photo.alt,
                              errorBuilder: (_, _, _) => ColoredBox(
                                color: c.sunken,
                                child: const Icon(Icons.image_outlined),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: Space.x3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: Space.x2,
                                runSpacing: Space.x1,
                                children: [
                                  if (index == 0)
                                    const AppBadge(
                                      'Cover',
                                      tone: BadgeTone.success,
                                    ),
                                  if (photo.waiting)
                                    const AppBadge(
                                      'Waiting for review',
                                      tone: BadgeTone.accent,
                                    ),
                                ],
                              ),
                              Text(
                                photo.alt.isEmpty
                                    ? 'No description yet.'
                                    : photo.alt,
                                style: text.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: Space.x1,
                      children: [
                        TextButton(
                          key: Key('photo-describe-${photo.id}'),
                          onPressed: on && _photoBusy == null
                              ? () => _describe(photo)
                              : null,
                          child: const Text('Describe'),
                        ),
                        if (index > 0)
                          TextButton(
                            key: Key('photo-cover-${photo.id}'),
                            onPressed: on && _photoBusy == null
                                ? () => _makeCover(photo)
                                : null,
                            child: const Text('Make cover'),
                          ),
                        TextButton(
                          key: Key('photo-remove-${photo.id}'),
                          onPressed: on && _photoBusy == null
                              ? () => _removePhoto(photo)
                              : null,
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (l.photos.length < l.photoLimit)
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [
              OutlinedButton.icon(
                key: const Key('photo-add'),
                onPressed: on && _photoBusy == null
                    ? () => _addPhoto(camera: false)
                    : null,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(_photoBusy == 'add' ? 'Uploading…' : 'Add a photo'),
              ),
              OutlinedButton.icon(
                key: const Key('photo-camera'),
                onPressed: on && _photoBusy == null
                    ? () => _addPhoto(camera: true)
                    : null,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take a photo'),
              ),
            ],
          )
        else
          Text(
            'This listing has the most photos it can hold.',
            style: text.bodyMedium,
          ),
        const SizedBox(height: Space.x5),
        const SectionHeading('Send for review'),
        const SizedBox(height: Space.x2),
        if (l.missing.isEmpty)
          Text(
            l.canSubmit
                ? 'Nothing is missing. A reviewer checks every listing '
                      'before it is shown.'
                : 'Nothing is missing.',
            key: const Key('listing-ready'),
            style: text.bodyMedium,
          )
        else ...[
          Text('Still missing:', style: text.labelLarge),
          for (final m in l.missing)
            Padding(
              padding: const EdgeInsets.only(top: Space.x1),
              child: Text(
                '• ${m.message}',
                key: Key('listing-missing-${m.field}'),
                style: text.bodyMedium,
              ),
            ),
        ],
        const SizedBox(height: Space.x3),
        FilledButton.icon(
          key: const Key('listing-submit'),
          onPressed: on && l.canSubmit ? _submit : null,
          icon: const Icon(Icons.send_outlined),
          label: const Text('Save and send for review'),
        ),
        if (_shortStay || _options.hourlyType(_type)) ...[
          const SizedBox(height: Space.x5),
          const SectionHeading('Bookings'),
          const SizedBox(height: Space.x2),
          if (_shortStay)
            OutlinedButton.icon(
              key: const Key('listing-calendar'),
              onPressed: () => context.push(Routes.listingCalendar(widget.id)),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Calendar and stay rules'),
            ),
          if (_options.hourlyType(_type))
            OutlinedButton.icon(
              key: const Key('listing-hourly'),
              onPressed: () => context.push(Routes.listingHourly(widget.id)),
              icon: const Icon(Icons.schedule_outlined),
              label: const Text('Hire by the hour'),
            ),
        ],
        if (l.canDelete) ...[
          const SizedBox(height: Space.x5),
          TextButton.icon(
            key: const Key('listing-delete'),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete this draft'),
          ),
        ],
        const SizedBox(height: Space.x6),
      ],
    );
  }
}

/// Tick the features of the property; search narrows the list.
class _FeatureSheet extends StatefulWidget {
  const _FeatureSheet({required this.options, required this.selected});

  final List<RefItem> options;
  final List<String> selected;

  @override
  State<_FeatureSheet> createState() => _FeatureSheetState();
}

class _FeatureSheetState extends State<_FeatureSheet> {
  late final _chosen = {...widget.selected};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final shown = filterOptions([
      for (final o in widget.options) SelectOption(o.code, o.label),
    ], _query);
    final full = _chosen.length >= maxListingFeatures;
    return Padding(
      padding: EdgeInsets.only(
        left: Space.x4,
        right: Space.x4,
        bottom: MediaQuery.viewInsetsOf(context).bottom + Space.x3,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Features', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.x2),
            TextField(
              key: const Key('features-search'),
              decoration: const InputDecoration(
                labelText: 'Search features',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('No matches'))
                  : ListView(
                      children: [
                        for (final o in shown)
                          CheckboxListTile(
                            key: Key('feature-${o.value}'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(o.label),
                            value: _chosen.contains(o.value),
                            onChanged: full && !_chosen.contains(o.value)
                                ? null
                                : (v) => setState(() {
                                    v == true
                                        ? _chosen.add(o.value)
                                        : _chosen.remove(o.value);
                                  }),
                          ),
                      ],
                    ),
            ),
            FilledButton(
              key: const Key('features-done'),
              onPressed: () => Navigator.pop(context, [
                for (final o in widget.options)
                  if (_chosen.contains(o.code)) o.code,
              ]),
              child: Text('Done (${_chosen.length} chosen)'),
            ),
          ],
        ),
      ),
    );
  }
}
