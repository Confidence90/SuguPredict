import 'dart:ui' show DartPluginRegistrant;

import 'package:workmanager/workmanager.dart';

import '../../core/config.dart';
import '../local/base_locale.dart';
import '../remote/api_sugupredict.dart';
import '../remote/client_api.dart';
import '../session/stockage_session.dart';
import 'service_synchro.dart';

/// Nom de la tâche Android de synchronisation, application fermée (SP-61).
const tacheSynchro = 'sugupredict.synchro';

/// Fréquence demandée à Android ; 15 min est le minimum accepté par WorkManager. Android
/// regroupe ces réveils pour économiser la batterie : l'heure exacte n'est pas garantie.
const frequenceArrierePlan = Duration(minutes: 15);

/// Point d'entrée de l'isolat de fond : il n'a accès ni aux providers ni à l'interface.
@pragma('vm:entry-point')
void lanceurTachesDeFond() {
  Workmanager().executeTask((tache, _) async {
    DartPluginRegistrant.ensureInitialized();
    if (tache != tacheSynchro) return true;
    final stockage = StockageSecurise();
    final base = BaseLocale();
    try {
      return await synchroniserEnArrierePlan(
        stockage: stockage,
        base: base,
        api: ApiSugupredict(ClientApi(urlBase: apiUrl, stockage: stockage)),
      );
    } finally {
      await base.close();
    }
  });
}

/// Programme la synchronisation de fond (une seule tâche, gardée d'un lancement à l'autre).
Future<void> programmerSynchroDeFond() async {
  await Workmanager().initialize(lanceurTachesDeFond);
  await Workmanager().registerPeriodicTask(
    tacheSynchro,
    tacheSynchro,
    frequency: frequenceArrierePlan,
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

/// Envoie la file et reçoit les changements, comme à l'ouverture de l'application.
/// Rend `false` (Android réessaiera) seulement sur une erreur réseau ; sans session ou sans
/// boutique ouverte, il n'y a rien à faire. Les envois en double avec l'application ouverte
/// sont sans danger : le serveur reconnaît chaque opération par son identifiant.
Future<bool> synchroniserEnArrierePlan({
  required StockageSession stockage,
  required BaseLocale base,
  required ApiSugupredict api,
}) async {
  final profil = await stockage.lireProfil();
  if (profil?.boutique == null ||
      profil?.membre == null ||
      await stockage.lireJetons() == null) {
    return true;
  }
  try {
    await ServiceSynchro(base, api).synchroniser(profil!);
    return true;
  } catch (e) {
    if (estErreurReseau(e)) return false;
    return true;
  }
}
