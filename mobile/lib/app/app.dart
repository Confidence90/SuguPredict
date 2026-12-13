import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/pin/gardien_verrou.dart';
import '../state/donnees.dart';
import 'routeur.dart';
import 'theme.dart';

class SugupredictApp extends ConsumerWidget {
  const SugupredictApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Synchronise dès que la boutique est ouverte (le fournisseur écoute la session).
    ref.watch(synchroProvider);
    return MaterialApp.router(
      title: 'SuguPredict',
      debugShowCheckedModeBanner: false,
      theme: themeSugupredict(),
      routerConfig: ref.watch(routeurProvider),
      builder: (context, enfant) =>
          GardienVerrou(child: enfant ?? const SizedBox()),
    );
  }
}
