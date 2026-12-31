import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';
import 'features/home/data/sessions_provider.dart';
import 'features/settings/presentation/settings_controller.dart';
import 'features/stats/data/stats_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  final container = ProviderContainer();
  // Pre-warm stats, settings, and start loading sessions in parallel so the
  // splash screen can hand off seamlessly without a blank frame or spinner.
  final statsInit = container.read(statsRepositoryProvider).init();
  final settingsLoad = container.read(settingsProvider.notifier).ensureLoaded();
  container.read(sessionsProvider);
  await Future.wait([statsInit, settingsLoad]);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const IReaderApp(),
    ),
  );
}
