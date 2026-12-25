import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/terminology.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/brand.dart';
import '../data/my_profiles.dart';
import 'widgets/profile_widgets.dart';

const myProfilesTitle = 'Directory logo';

/// The logos of the directory profiles the person manages: choose a PNG
/// or JPEG picture, or remove it (`/v1/me/profiles`).
class MyProfilesScreen extends StatefulWidget {
  const MyProfilesScreen({super.key});

  @override
  State<MyProfilesScreen> createState() => _MyProfilesScreenState();
}

class _MyProfilesScreenState extends State<MyProfilesScreen> {
  Future<List<ManagedProfile>>? _load;
  List<ManagedProfile>? _profiles;

  /// The profile being changed, and what was said about the last change.
  String? _busy;
  final Map<String, ({String message, bool ok})> _notes = {};

  MyProfilesRepository get _repo => AppScope.of(context).myProfiles;

  static String _id(ManagedProfile p) => '${p.kind}/${p.slug}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _repo.mine();
  }

  void _reload() => setState(() {
    _profiles = null;
    _notes.clear();
    _load = _repo.mine();
  });

  void _replace(ManagedProfile old, ManagedProfile next) {
    final list = _profiles;
    if (list == null) return;
    _profiles = [
      for (final p in list)
        if (_id(p) == _id(old)) next else p,
    ];
  }

  Future<void> _choose(ManagedProfile profile) async {
    final services = AppScope.of(context);
    final file = await services.pickApplicationFile(
      camera: false,
      accept: const ['png', 'jpg'],
    );
    if (file == null || !mounted) return;
    final problem = logoProblem(file.bytes);
    if (problem != null) {
      setState(() => _notes[_id(profile)] = (message: problem, ok: false));
      return;
    }
    setState(() {
      _busy = _id(profile);
      _notes.remove(_id(profile));
    });
    try {
      final saved = await _repo.setLogo(
        profile,
        file.bytes,
        fileName: file.name,
      );
      if (!mounted) return;
      setState(() {
        _replace(profile, saved);
        _notes[_id(profile)] = (message: 'Logo saved.', ok: true);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _notes[_id(profile)] = (
          message: failure.isNetwork
              ? 'We could not send the picture. Check your connection and '
                    'try again.'
              : failure.message,
          ok: false,
        );
      });
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _remove(ManagedProfile profile) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this logo?'),
        content: Text(
          '${profile.name} will show its initials in the directory instead.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('logo-remove-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = _id(profile);
      _notes.remove(_id(profile));
    });
    try {
      await _repo.removeLogo(profile);
      if (!mounted) return;
      setState(() {
        _replace(
          profile,
          ManagedProfile(
            kind: profile.kind,
            slug: profile.slug,
            name: profile.name,
            public: profile.public,
          ),
        );
        _notes[_id(profile)] = (message: 'Logo removed.', ok: true);
      });
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _notes[_id(profile)] = (
          message: failure.isNetwork
              ? 'We could not remove the logo. Check your connection and '
                    'try again.'
              : failure.message,
          ok: false,
        );
      });
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text(myProfilesTitle)),
      body: AsyncView<List<ManagedProfile>>(
        future: _load!,
        onRetry: _reload,
        builder: (context, loaded) {
          final profiles = _profiles ??= loaded;
          if (profiles.isEmpty) {
            return const MessageView(
              key: Key('my-profiles-empty'),
              icon: Icons.storefront_outlined,
              title: 'No directory profile yet',
              body:
                  'A profile appears here once your role or your business '
                  'has one. Team profiles are changed by the Principal or a '
                  'manager.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              Text(
                'The logo is shown beside your name in the directory and on '
                'your listings. Use a PNG or JPEG picture of at most 2 MB, '
                'at least 128 pixels on each side. A square picture looks '
                'best.',
                style: text.bodyLarge?.copyWith(color: c.muted),
              ),
              const SizedBox(height: Space.x4),
              for (final p in profiles)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: BrandCard(
                    key: Key('my-profile-${p.kind}-${p.slug}'),
                    child: Padding(
                      padding: const EdgeInsets.all(Space.x4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              ProfileAvatar.named(
                                // A new picture has a new address.
                                key: ValueKey(p.logoUrl),
                                name: p.name,
                                logoUrl: p.logoUrl,
                                size: 64,
                              ),
                              const SizedBox(width: Space.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.name, style: text.titleMedium),
                                    Text(
                                      [
                                        directoryTitles[p.kind]?.singular ??
                                            'Profile',
                                        p.public
                                            ? 'In the directory'
                                            : 'Not public yet',
                                        p.logoUrl == null
                                            ? 'No logo'
                                            : 'Has a logo',
                                      ].join(' · '),
                                      style: text.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (_notes[_id(p)] case final note?) ...[
                            const SizedBox(height: Space.x3),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                note.message,
                                key: Key('logo-note-${p.slug}'),
                                style: text.bodyMedium?.copyWith(
                                  color: note.ok
                                      ? null
                                      : Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: Space.x3),
                          Wrap(
                            spacing: Space.x2,
                            runSpacing: Space.x2,
                            children: [
                              FilledButton.tonalIcon(
                                key: Key('logo-choose-${p.slug}'),
                                onPressed: _busy == null
                                    ? () => _choose(p)
                                    : null,
                                icon: const Icon(Icons.image_outlined),
                                label: Text(
                                  _busy == _id(p)
                                      ? 'Working…'
                                      : p.logoUrl == null
                                      ? 'Choose a logo'
                                      : 'Change the logo',
                                ),
                              ),
                              if (p.logoUrl != null)
                                TextButton(
                                  key: Key('logo-remove-${p.slug}'),
                                  onPressed: _busy == null
                                      ? () => _remove(p)
                                      : null,
                                  child: const Text('Remove the logo'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
