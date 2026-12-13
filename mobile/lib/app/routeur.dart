import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ventes/service_vente.dart';
import '../domain/etat_session.dart';
import '../domain/permissions.dart';
import '../domain/ventes.dart';
import '../features/aide/ecran_aide.dart';
import '../features/cloture/ecran_cloture.dart';
import '../features/depenses/ecran_depenses.dart';
import '../features/rapports/ecran_tableau_de_bord.dart';
import '../features/rapports/ecran_a_commander.dart';
import '../features/dettes/ecran_dettes.dart';
import '../features/rejets/ecran_rejets.dart';
import '../features/stock/ecran_inventaire.dart';
import '../features/stock/ecran_produit_stock.dart';
import '../features/stock/ecran_stock.dart';
import '../features/reception/ecran_reception.dart';
import '../features/ventes/ecran_detail_vente.dart';
import '../features/ventes/ecran_historique.dart';
import '../features/accueil/ecran_accueil.dart';
import '../features/accueil/ecran_bientot.dart';
import '../features/auth/ecran_attente_activation.dart';
import '../features/auth/ecran_connexion.dart';
import '../features/auth/ecran_inscription.dart';
import '../features/auth/ecran_mot_de_passe.dart';
import '../features/auth/ecran_verification.dart';
import '../features/boutique/ecran_choix_boutique.dart';
import '../features/caisse/ecran_caisse.dart';
import '../features/caisse/ecran_encaissement.dart';
import '../features/caisse/ecran_panier.dart';
import '../features/caisse/ecran_vente_terminee.dart';
import '../features/catalogue/ecran_catalogue.dart';
import '../features/catalogue/ecran_produit.dart';
import '../features/catalogue/ecran_referentiels.dart';
import '../features/boutique/ecran_creation_boutique.dart';
import '../features/demarrage/ecran_demarrage.dart';
import '../features/employes/ecran_ajout_employe.dart';
import '../features/employes/ecran_employes.dart';
import '../features/pin/ecran_pin.dart';
import '../state/session.dart';

abstract final class Routes {
  static const demarrage = '/demarrage';
  static const connexion = '/connexion';
  static const inscription = '/inscription';
  static const verification = '/verification';
  static const attenteActivation = '/attente-activation';
  static const motDePasse = '/mot-de-passe';
  static const choixBoutique = '/choisir-boutique';
  static const creationBoutique = '/creer-boutique';
  static const accueil = '/accueil';
  static const employes = '/employes';
  static const ajoutEmploye = '/employes/ajout';
  static const bientot = '/bientot';
  static const caisse = '/accueil/caisse';
  static const panier = '/accueil/caisse/panier';
  static const encaissement = '/accueil/caisse/panier/encaissement';
  static const venteTerminee = '/accueil/caisse/vente-terminee';
  static const ventes = '/accueil/ventes';
  static const detailVente = '/accueil/ventes/detail';
  static const reception = '/accueil/reception';
  static const stock = '/accueil/stock';
  static const inventaire = '/accueil/inventaire';
  static const dettes = '/accueil/dettes';
  static const depenses = '/accueil/depenses';
  static const rejets = '/accueil/rejets';
  static const tableauDeBord = '/accueil/rapports';
  static const cloture = '/accueil/cloture';
  static const aide = '/accueil/aide';
  static const aCommander = '/accueil/a-commander';
  static const catalogue = '/catalogue';
  static const produits = '/catalogue/produits';
  static const nouveauProduit = '/catalogue/produits/nouveau';
  static const referentiels = '/catalogue/referentiels';
  static const pin = '/pin';
}

/// Préfixe de route → droit nécessaire. Le serveur revérifie toujours.
const _droitsParRoute = {
  Routes.employes: Droit.membresGerer,
  Routes.caisse: Droit.ventesEnregistrer,
  Routes.ventes: Droit.ventesEnregistrer,
  Routes.reception: Droit.receptionsEnregistrer,
  Routes.stock: Droit.catalogueConsulter,
  Routes.inventaire: Droit.inventairesCompter,
  Routes.dettes: Droit.ventesCredit,
  Routes.depenses: Droit.depensesEnregistrer,
  Routes.rejets: Droit.auditConsulter,
  Routes.tableauDeBord: Droit.rapportsConsulter,
  Routes.cloture: Droit.caisseCloturer,
  Routes.catalogue: Droit.catalogueModifier,
};

const _routesPubliques = {
  Routes.connexion,
  Routes.inscription,
  Routes.verification,
  Routes.attenteActivation,
};

/// Écran autorisé pour un état de session donné ; null si l'emplacement demandé convient.
String? redirection(EtatSession session, String emplacement) {
  switch (session) {
    case Demarrage():
      return emplacement == Routes.demarrage ? null : Routes.demarrage;

    case Deconnecte():
      return _routesPubliques.contains(emplacement) ? null : Routes.connexion;

    case UtilisateurConnecte(:final utilisateur, :final boutiques):
      if (utilisateur.doitChangerMotDePasse) {
        return emplacement == Routes.motDePasse ? null : Routes.motDePasse;
      }
      if (emplacement == Routes.creationBoutique) return null;
      if (emplacement == Routes.choixBoutique && boutiques.isNotEmpty) {
        return null;
      }
      return boutiques.isEmpty ? Routes.creationBoutique : Routes.choixBoutique;

    case MembreConnecte():
      if (session.utilisateur.doitChangerMotDePasse) {
        return emplacement == Routes.motDePasse ? null : Routes.motDePasse;
      }
      final horsEspaceMembre =
          _routesPubliques.contains(emplacement) ||
          {
            Routes.demarrage,
            Routes.motDePasse,
            Routes.choixBoutique,
            Routes.creationBoutique,
          }.contains(emplacement);
      if (horsEspaceMembre) return Routes.accueil;
      for (final MapEntry(key: prefixe, value: droit)
          in _droitsParRoute.entries) {
        if (emplacement.startsWith(prefixe) && !session.peut(droit)) {
          return Routes.accueil;
        }
      }
      if (emplacement.startsWith(Routes.aCommander) &&
          !session.peut(Droit.rapportsConsulter) &&
          !session.peut(Droit.receptionsEnregistrer)) {
        return Routes.accueil;
      }
      return null;
  }
}

