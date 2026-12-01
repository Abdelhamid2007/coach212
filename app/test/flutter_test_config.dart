import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Les tests tournent avec un téléphone réglé en français (langue par défaut de l'app).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  binding.platformDispatcher.localeTestValue = const Locale('fr', 'MA');
  binding.platformDispatcher.localesTestValue = const [Locale('fr', 'MA')];
  await testMain();
}
