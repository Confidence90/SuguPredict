// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'base_locale.dart';

// ignore_for_file: type=lint
class $CategoriesTable extends Categories
    with TableInfo<$CategoriesTable, Categorie> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nomMeta = const VerificationMeta('nom');
  @override
  late final GeneratedColumn<String> nom = GeneratedColumn<String>(
    'nom',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ordreMeta = const VerificationMeta('ordre');
  @override
  late final GeneratedColumn<int> ordre = GeneratedColumn<int>(
    'ordre',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _archiveMeta = const VerificationMeta(
    'archive',
  );
  @override
  late final GeneratedColumn<bool> archive = GeneratedColumn<bool>(
    'archive',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archive" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [id, nom, ordre, archive];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<Categorie> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('nom')) {
      context.handle(
        _nomMeta,
        nom.isAcceptableOrUnknown(data['nom']!, _nomMeta),
      );
    } else if (isInserting) {
      context.missing(_nomMeta);
    }
    if (data.containsKey('ordre')) {
      context.handle(
        _ordreMeta,
        ordre.isAcceptableOrUnknown(data['ordre']!, _ordreMeta),
      );
    }
    if (data.containsKey('archive')) {
      context.handle(
        _archiveMeta,
        archive.isAcceptableOrUnknown(data['archive']!, _archiveMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Categorie map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Categorie(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      nom: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nom'],
      )!,
      ordre: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ordre'],
      )!,
      archive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archive'],
      )!,
    );
  }

  @override
  $CategoriesTable createAlias(String alias) {
    return $CategoriesTable(attachedDatabase, alias);
  }
}

