"""SP-41 — Ajustements avec motif ; SP-42 — inventaires guidés."""

from decimal import ROUND_HALF_UP, Decimal

from django.utils import timezone
from rest_framework import serializers

from audit.services import journaliser
from boutiques.permissions import role_autorise
from catalogue.models import Categorie, Produit
from commun.erreurs import ErreurMetier

from .models import Inventaire, LigneInventaire, MouvementStock, StockProduit
from .services import ajouter_mouvement

MOTIFS_AJUSTEMENT = [
    ("casse", "Casse"),
    ("peremption", "Péremption"),
    ("vol", "Vol"),
    ("erreur", "Erreur de saisie"),
    ("autre", "Autre"),
]


def _verifier_droit(membre, action, message):
    if not role_autorise(membre.role, action):
        raise ErreurMetier(message, "permission_refusee", 403)


def _verifier_fraction(produit, quantite, champ="quantite"):
    if not produit.unite.decimale and quantite != quantite.to_integral_value():
        raise serializers.ValidationError({champ: f"« {produit.nom} » ne se fractionne pas."})


class AjustementSerializer(serializers.Serializer):
    ajustement_id = serializers.UUIDField()
    produit_id = serializers.UUIDField()
    quantite = serializers.DecimalField(
        max_digits=12, decimal_places=3, help_text="Signée : négative pour une perte."
    )
    motif = serializers.ChoiceField(choices=MOTIFS_AJUSTEMENT)
    note = serializers.CharField(max_length=255, required=False, allow_blank=True, default="")

    def validate_quantite(self, valeur):
        if valeur == 0:
            raise serializers.ValidationError("La quantité ne peut pas être nulle.")
        return valeur

    def validate(self, donnees):
        if donnees["motif"] == "autre" and len(donnees["note"].strip()) < 3:
            raise serializers.ValidationError({"note": "Précisez le motif « Autre »."})
        return donnees


def ajuster_stock(membre, payload, *, occurred_at, appareil_id=None):
    _verifier_droit(membre, "stock.ajuster", "Votre rôle ne permet pas d'ajuster le stock.")
    donnees = AjustementSerializer(data=payload)
    donnees.is_valid(raise_exception=True)
    d = donnees.validated_data
    if MouvementStock.objects.filter(pk=d["ajustement_id"]).exists():
        raise serializers.ValidationError({"ajustement_id": "Cet ajustement existe déjà."})
    produit = (
        Produit.objects.select_related("unite")
        .filter(boutique=membre.boutique, pk=d["produit_id"])
        .first()
    )
    if produit is None:
        raise serializers.ValidationError({"produit_id": "Produit inconnu."})
    _verifier_fraction(produit, d["quantite"])
    mouvement = ajouter_mouvement(
        produit,
        MouvementStock.Type.AJUSTEMENT,
        d["quantite"],
        membre=membre,
        appareil_id=appareil_id,
        occurred_at=occurred_at,
        motif=d["motif"],
        note=d["note"].strip(),
        identifiant=d["ajustement_id"],
    )
    # SP-80 : l'ajustement figure aussi au journal d'audit, avec le stock avant et après.
    apres = StockProduit.objects.get(produit=produit).quantite
    journaliser(
        membre,
        "stock.ajuste",
        produit,
        avant={"quantite": f"{apres - d['quantite']:.3f}"},
        apres={
            "quantite": f"{apres:.3f}",
            "ecart": f"{d['quantite']:.3f}",
            "motif": d["motif"],
            "note": d["note"].strip(),
        },
        appareil_id=appareil_id,
        occurred_at=occurred_at,
    )
    return mouvement


class LigneComptageSerializer(serializers.Serializer):
    produit_id = serializers.UUIDField()
    quantite_comptee = serializers.DecimalField(
        max_digits=12, decimal_places=3, min_value=Decimal("0")
    )


class ComptageSerializer(serializers.Serializer):
    inventaire_id = serializers.UUIDField()
    categories = serializers.ListField(
        child=serializers.UUIDField(), required=False, max_length=100, default=list
    )
    lignes = LigneComptageSerializer(many=True, allow_empty=True, max_length=500)


