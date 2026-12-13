"""SP-23 — Import du catalogue depuis un fichier CSV (modèle fourni).

Chaque ligne valide est enregistrée à part (point de sauvegarde) : une ligne en erreur est
listée avec son motif sans bloquer les autres. Un essai à blanc valide tout sans rien garder.
"""

import csv
import io
import uuid
from decimal import Decimal, InvalidOperation

from django.db import transaction
from rest_framework import serializers

from audit.services import journaliser
from commun.contexte import contexte_membre
from commun.erreurs import ErreurMetier
from sync.models import noter_changement

from .models import Categorie, Produit, Unite
from .serializers import ProduitSerializer
from .services import sauver_produit
from .texte import normaliser_recherche

COLONNES = [
    "nom",
    "categorie",
    "unite",
    "prix_vente",
    "prix_achat",
    "stock_initial",
    "seuil_minimum",
    "code_barres",
]
OBLIGATOIRES = ("nom", "unite", "prix_vente")
TAILLE_MAX = 1_000_000
LIGNES_MAX = 2000

EXEMPLES = [
    ["Riz brisé 25 kg", "Céréales", "sac", "16000", "14500", "12", "3", ""],
    ["Huile Dinor 1 L", "Épicerie", "litre", "1500", "1250", "24", "6", "6111234567890"],
    ["Sucre en morceaux", "Épicerie", "paquet", "700", "600", "40", "10", ""],
]


def modele_csv() -> bytes:
    sortie = io.StringIO()
    ecrivain = csv.writer(sortie, delimiter=";")
    ecrivain.writerow(COLONNES)
    ecrivain.writerows(EXEMPLES)
    return ("﻿" + sortie.getvalue()).encode("utf-8")


def _texte(contenu: bytes) -> str:
    for encodage in ("utf-8-sig", "cp1252"):
        try:
            return contenu.decode(encodage)
        except UnicodeDecodeError:
            continue
    raise ErreurMetier("Fichier illisible : enregistrez-le en CSV UTF-8.", "fichier_illisible")


def _nombre(valeur: str, champ: str, entier=False):
    brut = (valeur or "").strip().replace(" ", "").replace(" ", "").replace(",", ".")
    if not brut:
        return None
    try:
        nombre = Decimal(brut)
    except InvalidOperation:
        raise serializers.ValidationError({champ: f"« {valeur} » n'est pas un nombre."}) from None
    if nombre < 0:
        raise serializers.ValidationError({champ: "Pas de nombre négatif."})
    if entier:
        if nombre != nombre.to_integral_value():
            raise serializers.ValidationError({champ: "Montant en FCFA entiers."})
        return int(nombre)
    return f"{nombre:.3f}"


def _message(erreur) -> str:
    """Motif lisible d'une ligne refusée : seulement les messages de validation prévus pour
    l'utilisateur, jamais le texte brut d'une exception."""
    if isinstance(erreur, serializers.ValidationError):
        detail = erreur.detail
        if isinstance(detail, dict):
            parties = []
            for champ, messages in detail.items():
                texte = messages[0] if isinstance(messages, list) else messages
                parties.append(f"{champ} : {texte}")
            return " ; ".join(parties)
        if isinstance(detail, list) and detail:
            return str(detail[0])
    if isinstance(erreur, ErreurMetier) and isinstance(erreur.detail, str):
        return str(erreur.detail)
    return "Ligne refusée."


