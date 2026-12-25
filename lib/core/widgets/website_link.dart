import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../config.dart';

/// The website's address of [path] (which starts with "/").
Uri websiteUri(String path) => Uri.parse('${AppConfig.webBaseUrl}$path');

/// A link to something the app does not do: it opens the website's page in
/// the browser, and says so (FR-043). The label names the website.
class WebsiteLink extends StatelessWidget {
  const WebsiteLink(this.label, this.path, {super.key});

  /// "Open the books on the website".
  final String label;

  /// The website's path, for example `/agent/books`.
  final String path;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Semantics(
      link: true,
      child: TextButton.icon(
        onPressed: () => AppScope.of(context).openLink(websiteUri(path)),
        icon: const Icon(Icons.open_in_new),
        label: Text(label),
      ),
    ),
  );
}
