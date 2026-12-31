import 'package:egeon_ds/commons/widgets/eg/icon_set.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/adapters/dependencies.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EgIconSet.load();
  setUpDependencies();
  runApp(const EgeonMobileApp());
}
