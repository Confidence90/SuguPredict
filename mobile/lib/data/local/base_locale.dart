import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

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

@DriftDatabase(tables: [Categories, Unites, Produits, Operations, Meta])
class BaseLocale extends _$BaseLocale {
  BaseLocale([QueryExecutor? executeur]) : super(executeur ?? _ouvrir());

  @override
  int get schemaVersion => 1;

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

  Future<Produit?> produit(String id) =>
      (select(produits)..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<Unite?> unite(String id) =>
      (select(unites)..where((u) => u.id.equals(id))).getSingleOrNull();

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
