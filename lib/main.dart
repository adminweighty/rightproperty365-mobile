import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'app/config_problem_app.dart';
import 'core/config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A release build that does not name its API never starts.
  final problem = AppConfig.releaseProblem;
  if (problem != null) {
    runApp(ConfigProblemApp(problem: problem));
    return;
  }
  runApp(RightPropertyApp(services: await bootstrap()));
}