def compter_inventaire(membre, payload, *, occurred_at, appareil_id=None):
    """Ouvre l'inventaire au premier envoi, puis enregistre les comptages : le dernier compte
    d'un produit remplace le précédent (reprise possible, par plusieurs téléphones)."""
    _verifier_droit(membre, "inventaires.compter", "Votre rôle ne permet pas de compter.")
    donnees = ComptageSerializer(data=payload)
    donnees.is_valid(raise_exception=True)
    d = donnees.validated_data
    boutique = membre.boutique
    inventaire = Inventaire.objects.select_for_update().filter(pk=d["inventaire_id"]).first()
    if inventaire is not None and inventaire.boutique_id != boutique.pk:
        raise serializers.ValidationError({"inventaire_id": "Cet identifiant est déjà utilisé."})
    if inventaire is None:
        inventaire = Inventaire.objects.create(
            id=d["inventaire_id"], boutique=boutique, cree_par=membre, commence_le=occurred_at
        )
    elif inventaire.statut == Inventaire.Statut.VALIDE:
        raise ErreurMetier(
            "Cet inventaire est déjà validé : le comptage n'est plus pris en compte.",
            "inventaire_valide",
            409,
        )
    if d["categories"]:
        categories = list(Categorie.objects.filter(boutique=boutique, pk__in=d["categories"]))
        if len(categories) != len(set(d["categories"])):
            raise serializers.ValidationError({"categories": "Catégorie inconnue."})
        inventaire.categories.add(*categories)

    ids = [ligne["produit_id"] for ligne in d["lignes"]]
    produits = {
        p.pk: p
        for p in Produit.objects.select_related("unite").filter(boutique=boutique, pk__in=ids)
    }
    for i, ligne in enumerate(d["lignes"]):
        produit = produits.get(ligne["produit_id"])
        if produit is None:
            raise serializers.ValidationError({"lignes": f"Ligne {i + 1} : produit inconnu."})
        _verifier_fraction(produit, ligne["quantite_comptee"], "lignes")
        existante = LigneInventaire.objects.filter(inventaire=inventaire, produit=produit).first()
        # Deux téléphones comptent le même produit : le comptage le plus récent l'emporte.
        if existante is not None and existante.compte_le > occurred_at:
            continue
        LigneInventaire.objects.update_or_create(
            inventaire=inventaire,
            produit=produit,
            defaults={
                "quantite_comptee": ligne["quantite_comptee"],
                "compte_par": membre,
                "compte_le": occurred_at,
            },
        )
    return inventaire


def _arrondi(valeur: Decimal) -> int:
    return int(valeur.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def ecarts(inventaire):
    """Lignes avec écart en quantité et en FCFA. Avant validation, l'écart se mesure au stock
    du moment ; après, aux valeurs figées."""
    lignes = list(
        inventaire.lignes.select_related("produit", "produit__categorie", "compte_par__utilisateur")
    )
    stocks = {
        s.produit_id: s.quantite
        for s in StockProduit.objects.filter(produit_id__in=[lg.produit_id for lg in lignes])
    }
    resultat = []
    for lg in lignes:
        if lg.quantite_theorique is not None:
            theorique, pam = lg.quantite_theorique, lg.prix_achat_moyen or 0
        else:
            theorique, pam = stocks.get(lg.produit_id, Decimal("0")), lg.produit.prix_achat_moyen
        ecart = lg.quantite_comptee - theorique
        resultat.append(
            {
                "produit": str(lg.produit_id),
                "produit_nom": lg.produit.nom,
                "categorie": str(lg.produit.categorie_id) if lg.produit.categorie_id else None,
                "quantite_comptee": f"{lg.quantite_comptee:.3f}",
                "quantite_theorique": f"{theorique:.3f}",
                "ecart": f"{ecart:.3f}",
                "valeur_ecart": _arrondi(ecart * pam),
                "compte_par": lg.compte_par.utilisateur.nom_complet,
            }
        )
    resultat.sort(key=lambda r: (r["valeur_ecart"], r["produit_nom"]))
    return resultat


def valider_inventaire(membre, inventaire_id, *, occurred_at=None, appareil_id=None):
    """Fige les écarts et écrit un mouvement `inventaire` par produit compté qui diffère.
    Les produits non comptés gardent leur stock. Valider deux fois ne change rien."""
    _verifier_droit(membre, "inventaires.valider", "Seul le gérant valide un inventaire.")
    occurred_at = occurred_at or timezone.now()
    inventaire = (
        Inventaire.objects.select_for_update()
        .filter(boutique=membre.boutique, pk=inventaire_id)
        .first()
    )
    if inventaire is None:
        raise ErreurMetier("Inventaire inconnu.", "introuvable", 404)
    if inventaire.statut == Inventaire.Statut.VALIDE:
        return inventaire, False
    lignes = list(inventaire.lignes.select_related("produit").select_for_update(of=("self",)))
    if not lignes:
        raise serializers.ValidationError({"lignes": "Aucun produit compté."})
    total = 0
    for lg in lignes:
        stock = StockProduit.objects.filter(produit=lg.produit).first()
        theorique = stock.quantite if stock else Decimal("0")
        lg.quantite_theorique = theorique
        lg.prix_achat_moyen = lg.produit.prix_achat_moyen
        lg.save(update_fields=["quantite_theorique", "prix_achat_moyen"])
        ecart = lg.quantite_comptee - theorique
        if ecart:
            total += _arrondi(ecart * lg.produit.prix_achat_moyen)
            ajouter_mouvement(
                lg.produit,
                MouvementStock.Type.INVENTAIRE,
                ecart,
                membre=membre,
                appareil_id=appareil_id,
                occurred_at=occurred_at,
                source=lg,
            )
    inventaire.statut = Inventaire.Statut.VALIDE
    inventaire.valide_par = membre
    inventaire.valide_le = occurred_at
    inventaire.save(update_fields=["statut", "valide_par", "valide_le"])
    journaliser(
        membre,
        "inventaire.valide",
        inventaire,
        apres={"produits": len(lignes), "valeur_ecarts": total},
        appareil_id=appareil_id,
        occurred_at=occurred_at,
    )
    return inventaire, True
