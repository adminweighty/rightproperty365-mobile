import 'package:material_ui/material_ui.dart';

import 'theme/app_theme.dart';

/// Shown instead of the app when a release build was made without the
/// settings it needs. Nothing else starts: no request is sent anywhere.
class ConfigProblemApp extends StatelessWidget {
  const ConfigProblemApp({super.key, required this.problem});

  final String problem;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'RightProperty365',
    theme: AppTheme.light(),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ExcludeSemantics(
                  child: Icon(Icons.error_outline, size: 56),
                ),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Builder(
                    builder: (context) => Text(
                      'This version of the app cannot start',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'It was built without the address of the RightProperty365 '
                  'service. Please install the app again from the App Store '
                  'or Google Play. If you were given this build to test, '
                  'tell the person who sent it.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  problem,
                  key: const Key('config-problem'),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