class Importeur:
    def __init__(self, membre):
        self.membre = membre
        self.boutique = membre.boutique
        self.unites = {}
        for u in Unite.objects.filter(boutique=self.boutique, archive=False):
            self.unites[u.code.lower()] = u
            self.unites[normaliser_recherche(u.libelle)] = u
        self.categories = {
            normaliser_recherche(c.nom): c
            for c in Categorie.objects.filter(boutique=self.boutique, archive=False)
        }
        self.noms = set(
            Produit.objects.filter(boutique=self.boutique).values_list("nom_recherche", flat=True)
        )
        self.categories_creees = []

    def _categorie(self, nom):
        nom = " ".join((nom or "").split())
        if not nom:
            return None
        cle = normaliser_recherche(nom)
        if cle not in self.categories:
            categorie = Categorie.objects.create(boutique=self.boutique, nom=nom)
            noter_changement(self.boutique, "categorie", categorie.pk, version=categorie.version)
            self.categories[cle] = categorie
            self.categories_creees.append(nom)
        return self.categories[cle]

    def ligne(self, valeurs):
        manquants = [c for c in OBLIGATOIRES if not (valeurs.get(c) or "").strip()]
        if manquants:
            raise serializers.ValidationError({c: "Obligatoire." for c in manquants})
        nom = " ".join(valeurs["nom"].split())
        if normaliser_recherche(nom) in self.noms:
            raise serializers.ValidationError({"nom": "Ce produit est déjà au catalogue."})
        unite = self.unites.get(valeurs["unite"].strip().lower()) or self.unites.get(
            normaliser_recherche(valeurs["unite"])
        )
        if unite is None:
            raise serializers.ValidationError(
                {"unite": f"Unité « {valeurs['unite'].strip()} » inconnue : créez-la d'abord."}
            )
        donnees = {
            "id": str(uuid.uuid4()),
            "nom": nom,
            "unite": str(unite.pk),
            "prix_vente": _nombre(valeurs["prix_vente"], "prix_vente", entier=True),
            "code_barres": (valeurs.get("code_barres") or "").strip(),
        }
        for colonne, champ, entier in (
            ("prix_achat", "prix_achat_moyen", True),
            ("stock_initial", "stock_initial", False),
            ("seuil_minimum", "seuil_minimum", False),
        ):
            valeur = _nombre(valeurs.get(colonne), colonne, entier=entier)
            if valeur is not None:
                donnees[champ] = valeur
        categorie = self._categorie(valeurs.get("categorie"))
        if categorie is not None:
            donnees["categorie"] = str(categorie.pk)
        serializer = ProduitSerializer(data=donnees, context=contexte_membre(self.membre))
        serializer.is_valid(raise_exception=True)
        produit = sauver_produit(self.membre, serializer)
        self.noms.add(produit.nom_recherche)
        return produit


def importer(membre, contenu: bytes, essai=False) -> dict:
    if len(contenu) > TAILLE_MAX:
        raise ErreurMetier("Fichier trop gros (1 Mo au plus).", "fichier_trop_gros")
    texte = _texte(contenu)
    try:
        dialecte = csv.Sniffer().sniff(texte.split("\n", 1)[0], delimiters=";,\t")
        separateur = dialecte.delimiter
    except csv.Error:
        separateur = ";"
    lecteur = csv.DictReader(io.StringIO(texte), delimiter=separateur)
    entetes = [normaliser_recherche(c).replace(" ", "_") for c in (lecteur.fieldnames or [])]
    absentes = [c for c in OBLIGATOIRES if c not in entetes]
    if absentes:
        raise ErreurMetier(
            f"Colonnes manquantes : {', '.join(absentes)}. Partez du modèle fourni.",
            "colonnes_manquantes",
        )
    lecteur.fieldnames = entetes

    importes, erreurs = [], []
    with transaction.atomic():
        importeur = Importeur(membre)
        for numero, valeurs in enumerate(lecteur, start=2):
            if not any((v or "").strip() for v in valeurs.values() if isinstance(v, str)):
                continue
            if numero - 1 > LIGNES_MAX:
                raise ErreurMetier(f"{LIGNES_MAX} produits au plus par fichier.", "trop_de_lignes")
            categories = dict(importeur.categories)
            creees = list(importeur.categories_creees)
            try:
                with transaction.atomic():
                    produit = importeur.ligne(valeurs)
                importes.append({"ligne": numero, "id": str(produit.pk), "nom": produit.nom})
            except (serializers.ValidationError, ErreurMetier) as e:
                # La catégorie créée par cette ligne a disparu avec son point de reprise.
                importeur.categories = categories
                importeur.categories_creees = creees
                erreurs.append(
                    {
                        "ligne": numero,
                        "nom": (valeurs.get("nom") or "").strip(),
                        "motif": _message(e),
                    }
                )
        resultat = {
            "essai": essai,
            "importes": len(importes),
            "erreurs": erreurs,
            "categories_creees": importeur.categories_creees,
            "produits": importes,
        }
        if essai:
            transaction.set_rollback(True)
        elif importes:
            journaliser(
                membre,
                "catalogue.importe",
                membre.boutique,
                apres={"produits": len(importes), "erreurs": len(erreurs)},
            )
    return resultat
