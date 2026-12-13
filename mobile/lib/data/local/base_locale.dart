import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/rapports.dart';

part 'base_locale.g.dart';

/// Copie locale du catalogue et du stock, tirée du serveur (docs/conception/04-synchronisation.md).
@DataClassName('Categorie')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get nom => text()();
  IntColumn get ordre => integer().withDefault(const Constant(0))();
  BoolColumn get archive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class Unites extends Table {
  TextColumn get id => text()();
  TextColumn get code => text()();
  TextColumn get libelle => text()();
  BoolColumn get decimale => boolean().withDefault(const Constant(false))();
  BoolColumn get archive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class Produits extends Table {
  TextColumn get id => text()();
  TextColumn get nom => text()();

  /// Minuscules sans accents, calculé par le serveur : la recherche locale s'en sert (SP-24).
  TextColumn get nomRecherche => text()();
  TextColumn get categorieId => text().nullable()();
  TextColumn get uniteId => text()();
  TextColumn get codeBarres => text().withDefault(const Constant(''))();
  IntColumn get prixVente => integer()();
  IntColumn get prixAchatMoyen => integer().withDefault(const Constant(0))();
  IntColumn get seuilMinimum => integer().withDefault(const Constant(0))();

  /// Quantité en stock, en millièmes. Peut être négative (doc 04, « Stock négatif »).
  IntColumn get stock => integer().withDefault(const Constant(0))();
  BoolColumn get archive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Clients à qui l'on vend à crédit (SP-33). Le solde intègre les ventes encore en attente.
class Clients extends Table {
  TextColumn get id => text()();
  TextColumn get nom => text()();
  TextColumn get telephone => text().withDefault(const Constant(''))();
  IntColumn get plafondCredit => integer().nullable()();
  IntColumn get solde => integer().withDefault(const Constant(0))();

  /// Début de la dette en cours, connu du serveur (SP-51) : sert au tri par ancienneté.
  DateTimeColumn get detteDepuis => dateTime().nullable()();
  BoolColumn get archive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class Fournisseurs extends Table {
  TextColumn get id => text()();
  TextColumn get nom => text()();
  TextColumn get telephone => text().withDefault(const Constant(''))();
  IntColumn get delaiLivraisonJours => integer().nullable()();
  BoolColumn get archive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Membres de la boutique. L'empreinte du PIN n'est connue que pour les gérants : elle permet
/// d'autoriser une remise au-delà du plafond sans réseau (SP-31).
@DataClassName('MembreLocal')
class Membres extends Table {
  TextColumn get id => text()();
  TextColumn get nom => text()();
  TextColumn get role => text()();
  TextColumn get prefixeRecu => text()();
  BoolColumn get actif => boolean().withDefault(const Constant(true))();
  TextColumn get pinEmpreinte => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// File des opérations à envoyer au serveur (outbox).
class Operations extends Table {
  IntColumn get sequence => integer().autoIncrement()();
  TextColumn get opId => text().unique()();
  TextColumn get type => text()();
  TextColumn get membreId => text()();

  /// JSON complet de l'opération, tel qu'envoyé à /sync/push.
  TextColumn get payload => text()();
  DateTimeColumn get occurredAt => dateTime()();

  /// `en_attente`, `appliquee` ou `rejetee`.
  TextColumn get etat => text().withDefault(const Constant('en_attente'))();
  IntColumn get tentatives => integer().withDefault(const Constant(0))();
  TextColumn get motif => text().nullable()();
  TextColumn get detail => text().nullable()();
}

/// Petites valeurs persistantes : curseur du pull, compteur des reçus, boutique, appareil.
@DataClassName('EntreeMeta')
class Meta extends Table {
  TextColumn get cle => text()();
  TextColumn get valeur => text()();

  @override
  Set<Column> get primaryKey => {cle};
}

@DriftDatabase(
  tables: [
    Categories,
    Unites,
    Produits,
    Clients,
    Fournisseurs,
    Membres,
    Operations,
    Meta,
  ],
)
class BaseLocale extends _$BaseLocale {
  BaseLocale([QueryExecutor? executeur]) : super(executeur ?? _ouvrir());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, de, vers) async {
      if (de < 2) {
        // Sprint 3 : clients, fournisseurs et membres. Le curseur repart de zéro pour les tirer.
        await m.createTable(clients);
        await m.createTable(fournisseurs);
        await m.createTable(membres);
        await (delete(meta)..where((x) => x.cle.equals('dernier_seq'))).go();
      }
      if (de == 2) {
        // Sprint 4 : début de la dette des clients ; on retire tout pour le recevoir.
        await m.addColumn(clients, clients.detteDepuis);
        await (delete(meta)..where((x) => x.cle.equals('dernier_seq'))).go();
      }
    },
  );

  static QueryExecutor _ouvrir() => driftDatabase(
    name: 'sugupredict',
    native: const DriftNativeOptions(
      databaseDirectory: getApplicationSupportDirectory,
    ),
  );

  // --- Méta ---------------------------------------------------------------------------------

  Future<String?> lireMeta(String cle) async => (await (select(
    meta,
  )..where((m) => m.cle.equals(cle))).getSingleOrNull())?.valeur;

  Future<void> ecrireMeta(String cle, String valeur) => into(meta)
      .insertOnConflictUpdate(MetaCompanion.insert(cle: cle, valeur: valeur));

  /// Vide les données d'une boutique (changement de boutique sur le téléphone).
  /// Les opérations en attente sont conservées : elles partiront à la prochaine connexion
  /// de leur auteur.
  Future<void> viderReferentiels() => transaction(() async {
    await delete(produits).go();
    await delete(categories).go();
    await delete(unites).go();
    await delete(clients).go();
    await delete(fournisseurs).go();
    await delete(membres).go();
    await (delete(meta)..where((m) => m.cle.isIn(['dernier_seq']))).go();
  });

  // --- Catalogue ----------------------------------------------------------------------------

  Stream<List<Categorie>> categoriesActives() =>
      (select(categories)
            ..where((c) => c.archive.equals(false))
            ..orderBy([
              (c) => OrderingTerm(expression: c.ordre),
              (c) => OrderingTerm(expression: c.nom),
            ]))
          .watch();

  Stream<List<Unite>> unitesActives() =>
      (select(unites)
            ..where((u) => u.archive.equals(false))
            ..orderBy([(u) => OrderingTerm(expression: u.libelle)]))
          .watch();

  /// Recherche locale par nom (sans accents) ou code-barres exact (SP-24).
  Stream<List<Produit>> rechercherProduits(
    String recherche, {
    int limite = 50,
  }) {
    final q = normaliserRecherche(recherche);
    final requete = select(produits)
      ..where((p) => p.archive.equals(false))
      ..orderBy([(p) => OrderingTerm(expression: p.nomRecherche)])
      ..limit(limite);
    if (q.isNotEmpty) {
      requete.where((p) => p.nomRecherche.contains(q) | p.codeBarres.equals(q));
    }
    return requete.watch();
  }

  /// SP-25 — Produit actif dont le code-barres est exactement [code].
  Future<Produit?> produitParCodeBarres(String code) =>
      (select(produits)
            ..where(
              (p) => p.archive.equals(false) & p.codeBarres.equals(code.trim()),
            )
            ..limit(1))
          .getSingleOrNull();

  Future<Produit?> produit(String id) =>
      (select(produits)..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<Unite?> unite(String id) =>
      (select(unites)..where((u) => u.id.equals(id))).getSingleOrNull();

  // --- Clients, fournisseurs, membres -------------------------------------------------------

  Stream<List<Client>> rechercherClients(String recherche) {
    final q = recherche.trim().toLowerCase();
    final requete = select(clients)
      ..where((c) => c.archive.equals(false))
      ..orderBy([(c) => OrderingTerm(expression: c.nom)])
      ..limit(50);
    if (q.isNotEmpty) {
      requete.where((c) => c.nom.lower().contains(q) | c.telephone.contains(q));
    }
    return requete.watch();
  }

  Future<Client?> client(String id) =>
      (select(clients)..where((c) => c.id.equals(id))).getSingleOrNull();

  Stream<List<Fournisseur>> fournisseursActifs() =>
      (select(fournisseurs)
            ..where((f) => f.archive.equals(false))
            ..orderBy([(f) => OrderingTerm(expression: f.nom)]))
          .watch();

  /// Gérants actifs ayant défini un PIN : ils peuvent autoriser une remise sur ce téléphone.
  Future<List<MembreLocal>> gerantsAvecPin() =>
      (select(membres)..where(
            (m) =>
                m.role.equals('gerant') &
                m.actif.equals(true) &
                m.pinEmpreinte.isNotNull(),
          ))
          .get();

  // --- File d'opérations --------------------------------------------------------------------

  Future<List<Operation>> operationsEnAttente(
    String membreId, {
    int limite = 50,
  }) =>
      (select(operations)
            ..where(
              (o) => o.etat.equals('en_attente') & o.membreId.equals(membreId),
            )
            ..orderBy([(o) => OrderingTerm(expression: o.sequence)])
            ..limit(limite))
          .get();

  /// Ventes enregistrées sur le téléphone et pas encore acceptées par le serveur.
  Stream<List<Operation>> ventesEnAttente() =>
      (select(operations)
            ..where(
              (o) =>
                  o.etat.equals('en_attente') &
                  o.type.equals('vente.enregistrer'),
            )
            ..orderBy([
              (o) =>
                  OrderingTerm(expression: o.sequence, mode: OrderingMode.desc),
            ]))
          .watch();

  /// Identifiants des ventes dont l'annulation attend l'envoi.
  Stream<Set<String>> annulationsEnAttente() =>
      (select(operations)..where(
            (o) => o.etat.equals('en_attente') & o.type.equals('vente.annuler'),
          ))
          .watch()
          .map(
            (ops) => {
              for (final o in ops)
                (jsonDecode(o.payload) as Map<String, dynamic>)['vente_id']
                    as String,
            },
          );

  /// Clients qui doivent de l'argent (SP-51).
  Stream<List<Client>> debiteurs({bool parAnciennete = false}) =>
      (select(clients)
            ..where((c) => c.solde.isBiggerThanValue(0))
            ..orderBy(
              parAnciennete
                  ? [
                      (c) => OrderingTerm(
                        expression: c.detteDepuis,
                        nulls: NullsOrder.last,
                      ),
                      (c) => OrderingTerm.desc(c.solde),
                    ]
                  : [(c) => OrderingTerm.desc(c.solde)],
            ))
          .watch();

  Stream<Client?> surveillerClient(String id) =>
      (select(clients)..where((c) => c.id.equals(id))).watchSingleOrNull();

  /// Tous les produits actifs, pour l'état du stock et l'inventaire.
  Stream<List<Produit>> produitsActifs() =>
      (select(produits)
            ..where((p) => p.archive.equals(false))
            ..orderBy([(p) => OrderingTerm(expression: p.nom)]))
          .watch();

  Stream<Produit?> surveillerProduit(String id) =>
      (select(produits)..where((p) => p.id.equals(id))).watchSingleOrNull();

  /// Opérations refusées par le serveur sur ce téléphone (SP-64).
  Stream<List<Operation>> operationsRejetees() =>
      (select(operations)
            ..where((o) => o.etat.equals('rejetee'))
            ..orderBy([(o) => OrderingTerm.desc(o.sequence)]))
          .watch();

  /// Dépenses saisies sur ce téléphone et pas encore envoyées.
  Stream<List<Operation>> depensesEnAttente() =>
      (select(operations)..where(
            (o) =>
                o.etat.equals('en_attente') &
                o.type.equals('depense.enregistrer'),
          ))
          .watch();

  Future<Map<String, String>> nomsProduits() async => {
    for (final p in await select(produits).get()) p.id: p.nom,
  };

  /// SP-101 — Compteurs des premiers pas, relus à chaque changement des tables.
  Stream<PremiersPas> premiersPas() =>
      customSelect(
        'SELECT '
        '(SELECT COUNT(*) FROM membres WHERE actif = 1) AS m, '
        '(SELECT COUNT(*) FROM produits WHERE archive = 0) AS p, '
        "(SELECT COUNT(*) FROM operations WHERE type = 'vente.enregistrer') AS v",
        readsFrom: {membres, produits, operations},
      ).watchSingle().map(
        (r) => PremiersPas(
          membresActifs: r.read<int>('m'),
          produits: r.read<int>('p'),
          ventes: r.read<int>('v'),
        ),
      );

  Stream<int> nombreEnAttente() {
    final n = operations.sequence.count();
    return (selectOnly(operations)
          ..addColumns([n])
          ..where(operations.etat.equals('en_attente')))
        .map((r) => r.read(n) ?? 0)
        .watchSingle();
  }
}

/// Même règle que le serveur (catalogue/texte.py) : minuscules, sans accents, espaces réduits.
String normaliserRecherche(String texte) {
  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'á': 'a',
    'ã': 'a',
    'ç': 'c',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'í': 'i',
    'ô': 'o',
    'ö': 'o',
    'ó': 'o',
    'õ': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ú': 'u',
    'ÿ': 'y',
    'ñ': 'n',
    'œ': 'oe',
    'æ': 'ae',
  };
  final minuscules = texte.toLowerCase();
  final b = StringBuffer();
  for (final r in minuscules.runes) {
    final c = String.fromCharCode(r);
    b.write(accents[c] ?? c);
  }
  return b
      .toString()
      .split(RegExp(r'\s+'))
      .where((m) => m.isNotEmpty)
      .join(' ');
}