class Categorie extends DataClass implements Insertable<Categorie> {
  final String id;
  final String nom;
  final int ordre;
  final bool archive;
  const Categorie({
    required this.id,
    required this.nom,
    required this.ordre,
    required this.archive,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['nom'] = Variable<String>(nom);
    map['ordre'] = Variable<int>(ordre);
    map['archive'] = Variable<bool>(archive);
    return map;
  }

  CategoriesCompanion toCompanion(bool nullToAbsent) {
    return CategoriesCompanion(
      id: Value(id),
      nom: Value(nom),
      ordre: Value(ordre),
      archive: Value(archive),
    );
  }

  factory Categorie.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Categorie(
      id: serializer.fromJson<String>(json['id']),
      nom: serializer.fromJson<String>(json['nom']),
      ordre: serializer.fromJson<int>(json['ordre']),
      archive: serializer.fromJson<bool>(json['archive']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'nom': serializer.toJson<String>(nom),
      'ordre': serializer.toJson<int>(ordre),
      'archive': serializer.toJson<bool>(archive),
    };
  }

  Categorie copyWith({String? id, String? nom, int? ordre, bool? archive}) =>
      Categorie(
        id: id ?? this.id,
        nom: nom ?? this.nom,
        ordre: ordre ?? this.ordre,
        archive: archive ?? this.archive,
      );
  Categorie copyWithCompanion(CategoriesCompanion data) {
    return Categorie(
      id: data.id.present ? data.id.value : this.id,
      nom: data.nom.present ? data.nom.value : this.nom,
      ordre: data.ordre.present ? data.ordre.value : this.ordre,
      archive: data.archive.present ? data.archive.value : this.archive,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Categorie(')
          ..write('id: $id, ')
          ..write('nom: $nom, ')
          ..write('ordre: $ordre, ')
          ..write('archive: $archive')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, nom, ordre, archive);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Categorie &&
          other.id == this.id &&
          other.nom == this.nom &&
          other.ordre == this.ordre &&
          other.archive == this.archive);
}

class CategoriesCompanion extends UpdateCompanion<Categorie> {
  final Value<String> id;
  final Value<String> nom;
  final Value<int> ordre;
  final Value<bool> archive;
  final Value<int> rowid;
  const CategoriesCompanion({
    this.id = const Value.absent(),
    this.nom = const Value.absent(),
    this.ordre = const Value.absent(),
    this.archive = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CategoriesCompanion.insert({
    required String id,
    required String nom,
    this.ordre = const Value.absent(),
    this.archive = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       nom = Value(nom);
  static Insertable<Categorie> custom({
    Expression<String>? id,
    Expression<String>? nom,
    Expression<int>? ordre,
    Expression<bool>? archive,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (nom != null) 'nom': nom,
      if (ordre != null) 'ordre': ordre,
      if (archive != null) 'archive': archive,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CategoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? nom,
    Value<int>? ordre,
    Value<bool>? archive,
    Value<int>? rowid,
  }) {
    return CategoriesCompanion(
      id: id ?? this.id,
      nom: nom ?? this.nom,
      ordre: ordre ?? this.ordre,
      archive: archive ?? this.archive,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (nom.present) {
      map['nom'] = Variable<String>(nom.value);
    }
    if (ordre.present) {
      map['ordre'] = Variable<int>(ordre.value);
    }
    if (archive.present) {
      map['archive'] = Variable<bool>(archive.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoriesCompanion(')
          ..write('id: $id, ')
          ..write('nom: $nom, ')
          ..write('ordre: $ordre, ')
          ..write('archive: $archive, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UnitesTable extends Unites with TableInfo<$UnitesTable, Unite> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UnitesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _libelleMeta = const VerificationMeta(
    'libelle',
  );
  @override
  late final GeneratedColumn<String> libelle = GeneratedColumn<String>(
    'libelle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _decimaleMeta = const VerificationMeta(
    'decimale',
  );
  @override
  late final GeneratedColumn<bool> decimale = GeneratedColumn<bool>(
    'decimale',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("decimale" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _archiveMeta = const VerificationMeta(
    'archive',
  );
  @override
  late final GeneratedColumn<bool> archive = GeneratedColumn<bool>(
    'archive',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archive" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [id, code, libelle, decimale, archive];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'unites';
  @override
  VerificationContext validateIntegrity(
    Insertable<Unite> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('libelle')) {
      context.handle(
        _libelleMeta,
        libelle.isAcceptableOrUnknown(data['libelle']!, _libelleMeta),
      );
    } else if (isInserting) {
      context.missing(_libelleMeta);
    }
    if (data.containsKey('decimale')) {
      context.handle(
        _decimaleMeta,
        decimale.isAcceptableOrUnknown(data['decimale']!, _decimaleMeta),
      );
    }
    if (data.containsKey('archive')) {
      context.handle(
        _archiveMeta,
        archive.isAcceptableOrUnknown(data['archive']!, _archiveMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Unite map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Unite(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      libelle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}libelle'],
      )!,
      decimale: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}decimale'],
      )!,
      archive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archive'],
      )!,
    );
  }

  @override
  $UnitesTable createAlias(String alias) {
    return $UnitesTable(attachedDatabase, alias);
  }
}

class Unite extends DataClass implements Insertable<Unite> {
  final String id;
  final String code;
  final String libelle;
  final bool decimale;
  final bool archive;
  const Unite({
    required this.id,
    required this.code,
    required this.libelle,
    required this.decimale,
    required this.archive,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['code'] = Variable<String>(code);
    map['libelle'] = Variable<String>(libelle);
    map['decimale'] = Variable<bool>(decimale);
    map['archive'] = Variable<bool>(archive);
    return map;
  }

  UnitesCompanion toCompanion(bool nullToAbsent) {
    return UnitesCompanion(
      id: Value(id),
      code: Value(code),
      libelle: Value(libelle),
      decimale: Value(decimale),
      archive: Value(archive),
    );
  }

  factory Unite.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Unite(
      id: serializer.fromJson<String>(json['id']),
      code: serializer.fromJson<String>(json['code']),
      libelle: serializer.fromJson<String>(json['libelle']),
      decimale: serializer.fromJson<bool>(json['decimale']),
      archive: serializer.fromJson<bool>(json['archive']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'code': serializer.toJson<String>(code),
      'libelle': serializer.toJson<String>(libelle),
      'decimale': serializer.toJson<bool>(decimale),
      'archive': serializer.toJson<bool>(archive),
    };
  }

  Unite copyWith({
    String? id,
    String? code,
    String? libelle,
    bool? decimale,
    bool? archive,
  }) => Unite(
    id: id ?? this.id,
    code: code ?? this.code,
    libelle: libelle ?? this.libelle,
    decimale: decimale ?? this.decimale,
    archive: archive ?? this.archive,
  );
  Unite copyWithCompanion(UnitesCompanion data) {
    return Unite(
      id: data.id.present ? data.id.value : this.id,
      code: data.code.present ? data.code.value : this.code,
      libelle: data.libelle.present ? data.libelle.value : this.libelle,
      decimale: data.decimale.present ? data.decimale.value : this.decimale,
      archive: data.archive.present ? data.archive.value : this.archive,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Unite(')
          ..write('id: $id, ')
          ..write('code: $code, ')
          ..write('libelle: $libelle, ')
          ..write('decimale: $decimale, ')
          ..write('archive: $archive')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, code, libelle, decimale, archive);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Unite &&
          other.id == this.id &&
          other.code == this.code &&
          other.libelle == this.libelle &&
          other.decimale == this.decimale &&
          other.archive == this.archive);
}

class UnitesCompanion extends UpdateCompanion<Unite> {
  final Value<String> id;
  final Value<String> code;
  final Value<String> libelle;
  final Value<bool> decimale;
  final Value<bool> archive;
  final Value<int> rowid;
  const UnitesCompanion({
    this.id = const Value.absent(),
    this.code = const Value.absent(),
    this.libelle = const Value.absent(),
    this.decimale = const Value.absent(),
    this.archive = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UnitesCompanion.insert({
    required String id,
    required String code,
    required String libelle,
    this.decimale = const Value.absent(),
    this.archive = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       code = Value(code),
       libelle = Value(libelle);
  static Insertable<Unite> custom({
    Expression<String>? id,
    Expression<String>? code,
    Expression<String>? libelle,
    Expression<bool>? decimale,
    Expression<bool>? archive,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (code != null) 'code': code,
      if (libelle != null) 'libelle': libelle,
      if (decimale != null) 'decimale': decimale,
      if (archive != null) 'archive': archive,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UnitesCompanion copyWith({
    Value<String>? id,
    Value<String>? code,
    Value<String>? libelle,
    Value<bool>? decimale,
    Value<bool>? archive,
    Value<int>? rowid,
  }) {
    return UnitesCompanion(
      id: id ?? this.id,
      code: code ?? this.code,
      libelle: libelle ?? this.libelle,
      decimale: decimale ?? this.decimale,
      archive: archive ?? this.archive,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (libelle.present) {
      map['libelle'] = Variable<String>(libelle.value);
    }
    if (decimale.present) {
      map['decimale'] = Variable<bool>(decimale.value);
    }
    if (archive.present) {
      map['archive'] = Variable<bool>(archive.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UnitesCompanion(')
          ..write('id: $id, ')
          ..write('code: $code, ')
          ..write('libelle: $libelle, ')
          ..write('decimale: $decimale, ')
          ..write('archive: $archive, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ProduitsTable extends Produits with TableInfo<$ProduitsTable, Produit> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProduitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nomMeta = const VerificationMeta('nom');
  @override
  late final GeneratedColumn<String> nom = GeneratedColumn<String>(
    'nom',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nomRechercheMeta = const VerificationMeta(
    'nomRecherche',
  );
  @override
  late final GeneratedColumn<String> nomRecherche = GeneratedColumn<String>(
    'nom_recherche',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categorieIdMeta = const VerificationMeta(
    'categorieId',
  );
  @override
  late final GeneratedColumn<String> categorieId = GeneratedColumn<String>(
    'categorie_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _uniteIdMeta = const VerificationMeta(
    'uniteId',
  );
  @override
  late final GeneratedColumn<String> uniteId = GeneratedColumn<String>(
    'unite_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _codeBarresMeta = const VerificationMeta(
    'codeBarres',
  );
  @override
  late final GeneratedColumn<String> codeBarres = GeneratedColumn<String>(
    'code_barres',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _prixVenteMeta = const VerificationMeta(
    'prixVente',
  );
  @override
  late final GeneratedColumn<int> prixVente = GeneratedColumn<int>(
    'prix_vente',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _prixAchatMoyenMeta = const VerificationMeta(
    'prixAchatMoyen',
  );
  @override
  late final GeneratedColumn<int> prixAchatMoyen = GeneratedColumn<int>(
    'prix_achat_moyen',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _seuilMinimumMeta = const VerificationMeta(
    'seuilMinimum',
  );
  @override
  late final GeneratedColumn<int> seuilMinimum = GeneratedColumn<int>(
    'seuil_minimum',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _stockMeta = const VerificationMeta('stock');
  @override
  late final GeneratedColumn<int> stock = GeneratedColumn<int>(
    'stock',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _archiveMeta = const VerificationMeta(
    'archive',
  );
  @override
  late final GeneratedColumn<bool> archive = GeneratedColumn<bool>(
    'archive',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archive" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    nom,
    nomRecherche,
    categorieId,
    uniteId,
    codeBarres,
    prixVente,
    prixAchatMoyen,
    seuilMinimum,
    stock,
    archive,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'produits';
  @override
  VerificationContext validateIntegrity(
    Insertable<Produit> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('nom')) {
      context.handle(
        _nomMeta,
        nom.isAcceptableOrUnknown(data['nom']!, _nomMeta),
      );
    } else if (isInserting) {
      context.missing(_nomMeta);
    }
    if (data.containsKey('nom_recherche')) {
      context.handle(
        _nomRechercheMeta,
        nomRecherche.isAcceptableOrUnknown(
          data['nom_recherche']!,
          _nomRechercheMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_nomRechercheMeta);
    }
    if (data.containsKey('categorie_id')) {
      context.handle(
        _categorieIdMeta,
        categorieId.isAcceptableOrUnknown(
          data['categorie_id']!,
          _categorieIdMeta,
        ),
      );
    }
    if (data.containsKey('unite_id')) {
      context.handle(
        _uniteIdMeta,
        uniteId.isAcceptableOrUnknown(data['unite_id']!, _uniteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_uniteIdMeta);
    }
    if (data.containsKey('code_barres')) {
      context.handle(
        _codeBarresMeta,
        codeBarres.isAcceptableOrUnknown(data['code_barres']!, _codeBarresMeta),
      );
    }
    if (data.containsKey('prix_vente')) {
      context.handle(
        _prixVenteMeta,
        prixVente.isAcceptableOrUnknown(data['prix_vente']!, _prixVenteMeta),
      );
    } else if (isInserting) {
      context.missing(_prixVenteMeta);
    }
    if (data.containsKey('prix_achat_moyen')) {
      context.handle(
        _prixAchatMoyenMeta,
        prixAchatMoyen.isAcceptableOrUnknown(
          data['prix_achat_moyen']!,
          _prixAchatMoyenMeta,
        ),
      );
    }
    if (data.containsKey('seuil_minimum')) {
      context.handle(
        _seuilMinimumMeta,
        seuilMinimum.isAcceptableOrUnknown(
          data['seuil_minimum']!,
          _seuilMinimumMeta,
        ),
      );
    }
    if (data.containsKey('stock')) {
      context.handle(
        _stockMeta,
        stock.isAcceptableOrUnknown(data['stock']!, _stockMeta),
      );
    }
    if (data.containsKey('archive')) {
      context.handle(
        _archiveMeta,
        archive.isAcceptableOrUnknown(data['archive']!, _archiveMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Produit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Produit(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      nom: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nom'],
      )!,
      nomRecherche: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nom_recherche'],
      )!,
      categorieId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}categorie_id'],
      ),
      uniteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unite_id'],
      )!,
      codeBarres: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code_barres'],
      )!,
      prixVente: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}prix_vente'],
      )!,
      prixAchatMoyen: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}prix_achat_moyen'],
      )!,
      seuilMinimum: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seuil_minimum'],
      )!,
      stock: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stock'],
      )!,
      archive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archive'],
      )!,
    );
  }

  @override
  $ProduitsTable createAlias(String alias) {
    return $ProduitsTable(attachedDatabase, alias);
  }
}

class Produit extends DataClass implements Insertable<Produit> {
  final String id;
  final String nom;

  /// Minuscules sans accents, calculé par le serveur : la recherche locale s'en sert (SP-24).
  final String nomRecherche;
  final String? categorieId;
  final String uniteId;
  final String codeBarres;
  final int prixVente;
  final int prixAchatMoyen;
  final int seuilMinimum;

  /// Quantité en stock, en millièmes. Peut être négative (doc 04, « Stock négatif »).
  final int stock;
  final bool archive;
  const Produit({
    required this.id,
    required this.nom,
    required this.nomRecherche,
    this.categorieId,
    required this.uniteId,
    required this.codeBarres,
    required this.prixVente,
    required this.prixAchatMoyen,
    required this.seuilMinimum,
    required this.stock,
    required this.archive,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['nom'] = Variable<String>(nom);
    map['nom_recherche'] = Variable<String>(nomRecherche);
    if (!nullToAbsent || categorieId != null) {
      map['categorie_id'] = Variable<String>(categorieId);
    }
    map['unite_id'] = Variable<String>(uniteId);
    map['code_barres'] = Variable<String>(codeBarres);
    map['prix_vente'] = Variable<int>(prixVente);
    map['prix_achat_moyen'] = Variable<int>(prixAchatMoyen);
    map['seuil_minimum'] = Variable<int>(seuilMinimum);
    map['stock'] = Variable<int>(stock);
    map['archive'] = Variable<bool>(archive);
    return map;
  }

  ProduitsCompanion toCompanion(bool nullToAbsent) {
    return ProduitsCompanion(
      id: Value(id),
      nom: Value(nom),
      nomRecherche: Value(nomRecherche),
      categorieId: categorieId == null && nullToAbsent
          ? const Value.absent()
          : Value(categorieId),
      uniteId: Value(uniteId),
      codeBarres: Value(codeBarres),
      prixVente: Value(prixVente),
      prixAchatMoyen: Value(prixAchatMoyen),
      seuilMinimum: Value(seuilMinimum),
      stock: Value(stock),
      archive: Value(archive),
    );
  }

  factory Produit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Produit(
      id: serializer.fromJson<String>(json['id']),
      nom: serializer.fromJson<String>(json['nom']),
      nomRecherche: serializer.fromJson<String>(json['nomRecherche']),
      categorieId: serializer.fromJson<String?>(json['categorieId']),
      uniteId: serializer.fromJson<String>(json['uniteId']),
      codeBarres: serializer.fromJson<String>(json['codeBarres']),
      prixVente: serializer.fromJson<int>(json['prixVente']),
      prixAchatMoyen: serializer.fromJson<int>(json['prixAchatMoyen']),
      seuilMinimum: serializer.fromJson<int>(json['seuilMinimum']),
      stock: serializer.fromJson<int>(json['stock']),
      archive: serializer.fromJson<bool>(json['archive']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'nom': serializer.toJson<String>(nom),
      'nomRecherche': serializer.toJson<String>(nomRecherche),
      'categorieId': serializer.toJson<String?>(categorieId),
      'uniteId': serializer.toJson<String>(uniteId),
      'codeBarres': serializer.toJson<String>(codeBarres),
      'prixVente': serializer.toJson<int>(prixVente),
      'prixAchatMoyen': serializer.toJson<int>(prixAchatMoyen),
      'seuilMinimum': serializer.toJson<int>(seuilMinimum),
      'stock': serializer.toJson<int>(stock),
      'archive': serializer.toJson<bool>(archive),
    };
  }

  Produit copyWith({
    String? id,
    String? nom,
    String? nomRecherche,
    Value<String?> categorieId = const Value.absent(),
    String? uniteId,
    String? codeBarres,
    int? prixVente,
    int? prixAchatMoyen,
    int? seuilMinimum,
    int? stock,
    bool? archive,
  }) => Produit(
    id: id ?? this.id,
    nom: nom ?? this.nom,
    nomRecherche: nomRecherche ?? this.nomRecherche,
    categorieId: categorieId.present ? categorieId.value : this.categorieId,
    uniteId: uniteId ?? this.uniteId,
    codeBarres: codeBarres ?? this.codeBarres,
    prixVente: prixVente ?? this.prixVente,
    prixAchatMoyen: prixAchatMoyen ?? this.prixAchatMoyen,
    seuilMinimum: seuilMinimum ?? this.seuilMinimum,
    stock: stock ?? this.stock,
    archive: archive ?? this.archive,
  );
  Produit copyWithCompanion(ProduitsCompanion data) {
    return Produit(
      id: data.id.present ? data.id.value : this.id,
      nom: data.nom.present ? data.nom.value : this.nom,
      nomRecherche: data.nomRecherche.present
          ? data.nomRecherche.value
          : this.nomRecherche,
      categorieId: data.categorieId.present
          ? data.categorieId.value
          : this.categorieId,
      uniteId: data.uniteId.present ? data.uniteId.value : this.uniteId,
      codeBarres: data.codeBarres.present
          ? data.codeBarres.value
          : this.codeBarres,
      prixVente: data.prixVente.present ? data.prixVente.value : this.prixVente,
      prixAchatMoyen: data.prixAchatMoyen.present
          ? data.prixAchatMoyen.value
          : this.prixAchatMoyen,
      seuilMinimum: data.seuilMinimum.present
          ? data.seuilMinimum.value
          : this.seuilMinimum,
      stock: data.stock.present ? data.stock.value : this.stock,
      archive: data.archive.present ? data.archive.value : this.archive,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Produit(')
          ..write('id: $id, ')
          ..write('nom: $nom, ')
          ..write('nomRecherche: $nomRecherche, ')
          ..write('categorieId: $categorieId, ')
          ..write('uniteId: $uniteId, ')
          ..write('codeBarres: $codeBarres, ')
          ..write('prixVente: $prixVente, ')
          ..write('prixAchatMoyen: $prixAchatMoyen, ')
          ..write('seuilMinimum: $seuilMinimum, ')
          ..write('stock: $stock, ')
          ..write('archive: $archive')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    nom,
    nomRecherche,
    categorieId,
    uniteId,
    codeBarres,
    prixVente,
    prixAchatMoyen,
    seuilMinimum,
    stock,
    archive,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Produit &&
          other.id == this.id &&
          other.nom == this.nom &&
          other.nomRecherche == this.nomRecherche &&
          other.categorieId == this.categorieId &&
          other.uniteId == this.uniteId &&
          other.codeBarres == this.codeBarres &&
          other.prixVente == this.prixVente &&
          other.prixAchatMoyen == this.prixAchatMoyen &&
          other.seuilMinimum == this.seuilMinimum &&
          other.stock == this.stock &&
          other.archive == this.archive);
}

class ProduitsCompanion extends UpdateCompanion<Produit> {
  final Value<String> id;
  final Value<String> nom;
  final Value<String> nomRecherche;
  final Value<String?> categorieId;
  final Value<String> uniteId;
  final Value<String> codeBarres;
  final Value<int> prixVente;
  final Value<int> prixAchatMoyen;
  final Value<int> seuilMinimum;
  final Value<int> stock;
  final Value<bool> archive;
  final Value<int> rowid;
  const ProduitsCompanion({
    this.id = const Value.absent(),
    this.nom = const Value.absent(),
    this.nomRecherche = const Value.absent(),
    this.categorieId = const Value.absent(),
    this.uniteId = const Value.absent(),
    this.codeBarres = const Value.absent(),
    this.prixVente = const Value.absent(),
    this.prixAchatMoyen = const Value.absent(),
    this.seuilMinimum = const Value.absent(),
    this.stock = const Value.absent(),
    this.archive = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProduitsCompanion.insert({
    required String id,
    required String nom,
    required String nomRecherche,
    this.categorieId = const Value.absent(),
    required String uniteId,
    this.codeBarres = const Value.absent(),
    required int prixVente,
    this.prixAchatMoyen = const Value.absent(),
    this.seuilMinimum = const Value.absent(),
    this.stock = const Value.absent(),
    this.archive = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       nom = Value(nom),
       nomRecherche = Value(nomRecherche),
       uniteId = Value(uniteId),
       prixVente = Value(prixVente);
  static Insertable<Produit> custom({
    Expression<String>? id,
    Expression<String>? nom,
    Expression<String>? nomRecherche,
    Expression<String>? categorieId,
    Expression<String>? uniteId,
    Expression<String>? codeBarres,
    Expression<int>? prixVente,
    Expression<int>? prixAchatMoyen,
    Expression<int>? seuilMinimum,
    Expression<int>? stock,
    Expression<bool>? archive,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (nom != null) 'nom': nom,
      if (nomRecherche != null) 'nom_recherche': nomRecherche,
      if (categorieId != null) 'categorie_id': categorieId,
      if (uniteId != null) 'unite_id': uniteId,
      if (codeBarres != null) 'code_barres': codeBarres,
      if (prixVente != null) 'prix_vente': prixVente,
      if (prixAchatMoyen != null) 'prix_achat_moyen': prixAchatMoyen,
      if (seuilMinimum != null) 'seuil_minimum': seuilMinimum,
      if (stock != null) 'stock': stock,
      if (archive != null) 'archive': archive,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProduitsCompanion copyWith({
    Value<String>? id,
    Value<String>? nom,
    Value<String>? nomRecherche,
    Value<String?>? categorieId,
    Value<String>? uniteId,
    Value<String>? codeBarres,
    Value<int>? prixVente,
    Value<int>? prixAchatMoyen,
    Value<int>? seuilMinimum,
    Value<int>? stock,
    Value<bool>? archive,
    Value<int>? rowid,
  }) {
    return ProduitsCompanion(
      id: id ?? this.id,
      nom: nom ?? this.nom,
      nomRecherche: nomRecherche ?? this.nomRecherche,
      categorieId: categorieId ?? this.categorieId,
      uniteId: uniteId ?? this.uniteId,
      codeBarres: codeBarres ?? this.codeBarres,
      prixVente: prixVente ?? this.prixVente,
      prixAchatMoyen: prixAchatMoyen ?? this.prixAchatMoyen,
      seuilMinimum: seuilMinimum ?? this.seuilMinimum,
      stock: stock ?? this.stock,
      archive: archive ?? this.archive,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (nom.present) {
      map['nom'] = Variable<String>(nom.value);
    }
    if (nomRecherche.present) {
      map['nom_recherche'] = Variable<String>(nomRecherche.value);
    }
    if (categorieId.present) {
      map['categorie_id'] = Variable<String>(categorieId.value);
    }
    if (uniteId.present) {
      map['unite_id'] = Variable<String>(uniteId.value);
    }
    if (codeBarres.present) {
      map['code_barres'] = Variable<String>(codeBarres.value);
    }
    if (prixVente.present) {
      map['prix_vente'] = Variable<int>(prixVente.value);
    }
    if (prixAchatMoyen.present) {
      map['prix_achat_moyen'] = Variable<int>(prixAchatMoyen.value);
    }
    if (seuilMinimum.present) {
      map['seuil_minimum'] = Variable<int>(seuilMinimum.value);
    }
    if (stock.present) {
      map['stock'] = Variable<int>(stock.value);
    }
    if (archive.present) {
      map['archive'] = Variable<bool>(archive.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProduitsCompanion(')
          ..write('id: $id, ')
          ..write('nom: $nom, ')
          ..write('nomRecherche: $nomRecherche, ')
          ..write('categorieId: $categorieId, ')
          ..write('uniteId: $uniteId, ')
          ..write('codeBarres: $codeBarres, ')
          ..write('prixVente: $prixVente, ')
          ..write('prixAchatMoyen: $prixAchatMoyen, ')
          ..write('seuilMinimum: $seuilMinimum, ')
          ..write('stock: $stock, ')
          ..write('archive: $archive, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OperationsTable extends Operations
    with TableInfo<$OperationsTable, Operation> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OperationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _sequenceMeta = const VerificationMeta(
    'sequence',
  );
  @override
  late final GeneratedColumn<int> sequence = GeneratedColumn<int>(
    'sequence',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _opIdMeta = const VerificationMeta('opId');
  @override
  late final GeneratedColumn<String> opId = GeneratedColumn<String>(
    'op_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _membreIdMeta = const VerificationMeta(
    'membreId',
  );
  @override
  late final GeneratedColumn<String> membreId = GeneratedColumn<String>(
    'membre_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<DateTime> occurredAt = GeneratedColumn<DateTime>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _etatMeta = const VerificationMeta('etat');
  @override
  late final GeneratedColumn<String> etat = GeneratedColumn<String>(
    'etat',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('en_attente'),
  );
  static const VerificationMeta _tentativesMeta = const VerificationMeta(
    'tentatives',
  );
  @override
  late final GeneratedColumn<int> tentatives = GeneratedColumn<int>(
    'tentatives',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _motifMeta = const VerificationMeta('motif');
  @override
  late final GeneratedColumn<String> motif = GeneratedColumn<String>(
    'motif',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _detailMeta = const VerificationMeta('detail');
  @override
  late final GeneratedColumn<String> detail = GeneratedColumn<String>(
    'detail',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    sequence,
    opId,
    type,
    membreId,
    payload,
    occurredAt,
    etat,
    tentatives,
    motif,
    detail,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'operations';
  @override
  VerificationContext validateIntegrity(
    Insertable<Operation> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('sequence')) {
      context.handle(
        _sequenceMeta,
        sequence.isAcceptableOrUnknown(data['sequence']!, _sequenceMeta),
      );
    }
    if (data.containsKey('op_id')) {
      context.handle(
        _opIdMeta,
        opId.isAcceptableOrUnknown(data['op_id']!, _opIdMeta),
      );
    } else if (isInserting) {
      context.missing(_opIdMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('membre_id')) {
      context.handle(
        _membreIdMeta,
        membreId.isAcceptableOrUnknown(data['membre_id']!, _membreIdMeta),
      );
    } else if (isInserting) {
      context.missing(_membreIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('etat')) {
      context.handle(
        _etatMeta,
        etat.isAcceptableOrUnknown(data['etat']!, _etatMeta),
      );
    }
    if (data.containsKey('tentatives')) {
      context.handle(
        _tentativesMeta,
        tentatives.isAcceptableOrUnknown(data['tentatives']!, _tentativesMeta),
      );
    }
    if (data.containsKey('motif')) {
      context.handle(
        _motifMeta,
        motif.isAcceptableOrUnknown(data['motif']!, _motifMeta),
      );
    }
    if (data.containsKey('detail')) {
      context.handle(
        _detailMeta,
        detail.isAcceptableOrUnknown(data['detail']!, _detailMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {sequence};
  @override
  Operation map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Operation(
      sequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence'],
      )!,
      opId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}op_id'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      membreId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}membre_id'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}occurred_at'],
      )!,
      etat: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}etat'],
      )!,
      tentatives: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tentatives'],
      )!,
      motif: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}motif'],
      ),
      detail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}detail'],
      ),
    );
  }

  @override
  $OperationsTable createAlias(String alias) {
    return $OperationsTable(attachedDatabase, alias);
  }
}

class Operation extends DataClass implements Insertable<Operation> {
  final int sequence;
  final String opId;
  final String type;
  final String membreId;

  /// JSON complet de l'opération, tel qu'envoyé à /sync/push.
  final String payload;
  final DateTime occurredAt;

  /// `en_attente`, `appliquee` ou `rejetee`.
  final String etat;
  final int tentatives;
  final String? motif;
  final String? detail;
  const Operation({
    required this.sequence,
    required this.opId,
    required this.type,
    required this.membreId,
    required this.payload,
    required this.occurredAt,
    required this.etat,
    required this.tentatives,
    this.motif,
    this.detail,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['sequence'] = Variable<int>(sequence);
    map['op_id'] = Variable<String>(opId);
    map['type'] = Variable<String>(type);
    map['membre_id'] = Variable<String>(membreId);
    map['payload'] = Variable<String>(payload);
    map['occurred_at'] = Variable<DateTime>(occurredAt);
    map['etat'] = Variable<String>(etat);
    map['tentatives'] = Variable<int>(tentatives);
    if (!nullToAbsent || motif != null) {
      map['motif'] = Variable<String>(motif);
    }
    if (!nullToAbsent || detail != null) {
      map['detail'] = Variable<String>(detail);
    }
    return map;
  }

  OperationsCompanion toCompanion(bool nullToAbsent) {
    return OperationsCompanion(
      sequence: Value(sequence),
      opId: Value(opId),
      type: Value(type),
      membreId: Value(membreId),
      payload: Value(payload),
      occurredAt: Value(occurredAt),
      etat: Value(etat),
      tentatives: Value(tentatives),
      motif: motif == null && nullToAbsent
          ? const Value.absent()
          : Value(motif),
      detail: detail == null && nullToAbsent
          ? const Value.absent()
          : Value(detail),
    );
  }

  factory Operation.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Operation(
      sequence: serializer.fromJson<int>(json['sequence']),
      opId: serializer.fromJson<String>(json['opId']),
      type: serializer.fromJson<String>(json['type']),
      membreId: serializer.fromJson<String>(json['membreId']),
      payload: serializer.fromJson<String>(json['payload']),
      occurredAt: serializer.fromJson<DateTime>(json['occurredAt']),
      etat: serializer.fromJson<String>(json['etat']),
      tentatives: serializer.fromJson<int>(json['tentatives']),
      motif: serializer.fromJson<String?>(json['motif']),
      detail: serializer.fromJson<String?>(json['detail']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'sequence': serializer.toJson<int>(sequence),
      'opId': serializer.toJson<String>(opId),
      'type': serializer.toJson<String>(type),
      'membreId': serializer.toJson<String>(membreId),
      'payload': serializer.toJson<String>(payload),
      'occurredAt': serializer.toJson<DateTime>(occurredAt),
      'etat': serializer.toJson<String>(etat),
      'tentatives': serializer.toJson<int>(tentatives),
      'motif': serializer.toJson<String?>(motif),
      'detail': serializer.toJson<String?>(detail),
    };
  }

  Operation copyWith({
    int? sequence,
    String? opId,
    String? type,
    String? membreId,
    String? payload,
    DateTime? occurredAt,
    String? etat,
    int? tentatives,
    Value<String?> motif = const Value.absent(),
    Value<String?> detail = const Value.absent(),
  }) => Operation(
    sequence: sequence ?? this.sequence,
    opId: opId ?? this.opId,
    type: type ?? this.type,
    membreId: membreId ?? this.membreId,
    payload: payload ?? this.payload,
    occurredAt: occurredAt ?? this.occurredAt,
    etat: etat ?? this.etat,
    tentatives: tentatives ?? this.tentatives,
    motif: motif.present ? motif.value : this.motif,
    detail: detail.present ? detail.value : this.detail,
  );
  Operation copyWithCompanion(OperationsCompanion data) {
    return Operation(
      sequence: data.sequence.present ? data.sequence.value : this.sequence,
      opId: data.opId.present ? data.opId.value : this.opId,
      type: data.type.present ? data.type.value : this.type,
      membreId: data.membreId.present ? data.membreId.value : this.membreId,
      payload: data.payload.present ? data.payload.value : this.payload,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      etat: data.etat.present ? data.etat.value : this.etat,
      tentatives: data.tentatives.present
          ? data.tentatives.value
          : this.tentatives,
      motif: data.motif.present ? data.motif.value : this.motif,
      detail: data.detail.present ? data.detail.value : this.detail,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Operation(')
          ..write('sequence: $sequence, ')
          ..write('opId: $opId, ')
          ..write('type: $type, ')
          ..write('membreId: $membreId, ')
          ..write('payload: $payload, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('etat: $etat, ')
          ..write('tentatives: $tentatives, ')
          ..write('motif: $motif, ')
          ..write('detail: $detail')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    sequence,
    opId,
    type,
    membreId,
    payload,
    occurredAt,
    etat,
    tentatives,
    motif,
    detail,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Operation &&
          other.sequence == this.sequence &&
          other.opId == this.opId &&
          other.type == this.type &&
          other.membreId == this.membreId &&
          other.payload == this.payload &&
          other.occurredAt == this.occurredAt &&
          other.etat == this.etat &&
          other.tentatives == this.tentatives &&
          other.motif == this.motif &&
          other.detail == this.detail);
}

class OperationsCompanion extends UpdateCompanion<Operation> {
  final Value<int> sequence;
  final Value<String> opId;
  final Value<String> type;
  final Value<String> membreId;
  final Value<String> payload;
  final Value<DateTime> occurredAt;
  final Value<String> etat;
  final Value<int> tentatives;
  final Value<String?> motif;
  final Value<String?> detail;
  const OperationsCompanion({
    this.sequence = const Value.absent(),
    this.opId = const Value.absent(),
    this.type = const Value.absent(),
    this.membreId = const Value.absent(),
    this.payload = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.etat = const Value.absent(),
    this.tentatives = const Value.absent(),
    this.motif = const Value.absent(),
    this.detail = const Value.absent(),
  });
  OperationsCompanion.insert({
    this.sequence = const Value.absent(),
    required String opId,
    required String type,
    required String membreId,
    required String payload,
    required DateTime occurredAt,
    this.etat = const Value.absent(),
    this.tentatives = const Value.absent(),
    this.motif = const Value.absent(),
    this.detail = const Value.absent(),
  }) : opId = Value(opId),
       type = Value(type),
       membreId = Value(membreId),
       payload = Value(payload),
       occurredAt = Value(occurredAt);
  static Insertable<Operation> custom({
    Expression<int>? sequence,
    Expression<String>? opId,
    Expression<String>? type,
    Expression<String>? membreId,
    Expression<String>? payload,
    Expression<DateTime>? occurredAt,
    Expression<String>? etat,
    Expression<int>? tentatives,
    Expression<String>? motif,
    Expression<String>? detail,
  }) {
    return RawValuesInsertable({
      if (sequence != null) 'sequence': sequence,
      if (opId != null) 'op_id': opId,
      if (type != null) 'type': type,
      if (membreId != null) 'membre_id': membreId,
      if (payload != null) 'payload': payload,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (etat != null) 'etat': etat,
      if (tentatives != null) 'tentatives': tentatives,
      if (motif != null) 'motif': motif,
      if (detail != null) 'detail': detail,
    });
  }

  OperationsCompanion copyWith({
    Value<int>? sequence,
    Value<String>? opId,
    Value<String>? type,
    Value<String>? membreId,
    Value<String>? payload,
    Value<DateTime>? occurredAt,
    Value<String>? etat,
    Value<int>? tentatives,
    Value<String?>? motif,
    Value<String?>? detail,
  }) {
    return OperationsCompanion(
      sequence: sequence ?? this.sequence,
      opId: opId ?? this.opId,
      type: type ?? this.type,
      membreId: membreId ?? this.membreId,
      payload: payload ?? this.payload,
      occurredAt: occurredAt ?? this.occurredAt,
      etat: etat ?? this.etat,
      tentatives: tentatives ?? this.tentatives,
      motif: motif ?? this.motif,
      detail: detail ?? this.detail,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (sequence.present) {
      map['sequence'] = Variable<int>(sequence.value);
    }
    if (opId.present) {
      map['op_id'] = Variable<String>(opId.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (membreId.present) {
      map['membre_id'] = Variable<String>(membreId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<DateTime>(occurredAt.value);
    }
    if (etat.present) {
      map['etat'] = Variable<String>(etat.value);
    }
    if (tentatives.present) {
      map['tentatives'] = Variable<int>(tentatives.value);
    }
    if (motif.present) {
      map['motif'] = Variable<String>(motif.value);
    }
    if (detail.present) {
      map['detail'] = Variable<String>(detail.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OperationsCompanion(')
          ..write('sequence: $sequence, ')
          ..write('opId: $opId, ')
          ..write('type: $type, ')
          ..write('membreId: $membreId, ')
          ..write('payload: $payload, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('etat: $etat, ')
          ..write('tentatives: $tentatives, ')
          ..write('motif: $motif, ')
          ..write('detail: $detail')
          ..write(')'))
        .toString();
  }
}

class $MetaTable extends Meta with TableInfo<$MetaTable, EntreeMeta> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cleMeta = const VerificationMeta('cle');
  @override
  late final GeneratedColumn<String> cle = GeneratedColumn<String>(
    'cle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valeurMeta = const VerificationMeta('valeur');
  @override
  late final GeneratedColumn<String> valeur = GeneratedColumn<String>(
    'valeur',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [cle, valeur];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntreeMeta> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cle')) {
      context.handle(
        _cleMeta,
        cle.isAcceptableOrUnknown(data['cle']!, _cleMeta),
      );
    } else if (isInserting) {
      context.missing(_cleMeta);
    }
    if (data.containsKey('valeur')) {
      context.handle(
        _valeurMeta,
        valeur.isAcceptableOrUnknown(data['valeur']!, _valeurMeta),
      );
    } else if (isInserting) {
      context.missing(_valeurMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cle};
  @override
  EntreeMeta map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntreeMeta(
      cle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cle'],
      )!,
      valeur: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}valeur'],
      )!,
    );
  }

  @override
  $MetaTable createAlias(String alias) {
    return $MetaTable(attachedDatabase, alias);
  }
}

class EntreeMeta extends DataClass implements Insertable<EntreeMeta> {
  final String cle;
  final String valeur;
  const EntreeMeta({required this.cle, required this.valeur});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cle'] = Variable<String>(cle);
    map['valeur'] = Variable<String>(valeur);
    return map;
  }

  MetaCompanion toCompanion(bool nullToAbsent) {
    return MetaCompanion(cle: Value(cle), valeur: Value(valeur));
  }

  factory EntreeMeta.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntreeMeta(
      cle: serializer.fromJson<String>(json['cle']),
      valeur: serializer.fromJson<String>(json['valeur']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cle': serializer.toJson<String>(cle),
      'valeur': serializer.toJson<String>(valeur),
    };
  }

  EntreeMeta copyWith({String? cle, String? valeur}) =>
      EntreeMeta(cle: cle ?? this.cle, valeur: valeur ?? this.valeur);
  EntreeMeta copyWithCompanion(MetaCompanion data) {
    return EntreeMeta(
      cle: data.cle.present ? data.cle.value : this.cle,
      valeur: data.valeur.present ? data.valeur.value : this.valeur,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntreeMeta(')
          ..write('cle: $cle, ')
          ..write('valeur: $valeur')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(cle, valeur);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntreeMeta &&
          other.cle == this.cle &&
          other.valeur == this.valeur);
}

class MetaCompanion extends UpdateCompanion<EntreeMeta> {
  final Value<String> cle;
  final Value<String> valeur;
  final Value<int> rowid;
  const MetaCompanion({
    this.cle = const Value.absent(),
    this.valeur = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MetaCompanion.insert({
    required String cle,
    required String valeur,
    this.rowid = const Value.absent(),
  }) : cle = Value(cle),
       valeur = Value(valeur);
  static Insertable<EntreeMeta> custom({
    Expression<String>? cle,
    Expression<String>? valeur,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cle != null) 'cle': cle,
      if (valeur != null) 'valeur': valeur,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MetaCompanion copyWith({
    Value<String>? cle,
    Value<String>? valeur,
    Value<int>? rowid,
  }) {
    return MetaCompanion(
      cle: cle ?? this.cle,
      valeur: valeur ?? this.valeur,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cle.present) {
      map['cle'] = Variable<String>(cle.value);
    }
    if (valeur.present) {
      map['valeur'] = Variable<String>(valeur.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetaCompanion(')
          ..write('cle: $cle, ')
          ..write('valeur: $valeur, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$BaseLocale extends GeneratedDatabase {
  _$BaseLocale(QueryExecutor e) : super(e);
  $BaseLocaleManager get managers => $BaseLocaleManager(this);
  late final $CategoriesTable categories = $CategoriesTable(this);
  late final $UnitesTable unites = $UnitesTable(this);
  late final $ProduitsTable produits = $ProduitsTable(this);
  late final $OperationsTable operations = $OperationsTable(this);
  late final $MetaTable meta = $MetaTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    categories,
    unites,
    produits,
    operations,
    meta,
  ];
}

typedef $$CategoriesTableCreateCompanionBuilder = CategoriesCompanion Function({
  required String id,
  required String nom,
  Value<int> ordre,
  Value<bool> archive,
  Value<int> rowid,
});
typedef $$CategoriesTableUpdateCompanionBuilder = CategoriesCompanion Function({
  Value<String> id,
  Value<String> nom,
  Value<int> ordre,
  Value<bool> archive,
  Value<int> rowid,
});

class $$CategoriesTableFilterComposer
    extends Composer<_$BaseLocale, $CategoriesTable> {
  $$CategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nom => $composableBuilder(
    column: $table.nom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ordre => $composableBuilder(
    column: $table.ordre,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archive => $composableBuilder(
    column: $table.archive,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CategoriesTableOrderingComposer
    extends Composer<_$BaseLocale, $CategoriesTable> {
  $$CategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nom => $composableBuilder(
    column: $table.nom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ordre => $composableBuilder(
    column: $table.ordre,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archive => $composableBuilder(
    column: $table.archive,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CategoriesTableAnnotationComposer
    extends Composer<_$BaseLocale, $CategoriesTable> {
  $$CategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get nom =>
      $composableBuilder(column: $table.nom, builder: (column) => column);

  GeneratedColumn<int> get ordre =>
      $composableBuilder(column: $table.ordre, builder: (column) => column);

  GeneratedColumn<bool> get archive =>
      $composableBuilder(column: $table.archive, builder: (column) => column);
}

class $$CategoriesTableTableManager
    extends
        RootTableManager<
          _$BaseLocale,
          $CategoriesTable,
          Categorie,
          $$CategoriesTableFilterComposer,
          $$CategoriesTableOrderingComposer,
          $$CategoriesTableAnnotationComposer,
          $$CategoriesTableCreateCompanionBuilder,
          $$CategoriesTableUpdateCompanionBuilder,
          (
            Categorie,
            BaseReferences<_$BaseLocale, $CategoriesTable, Categorie>,
          ),
          Categorie,
          PrefetchHooks Function()
        > {
  $$CategoriesTableTableManager(_$BaseLocale db, $CategoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> nom = const Value.absent(),
                Value<int> ordre = const Value.absent(),
                Value<bool> archive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoriesCompanion(
                id: id,
                nom: nom,
                ordre: ordre,
                archive: archive,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String nom,
                Value<int> ordre = const Value.absent(),
                Value<bool> archive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoriesCompanion.insert(
                id: id,
                nom: nom,
                ordre: ordre,
                archive: archive,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CategoriesTable, Categorie>(table),
                  BaseReferences<_$BaseLocale, $CategoriesTable, Categorie>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CategoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocale,
      $CategoriesTable,
      Categorie,
      $$CategoriesTableFilterComposer,
      $$CategoriesTableOrderingComposer,
      $$CategoriesTableAnnotationComposer,
      $$CategoriesTableCreateCompanionBuilder,
      $$CategoriesTableUpdateCompanionBuilder,
      (Categorie, BaseReferences<_$BaseLocale, $CategoriesTable, Categorie>),
      Categorie,
      PrefetchHooks Function()
    >;
typedef $$UnitesTableCreateCompanionBuilder = UnitesCompanion Function({
  required String id,
  required String code,
  required String libelle,
  Value<bool> decimale,
  Value<bool> archive,
  Value<int> rowid,
});
typedef $$UnitesTableUpdateCompanionBuilder = UnitesCompanion Function({
  Value<String> id,
  Value<String> code,
  Value<String> libelle,
  Value<bool> decimale,
  Value<bool> archive,
  Value<int> rowid,
});

class $$UnitesTableFilterComposer extends Composer<_$BaseLocale, $UnitesTable> {
  $$UnitesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get libelle => $composableBuilder(
    column: $table.libelle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get decimale => $composableBuilder(
    column: $table.decimale,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archive => $composableBuilder(
    column: $table.archive,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UnitesTableOrderingComposer
    extends Composer<_$BaseLocale, $UnitesTable> {
  $$UnitesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get libelle => $composableBuilder(
    column: $table.libelle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get decimale => $composableBuilder(
    column: $table.decimale,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archive => $composableBuilder(
    column: $table.archive,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UnitesTableAnnotationComposer
    extends Composer<_$BaseLocale, $UnitesTable> {
  $$UnitesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<String> get libelle =>
      $composableBuilder(column: $table.libelle, builder: (column) => column);

  GeneratedColumn<bool> get decimale =>
      $composableBuilder(column: $table.decimale, builder: (column) => column);

  GeneratedColumn<bool> get archive =>
      $composableBuilder(column: $table.archive, builder: (column) => column);
}

class $$UnitesTableTableManager
    extends
        RootTableManager<
          _$BaseLocale,
          $UnitesTable,
          Unite,
          $$UnitesTableFilterComposer,
          $$UnitesTableOrderingComposer,
          $$UnitesTableAnnotationComposer,
          $$UnitesTableCreateCompanionBuilder,
          $$UnitesTableUpdateCompanionBuilder,
          (Unite, BaseReferences<_$BaseLocale, $UnitesTable, Unite>),
          Unite,
          PrefetchHooks Function()
        > {
  $$UnitesTableTableManager(_$BaseLocale db, $UnitesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UnitesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UnitesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UnitesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> code = const Value.absent(),
                Value<String> libelle = const Value.absent(),
                Value<bool> decimale = const Value.absent(),
                Value<bool> archive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UnitesCompanion(
                id: id,
                code: code,
                libelle: libelle,
                decimale: decimale,
                archive: archive,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String code,
                required String libelle,
                Value<bool> decimale = const Value.absent(),
                Value<bool> archive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UnitesCompanion.insert(
                id: id,
                code: code,
                libelle: libelle,
                decimale: decimale,
                archive: archive,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UnitesTable, Unite>(table),
                  BaseReferences<_$BaseLocale, $UnitesTable, Unite>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UnitesTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocale,
      $UnitesTable,
      Unite,
      $$UnitesTableFilterComposer,
      $$UnitesTableOrderingComposer,
      $$UnitesTableAnnotationComposer,
      $$UnitesTableCreateCompanionBuilder,
      $$UnitesTableUpdateCompanionBuilder,
      (Unite, BaseReferences<_$BaseLocale, $UnitesTable, Unite>),
      Unite,
      PrefetchHooks Function()
    >;
typedef $$ProduitsTableCreateCompanionBuilder = ProduitsCompanion Function({
  required String id,
  required String nom,
  required String nomRecherche,
  Value<String?> categorieId,
  required String uniteId,
  Value<String> codeBarres,
  required int prixVente,
  Value<int> prixAchatMoyen,
  Value<int> seuilMinimum,
  Value<int> stock,
  Value<bool> archive,
  Value<int> rowid,
});
typedef $$ProduitsTableUpdateCompanionBuilder = ProduitsCompanion Function({
  Value<String> id,
  Value<String> nom,
  Value<String> nomRecherche,
  Value<String?> categorieId,
  Value<String> uniteId,
  Value<String> codeBarres,
  Value<int> prixVente,
  Value<int> prixAchatMoyen,
  Value<int> seuilMinimum,
  Value<int> stock,
  Value<bool> archive,
  Value<int> rowid,
});

class $$ProduitsTableFilterComposer
    extends Composer<_$BaseLocale, $ProduitsTable> {
  $$ProduitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nom => $composableBuilder(
    column: $table.nom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nomRecherche => $composableBuilder(
    column: $table.nomRecherche,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categorieId => $composableBuilder(
    column: $table.categorieId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uniteId => $composableBuilder(
    column: $table.uniteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get codeBarres => $composableBuilder(
    column: $table.codeBarres,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get prixVente => $composableBuilder(
    column: $table.prixVente,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get prixAchatMoyen => $composableBuilder(
    column: $table.prixAchatMoyen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seuilMinimum => $composableBuilder(
    column: $table.seuilMinimum,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stock => $composableBuilder(
    column: $table.stock,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archive => $composableBuilder(
    column: $table.archive,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ProduitsTableOrderingComposer
    extends Composer<_$BaseLocale, $ProduitsTable> {
  $$ProduitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nom => $composableBuilder(
    column: $table.nom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nomRecherche => $composableBuilder(
    column: $table.nomRecherche,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categorieId => $composableBuilder(
    column: $table.categorieId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uniteId => $composableBuilder(
    column: $table.uniteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get codeBarres => $composableBuilder(
    column: $table.codeBarres,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get prixVente => $composableBuilder(
    column: $table.prixVente,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get prixAchatMoyen => $composableBuilder(
    column: $table.prixAchatMoyen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seuilMinimum => $composableBuilder(
    column: $table.seuilMinimum,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stock => $composableBuilder(
    column: $table.stock,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archive => $composableBuilder(
    column: $table.archive,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProduitsTableAnnotationComposer
    extends Composer<_$BaseLocale, $ProduitsTable> {
  $$ProduitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get nom =>
      $composableBuilder(column: $table.nom, builder: (column) => column);

  GeneratedColumn<String> get nomRecherche => $composableBuilder(
    column: $table.nomRecherche,
    builder: (column) => column,
  );

  GeneratedColumn<String> get categorieId => $composableBuilder(
    column: $table.categorieId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get uniteId =>
      $composableBuilder(column: $table.uniteId, builder: (column) => column);

  GeneratedColumn<String> get codeBarres => $composableBuilder(
    column: $table.codeBarres,
    builder: (column) => column,
  );

  GeneratedColumn<int> get prixVente =>
      $composableBuilder(column: $table.prixVente, builder: (column) => column);

  GeneratedColumn<int> get prixAchatMoyen => $composableBuilder(
    column: $table.prixAchatMoyen,
    builder: (column) => column,
  );

  GeneratedColumn<int> get seuilMinimum => $composableBuilder(
    column: $table.seuilMinimum,
    builder: (column) => column,
  );

  GeneratedColumn<int> get stock =>
      $composableBuilder(column: $table.stock, builder: (column) => column);

  GeneratedColumn<bool> get archive =>
      $composableBuilder(column: $table.archive, builder: (column) => column);
}

class $$ProduitsTableTableManager
    extends
        RootTableManager<
          _$BaseLocale,
          $ProduitsTable,
          Produit,
          $$ProduitsTableFilterComposer,
          $$ProduitsTableOrderingComposer,
          $$ProduitsTableAnnotationComposer,
          $$ProduitsTableCreateCompanionBuilder,
          $$ProduitsTableUpdateCompanionBuilder,
          (Produit, BaseReferences<_$BaseLocale, $ProduitsTable, Produit>),
          Produit,
          PrefetchHooks Function()
        > {
  $$ProduitsTableTableManager(_$BaseLocale db, $ProduitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProduitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProduitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProduitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> nom = const Value.absent(),
                Value<String> nomRecherche = const Value.absent(),
                Value<String?> categorieId = const Value.absent(),
                Value<String> uniteId = const Value.absent(),
                Value<String> codeBarres = const Value.absent(),
                Value<int> prixVente = const Value.absent(),
                Value<int> prixAchatMoyen = const Value.absent(),
                Value<int> seuilMinimum = const Value.absent(),
                Value<int> stock = const Value.absent(),
                Value<bool> archive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProduitsCompanion(
                id: id,
                nom: nom,
                nomRecherche: nomRecherche,
                categorieId: categorieId,
                uniteId: uniteId,
                codeBarres: codeBarres,
                prixVente: prixVente,
                prixAchatMoyen: prixAchatMoyen,
                seuilMinimum: seuilMinimum,
                stock: stock,
                archive: archive,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String nom,
                required String nomRecherche,
                Value<String?> categorieId = const Value.absent(),
                required String uniteId,
                Value<String> codeBarres = const Value.absent(),
                required int prixVente,
                Value<int> prixAchatMoyen = const Value.absent(),
                Value<int> seuilMinimum = const Value.absent(),
                Value<int> stock = const Value.absent(),
                Value<bool> archive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProduitsCompanion.insert(
                id: id,
                nom: nom,
                nomRecherche: nomRecherche,
                categorieId: categorieId,
                uniteId: uniteId,
                codeBarres: codeBarres,
                prixVente: prixVente,
                prixAchatMoyen: prixAchatMoyen,
                seuilMinimum: seuilMinimum,
                stock: stock,
                archive: archive,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProduitsTable, Produit>(table),
                  BaseReferences<_$BaseLocale, $ProduitsTable, Produit>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProduitsTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocale,
      $ProduitsTable,
      Produit,
      $$ProduitsTableFilterComposer,
      $$ProduitsTableOrderingComposer,
      $$ProduitsTableAnnotationComposer,
      $$ProduitsTableCreateCompanionBuilder,
      $$ProduitsTableUpdateCompanionBuilder,
      (Produit, BaseReferences<_$BaseLocale, $ProduitsTable, Produit>),
      Produit,
      PrefetchHooks Function()
    >;
typedef $$OperationsTableCreateCompanionBuilder = OperationsCompanion Function({
  Value<int> sequence,
  required String opId,
  required String type,
  required String membreId,
  required String payload,
  required DateTime occurredAt,
  Value<String> etat,
  Value<int> tentatives,
  Value<String?> motif,
  Value<String?> detail,
});
typedef $$OperationsTableUpdateCompanionBuilder = OperationsCompanion Function({
  Value<int> sequence,
  Value<String> opId,
  Value<String> type,
  Value<String> membreId,
  Value<String> payload,
  Value<DateTime> occurredAt,
  Value<String> etat,
  Value<int> tentatives,
  Value<String?> motif,
  Value<String?> detail,
});

class $$OperationsTableFilterComposer
    extends Composer<_$BaseLocale, $OperationsTable> {
  $$OperationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get opId => $composableBuilder(
    column: $table.opId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get membreId => $composableBuilder(
    column: $table.membreId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get etat => $composableBuilder(
    column: $table.etat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get tentatives => $composableBuilder(
    column: $table.tentatives,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get motif => $composableBuilder(
    column: $table.motif,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get detail => $composableBuilder(
    column: $table.detail,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OperationsTableOrderingComposer
    extends Composer<_$BaseLocale, $OperationsTable> {
  $$OperationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get opId => $composableBuilder(
    column: $table.opId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get membreId => $composableBuilder(
    column: $table.membreId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get etat => $composableBuilder(
    column: $table.etat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get tentatives => $composableBuilder(
    column: $table.tentatives,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get motif => $composableBuilder(
    column: $table.motif,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get detail => $composableBuilder(
    column: $table.detail,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OperationsTableAnnotationComposer
    extends Composer<_$BaseLocale, $OperationsTable> {
  $$OperationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => column);

  GeneratedColumn<String> get opId =>
      $composableBuilder(column: $table.opId, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get membreId =>
      $composableBuilder(column: $table.membreId, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get etat =>
      $composableBuilder(column: $table.etat, builder: (column) => column);

  GeneratedColumn<int> get tentatives => $composableBuilder(
    column: $table.tentatives,
    builder: (column) => column,
  );

  GeneratedColumn<String> get motif =>
      $composableBuilder(column: $table.motif, builder: (column) => column);

  GeneratedColumn<String> get detail =>
      $composableBuilder(column: $table.detail, builder: (column) => column);
}

class $$OperationsTableTableManager
    extends
        RootTableManager<
          _$BaseLocale,
          $OperationsTable,
          Operation,
          $$OperationsTableFilterComposer,
          $$OperationsTableOrderingComposer,
          $$OperationsTableAnnotationComposer,
          $$OperationsTableCreateCompanionBuilder,
          $$OperationsTableUpdateCompanionBuilder,
          (
            Operation,
            BaseReferences<_$BaseLocale, $OperationsTable, Operation>,
          ),
          Operation,
          PrefetchHooks Function()
        > {
  $$OperationsTableTableManager(_$BaseLocale db, $OperationsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OperationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OperationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OperationsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> sequence = const Value.absent(),
                Value<String> opId = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> membreId = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> occurredAt = const Value.absent(),
                Value<String> etat = const Value.absent(),
                Value<int> tentatives = const Value.absent(),
                Value<String?> motif = const Value.absent(),
                Value<String?> detail = const Value.absent(),
              }) => OperationsCompanion(
                sequence: sequence,
                opId: opId,
                type: type,
                membreId: membreId,
                payload: payload,
                occurredAt: occurredAt,
                etat: etat,
                tentatives: tentatives,
                motif: motif,
                detail: detail,
              ),
          createCompanionCallback:
              ({
                Value<int> sequence = const Value.absent(),
                required String opId,
                required String type,
                required String membreId,
                required String payload,
                required DateTime occurredAt,
                Value<String> etat = const Value.absent(),
                Value<int> tentatives = const Value.absent(),
                Value<String?> motif = const Value.absent(),
                Value<String?> detail = const Value.absent(),
              }) => OperationsCompanion.insert(
                sequence: sequence,
                opId: opId,
                type: type,
                membreId: membreId,
                payload: payload,
                occurredAt: occurredAt,
                etat: etat,
                tentatives: tentatives,
                motif: motif,
                detail: detail,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OperationsTable, Operation>(table),
                  BaseReferences<_$BaseLocale, $OperationsTable, Operation>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OperationsTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocale,
      $OperationsTable,
      Operation,
      $$OperationsTableFilterComposer,
      $$OperationsTableOrderingComposer,
      $$OperationsTableAnnotationComposer,
      $$OperationsTableCreateCompanionBuilder,
      $$OperationsTableUpdateCompanionBuilder,
      (Operation, BaseReferences<_$BaseLocale, $OperationsTable, Operation>),
      Operation,
      PrefetchHooks Function()
    >;
typedef $$MetaTableCreateCompanionBuilder = MetaCompanion Function({
  required String cle,
  required String valeur,
  Value<int> rowid,
});
typedef $$MetaTableUpdateCompanionBuilder = MetaCompanion Function({
  Value<String> cle,
  Value<String> valeur,
  Value<int> rowid,
});

class $$MetaTableFilterComposer extends Composer<_$BaseLocale, $MetaTable> {
  $$MetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get cle => $composableBuilder(
    column: $table.cle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get valeur => $composableBuilder(
    column: $table.valeur,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MetaTableOrderingComposer extends Composer<_$BaseLocale, $MetaTable> {
  $$MetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get cle => $composableBuilder(
    column: $table.cle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get valeur => $composableBuilder(
    column: $table.valeur,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MetaTableAnnotationComposer extends Composer<_$BaseLocale, $MetaTable> {
  $$MetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get cle =>
      $composableBuilder(column: $table.cle, builder: (column) => column);

  GeneratedColumn<String> get valeur =>
      $composableBuilder(column: $table.valeur, builder: (column) => column);
}

class $$MetaTableTableManager
    extends
        RootTableManager<
          _$BaseLocale,
          $MetaTable,
          EntreeMeta,
          $$MetaTableFilterComposer,
          $$MetaTableOrderingComposer,
          $$MetaTableAnnotationComposer,
          $$MetaTableCreateCompanionBuilder,
          $$MetaTableUpdateCompanionBuilder,
          (EntreeMeta, BaseReferences<_$BaseLocale, $MetaTable, EntreeMeta>),
          EntreeMeta,
          PrefetchHooks Function()
        > {
  $$MetaTableTableManager(_$BaseLocale db, $MetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> cle = const Value.absent(),
            Value<String> valeur = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => MetaCompanion(cle: cle, valeur: valeur, rowid: rowid),
          createCompanionCallback: ({
            required String cle,
            required String valeur,
            Value<int> rowid = const Value.absent(),
          }) => MetaCompanion.insert(cle: cle, valeur: valeur, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MetaTable, EntreeMeta>(table),
                  BaseReferences<_$BaseLocale, $MetaTable, EntreeMeta>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MetaTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocale,
      $MetaTable,
      EntreeMeta,
      $$MetaTableFilterComposer,
      $$MetaTableOrderingComposer,
      $$MetaTableAnnotationComposer,
      $$MetaTableCreateCompanionBuilder,
      $$MetaTableUpdateCompanionBuilder,
      (EntreeMeta, BaseReferences<_$BaseLocale, $MetaTable, EntreeMeta>),
      EntreeMeta,
      PrefetchHooks Function()
    >;

class $BaseLocaleManager {
  final _$BaseLocale _db;
  $BaseLocaleManager(this._db);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db, _db.categories);
  $$UnitesTableTableManager get unites =>
      $$UnitesTableTableManager(_db, _db.unites);
  $$ProduitsTableTableManager get produits =>
      $$ProduitsTableTableManager(_db, _db.produits);
  $$OperationsTableTableManager get operations =>
      $$OperationsTableTableManager(_db, _db.operations);
  $$MetaTableTableManager get meta => $$MetaTableTableManager(_db, _db.meta);
}
