import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/terminology.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/reveal.dart';
import '../data/directory_repository.dart';
import '../data/profile.dart';
import 'widgets/profile_widgets.dart';

/// Entry point to the directories, with how many profiles each has.
class DirectoryHubScreen extends StatefulWidget {
  const DirectoryHubScreen({super.key});

  @override
  State<DirectoryHubScreen> createState() => _DirectoryHubScreenState();
}

class _DirectoryHubScreenState extends State<DirectoryHubScreen> {
  Future<List<DirectoryInfo>>? _directories;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _directories ??= AppScope.of(context).directory.directories();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Directory')),
      body: AsyncView<List<DirectoryInfo>>(
        future: _directories!,
        onRetry: () => setState(() {
          _directories = AppScope.of(context).directory.directories();
        }),
        builder: (context, directories) => ListView(
          padding: const EdgeInsets.all(Space.x4),
          children: [
            Text(
              'Find Real Estate Agencies, Independent Agents, Property Managers, Property Developers, Hosts, Solicitors and '
              'Tradesmen. Contact is by enquiry through RightProperty365.',
              style: text.bodyLarge?.copyWith(color: context.colors.muted),
            ),
            const SizedBox(height: Space.x5),
            for (final (index, info) in directories.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: Reveal(
                  index: index,
                  child: DirectoryTile(
                    info: info,
                    count: info.count,
                    onTap: () => openDirectory(context, info.kind),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tradesmen have their own live screen (API 0.68.0); the other directories
/// open their list.
void openDirectory(BuildContext context, DirectoryKind kind) => context.push(
  kind == DirectoryKind.serviceProviders
      ? Routes.tradesmen()
      : Routes.directoryKind(kind),
);

/// A directory's title, description and size. Also used on the home screen.
class DirectoryTile extends StatelessWidget {
  const DirectoryTile({
    super.key,
    required this.info,
    required this.count,
    required this.onTap,
  });

  final DirectoryInfo info;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return BrandCard(
      onTap: onTap,
      semanticLabel: [
        info.title,
        if (count != null) '$count listed',
        info.description,
      ].join('. '),
      child: Padding(
        padding: const EdgeInsets.all(Space.x4),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: c.primarySoft,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(directoryIcon(info.kind), color: c.primaryInk),
            ),
            const SizedBox(width: Space.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(info.title, style: text.titleMedium),
                  Text(info.description, style: text.bodyMedium),
                ],
              ),
            ),
            const SizedBox(width: Space.x2),
            if (count != null)
              Text(
                '$count',
                style: text.titleMedium?.copyWith(color: c.primaryInk),
              ),
            Icon(Icons.chevron_right, color: c.subtle),
          ],
        ),
      ),
    );
  }
}

/// Service providers under their trade, trades in the order they arrive.
List<TradeGroup> _byTrade(List<Profile> profiles) {
  final groups = <String, List<Profile>>{};
  for (final profile in profiles) {
    groups
        .putIfAbsent(profile.category ?? 'Other services', () => [])
        .add(profile);
  }
  return [for (final e in groups.entries) TradeGroup(e.key, e.value)];
}

/// The profiles of one directory, a page at a time. Sponsored first, as
/// the API orders them.
class DirectoryListScreen extends StatefulWidget {
  const DirectoryListScreen({super.key, required this.kind});

  final DirectoryKind? kind;

  @override
  State<DirectoryListScreen> createState() => _DirectoryListScreenState();
}

class _DirectoryListScreenState extends State<DirectoryListScreen> {
  Future<DirectoryPage>? _first;
  final _more = <Profile>[];
  int _page = 1;
  bool _loadingMore = false;
  bool _moreFailed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final kind = widget.kind;
    if (kind != null) _first ??= AppScope.of(context).directory.ofKind(kind);
  }

  @override
  void didUpdateWidget(covariant DirectoryListScreen old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind && widget.kind != null) {
      _more.clear();
      _page = 1;
      _moreFailed = false;
      _first = AppScope.of(context).directory.ofKind(widget.kind!);
    }
  }

  void _reload() => setState(() {
    _more.clear();
    _page = 1;
    _moreFailed = false;
    _first = AppScope.of(context).directory.ofKind(widget.kind!);
  });

  Future<void> _loadMore() async {
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final next = await AppScope.of(context).directory
          .ofKind(widget.kind!, page: _page + 1);
      if (!mounted) return;
      setState(() {
        _page = next.page;
        _more.addAll(next.profiles);
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    if (kind == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const MessageView(
          icon: Icons.menu_book_outlined,
          title: 'We could not find that directory',
          body: 'Go back and choose one from the list.',
        ),
      );
    }
    final text = Theme.of(context).textTheme;
    final title = directoryTitles[kind.slug]?.title ?? 'Directory';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: AsyncView<DirectoryPage>(
        future: _first!,
        onRetry: _reload,
        builder: (context, first) {
          final info = first.info;
          Widget card(Profile profile) => Padding(
            padding: const EdgeInsets.only(bottom: Space.x3),
            child: ProfileCard(
              profile: profile,
              onTap: () => context.push(Routes.profile(profile)),
            ),
          );
          final profiles = [...first.profiles, ..._more];
          if (profiles.isEmpty) {
            return MessageView(
              icon: directoryIcon(kind),
              title: 'No ${info.title} listed yet',
              body:
                  '${info.description} Profiles appear here once they have been verified.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(Space.x4),
            children: [
              Text(
                info.description,
                style: text.bodyLarge?.copyWith(color: context.colors.muted),
              ),
              const SizedBox(height: Space.x2),
              Semantics(
                liveRegion: true,
                child: Text(
                  first.total == 1 ? '1 listed' : '${first.total} listed',
                  key: const Key('directory-total'),
                  style: text.bodyMedium,
                ),
              ),
              const SizedBox(height: Space.x4),
              if (kind == DirectoryKind.serviceProviders)
                for (final group in _byTrade(profiles)) ...[
                  SectionHeading(group.category),
                  const SizedBox(height: Space.x3),
                  ...group.entries.map(card),
                  const SizedBox(height: Space.x3),
                ]
              else
                ...profiles.map(card),
              if (_moreFailed)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x2),
                  child: Text(
                    'We could not load more. Check your connection and try again.',
                    style: text.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_page < first.totalPages)
                OutlinedButton(
                  key: const Key('directory-more'),
                  onPressed: _loadingMore ? null : _loadMore,
                  child: Text(_loadingMore ? 'Loading…' : 'Show more'),
                ),
            ],
          );
        },
      ),
    );
  }
}
