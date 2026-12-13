import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/domain/modeles.dart';

const utilisateurTest = Utilisateur(
  id: 'u1',
  telephone: '+22376123456',
  nomComplet: 'Awa Traoré',
  estVerifie: true,
  doitChangerMotDePasse: false,
);

const boutiqueTest = Boutique(
  id: 'b1',
  nom: 'Alimentation Awa',
  adresse: 'ACI 2000',
  telephone: '',
  plafondRemisePct: 0,
  statut: 'essai',
);

/// Permissions renvoyées par le serveur pour chaque rôle (backend/boutiques/permissions.py).
const permissionsParRole = <Role, Set<String>>{
  Role.gerant: {
    'audit.consulter',
    'boutique.modifier',
    'caisse.cloturer',
    'catalogue.consulter',
    'catalogue.modifier',
    'depenses.enregistrer',
    'exports.generer',
    'fournisseurs.gerer',
    'inventaires.compter',
    'inventaires.valider',
    'membres.gerer',
    'prix.modifier',
    'rapports.consulter',
    'receptions.enregistrer',
    'remboursements.enregistrer',
    'stock.ajuster',
    'ventes.annuler',
    'ventes.credit',
    'ventes.enregistrer',
    'ventes.remise',
    'ventes.remise_hors_plafond',
  },
  Role.caissier: {
    'caisse.cloturer',
    'catalogue.consulter',
    'remboursements.enregistrer',
    'ventes.credit',
    'ventes.enregistrer',
    'ventes.remise',
  },
  Role.magasinier: {
    'catalogue.consulter',
    'fournisseurs.gerer',
    'inventaires.compter',
    'receptions.enregistrer',
    'stock.ajuster',
  },
  Role.comptable: {
    'audit.consulter',
    'catalogue.consulter',
    'exports.generer',
    'rapports.consulter',
  },
};

Profil profilTest(Role role, {Utilisateur utilisateur = utilisateurTest}) =>
    Profil(
      utilisateur: utilisateur,
      boutique: boutiqueTest,
      membre: Membre(id: 'm-${role.name}', role: role, prefixeRecu: 'X1'),
      permissions: permissionsParRole[role]!,
    );

const jetonsTest = Jetons(
  acces: 'acces-1',
  rafraichissement: 'rafraichissement-1',
);

/// Base locale en mémoire, recommandée par Drift pour les tests.
BaseLocale baseMemoire() => BaseLocale(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);
