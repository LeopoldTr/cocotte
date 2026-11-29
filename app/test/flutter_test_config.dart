import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// Les tests lisent du français : le téléphone de test est en français, sauf quand un test choisit une autre langue.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => binding.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')]);
  await testMain();
}
