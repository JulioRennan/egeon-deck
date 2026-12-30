import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/adapters/dependencies.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  setUpDependencies();
  runApp(const EgeonMobileApp());
}
