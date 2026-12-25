import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/tokens.dart';
import '../../core/config.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import 'faq.dart';

const faqAsset = 'assets/faq/faq.json';

/// The questions people ask about RightProperty365, by topic, with a
/// search. The same text as the website's /faq.
class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key, this.open});

  /// The id of a question to show opened (`/faq#id`).
  final String? open;

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  Future<List<FaqCategory>>? _load;
  String _words = '';
  final _opened = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  Future<List<FaqCategory>> _read() =>
      // Read afresh each time: it is small, and seldom opened.
      DefaultAssetBundle.of(context)
          .loadString(faqAsset, cache: false)
          .then((s) {
            // Bring the question the link named into view once it is laid out.
            if (widget.open != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                final at = _opened.currentContext;
                if (at != null) Scrollable.ensureVisible(at);
              });
            }
            return parseFaq(s);
          });

  /// Where a link of an answer leads: another question, a screen of the
  /// app, an email, or the website.
  void _follow(String href) {
    final services = AppScope.of(context);
    if (href.startsWith('#') || href.startsWith('/faq#')) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FaqScreen(open: href.split('#').last),
        ),
      );
      return;
    }
    if (!href.startsWith('/')) {
      // Only email addresses are written into the answers.
      if (href.startsWith('mailto:')) services.openLink(Uri.parse(href));
      return;
    }
    final path = Uri.parse(href).path;
    final route = switch (path) {
      '/register' => Routes.register,
      '/forgot-password' => Routes.forgotPassword,
      '/onboarding' => Routes.verification,
      '/listings' => Routes.search(),
      '/pricing' => Routes.pricing,
      '/verify' => Routes.verifyDocument(),
      _ when path.startsWith('/agent/') || path.startsWith('/account/') => Uri(
        path: '/open',
        queryParameters: {'to': href},
      ).toString(),
      _ => null,
    };
    if (route != null) {
      context.push(route);
    } else {
      services.openLink(Uri.parse('${AppConfig.webBaseUrl}$href'));
    }
  }

  Widget _block(BuildContext context, FaqBlock block) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!block.isList)
            Text(block.text, style: text.bodyLarge)
          else
            for (final item in block.items)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x1),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ExcludeSemantics(child: Text('•  ')),
                    Expanded(
                      child: Text(
                        item.map((i) => i.text).join(),
                        style: text.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ),
          // Links as buttons under the text: easy to hit, and each is
          // announced as a link.
          for (final link in block.links)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _follow(link.href!),
                child: Semantics(link: true, child: Text(link.text)),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Questions and answers')),
      body: AsyncView<List<FaqCategory>>(
        future: _load!,
        onRetry: () => setState(() {
          _load = _read();
        }),
        builder: (context, categories) {
          final shown = [
            for (final category in categories)
              (
                title: category.title,
                questions: [
                  for (final q in category.questions)
                    if (_words.trim().isEmpty || q.matches(_words)) q,
                ],
              ),
          ].where((g) => g.questions.isNotEmpty).toList();
          return SingleChildScrollView(
            padding: const EdgeInsets.all(Space.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'What RightProperty365 is, how to find a property, how to '
                  'reach an agent, an owner or a business, and how to join '
                  'as a professional.',
                  style: text.bodyMedium?.copyWith(color: c.muted),
                ),
                const SizedBox(height: Space.x3),
                TextField(
                  key: const Key('faq-search'),
                  decoration: const InputDecoration(
                    labelText: 'Search the questions',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _words = v),
                ),
                const SizedBox(height: Space.x3),
                if (shown.isEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'No question matches. Try other words, or write to '
                      'support from the last question, "How do I contact '
                      'support?".',
                      key: const Key('faq-none'),
                      style: text.bodyLarge,
                    ),
                  ),
                for (final group in shown) ...[
                  const SizedBox(height: Space.x3),
                  SectionHeading(group.title),
                  for (final q in group.questions)
                    ExpansionTile(
                      key: q.id == widget.open ? _opened : Key('faq-${q.id}'),
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: Space.x2),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      initiallyExpanded: q.id == widget.open,
                      title: Text(q.question, style: text.titleMedium),
                      children: [for (final b in q.answer) _block(context, b)],
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