final routeurProvider = Provider<GoRouter>((ref) {
  final changements = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => changements.value++);
  ref.onDispose(changements.dispose);

  return GoRouter(
    initialLocation: Routes.demarrage,
    refreshListenable: changements,
    redirect: (context, etat) =>
        redirection(ref.read(sessionProvider), etat.matchedLocation),
    routes: [
      GoRoute(
        path: Routes.demarrage,
        builder: (_, _) => const EcranDemarrage(),
      ),
      GoRoute(
        path: Routes.connexion,
        builder: (_, _) => const EcranConnexion(),
      ),
      GoRoute(
        path: Routes.inscription,
        builder: (_, _) => const EcranInscription(),
      ),
      GoRoute(
        path: Routes.verification,
        builder: (_, etat) => EcranVerification(
          telephone: etat.uri.queryParameters['telephone'] ?? '',
        ),
      ),
      GoRoute(
        path: Routes.attenteActivation,
        builder: (_, _) => const EcranAttenteActivation(),
      ),
      GoRoute(
        path: Routes.motDePasse,
        builder: (_, _) => const EcranMotDePasse(),
      ),
      GoRoute(
        path: Routes.choixBoutique,
        builder: (_, _) => const EcranChoixBoutique(),
      ),
      GoRoute(
        path: Routes.creationBoutique,
        builder: (_, _) => const EcranCreationBoutique(),
      ),
      GoRoute(
        path: Routes.accueil,
        builder: (_, _) => const EcranAccueil(),
        routes: [
          GoRoute(
            path: 'caisse',
            builder: (_, _) => const EcranCaisse(),
            routes: [
              GoRoute(
                path: 'panier',
                builder: (_, _) => const EcranPanier(),
                routes: [
                  GoRoute(
                    path: 'encaissement',
                    builder: (_, _) => const EcranEncaissement(),
                  ),
                ],
              ),
              GoRoute(
                path: 'vente-terminee',
                builder: (_, etat) => switch (etat.extra) {
                  final ResultatVente r => EcranVenteTerminee(resultat: r),
                  _ => const EcranCaisse(),
                },
              ),
            ],
          ),
          GoRoute(
            path: 'ventes',
            builder: (_, _) => const EcranHistorique(),
            routes: [
              GoRoute(
                path: 'detail',
                builder: (_, etat) => switch (etat.extra) {
                  final VenteHistorique v => EcranDetailVente(vente: v),
                  _ => const EcranHistorique(),
                },
              ),
            ],
          ),
          GoRoute(path: 'reception', builder: (_, _) => const EcranReception()),
          GoRoute(
            path: 'stock',
            builder: (_, _) => const EcranStock(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, etat) =>
                    EcranProduitStock(produitId: etat.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: 'inventaire',
            builder: (_, _) => const EcranInventaire(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, etat) => EcranInventaireServeur(
                  inventaireId: etat.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'dettes',
            builder: (_, _) => const EcranDettes(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, etat) =>
                    EcranClientDette(clientId: etat.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(path: 'depenses', builder: (_, _) => const EcranDepenses()),
          GoRoute(path: 'rejets', builder: (_, _) => const EcranRejets()),
          GoRoute(
            path: 'rapports',
            builder: (_, _) => const EcranTableauDeBord(),
          ),
          GoRoute(path: 'cloture', builder: (_, _) => const EcranCloture()),
          GoRoute(path: 'aide', builder: (_, _) => const EcranAide()),
          GoRoute(
            path: 'a-commander',
            builder: (_, _) => const EcranACommander(),
          ),
        ],
      ),
      GoRoute(
        path: Routes.catalogue,
        builder: (_, _) => const EcranCatalogue(),
        routes: [
          GoRoute(
            path: 'referentiels',
            builder: (_, _) => const EcranReferentiels(),
          ),
          GoRoute(
            path: 'produits/nouveau',
            builder: (_, _) => const EcranProduit(),
          ),
          GoRoute(
            path: 'produits/:id',
            builder: (_, etat) =>
                EcranProduit(produitId: etat.pathParameters['id']),
          ),
        ],
      ),
      GoRoute(path: Routes.pin, builder: (_, _) => const EcranPin()),
      GoRoute(
        path: Routes.employes,
        builder: (_, _) => const EcranEmployes(),
        routes: [
          GoRoute(path: 'ajout', builder: (_, _) => const EcranAjoutEmploye()),
        ],
      ),
      GoRoute(
        path: '${Routes.bientot}/:module',
        builder: (_, etat) =>
            EcranBientot(module: etat.pathParameters['module']!),
      ),
    ],
  );
});
