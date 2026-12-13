import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'data/synchro/arriere_plan.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Envoi de la file même application fermée (WorkManager, Android).
  programmerSynchroDeFond().ignore();
  // Pas de réessai automatique des providers en erreur : sans réseau, l'écran doit dire tout de
  // suite « hors ligne » ; la synchronisation a ses propres réessais (SP-61).
  runApp(ProviderScope(retry: (_, _) => null, child: const SugupredictApp()));
}
