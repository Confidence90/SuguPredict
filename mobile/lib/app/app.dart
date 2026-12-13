import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'routeur.dart';
import 'theme.dart';

class SugupredictApp extends ConsumerWidget {
  const SugupredictApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'SuguPredict',
      debugShowCheckedModeBanner: false,
      theme: themeSugupredict(),
      routerConfig: ref.watch(routeurProvider),
    );
  }
}
